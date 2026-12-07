`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Testbench:   tb_spi_master   (ECE 520L Fall 2026, Design Project Part 1, 7.5)
//   Test 1: reset -> cs_n = 1, sclk = 1, busy = 0, mosi = 0
//   Test 2: clk_div = 2, tx_data = 0xA5C3 -> cs_n low before 1st SCLK fall,
//           mosi read at each SCLK RISING edge = 0xA5C3 (bit 15 at the 1st,
//           bit 0 at the 16th), cs_n high only after the 16th rising edge
//   Test 3: miso = 0x1940 (changes on SCLK falling edges, like the ADC)
//           -> rx_data = 0x1940, (rx_data >> 5) & 0xFF = 0xCA = 202
//   Test 4: start while busy -> transfer completes, no second transfer
//   Test 5: two back-to-back transfers, >= 5 idle cycles between them,
//           sclk = 1 and cs_n = 1 in the idle gap
//   Test 6: spi_en = 0, pulse start -> no transfer (busy = 0, cs_n = 1)
//////////////////////////////////////////////////////////////////////////////////

module tb_spi_master;

    reg         sys_clk;
    reg         sys_rst_n;
    reg         spi_en;
    reg   [7:0] clk_div;
    reg         start;
    reg  [15:0] tx_data;
    reg         miso;
    wire        cs_n;
    wire        sclk;
    wire        mosi;
    wire [15:0] rx_data;
    wire        busy;
    wire        done;

    spi_master dut (
        .sys_clk   (sys_clk),
        .sys_rst_n (sys_rst_n),
        .spi_en    (spi_en),
        .clk_div   (clk_div),
        .start     (start),
        .tx_data   (tx_data),
        .miso      (miso),
        .cs_n      (cs_n),
        .sclk      (sclk),
        .mosi      (mosi),
        .rx_data   (rx_data),
        .busy      (busy),
        .done      (done)
    );

    // 50 MHz clock, 20 ns period
    initial sys_clk = 1'b0;
    always #10 sys_clk = ~sys_clk;

    integer fail_count;
    integer pass_count;

    task check;
        input [8*64-1:0] label;
        input            pass;
        begin
            if (pass) begin
                $display("  PASS: %0s", label);
                pass_count = pass_count + 1;
            end else begin
                $display("  FAIL: %0s", label);
                fail_count = fail_count + 1;
            end
        end
    endtask

    // ------------------------------------------------------------------
    // SPI peripheral model (what a Mode 3 slave sees)
    //   - cs_n falling edge starts a frame
    //   - mosi is sampled on every SCLK RISING edge (bit 15 first)
    //   - miso changes on every SCLK FALLING edge (like the ADC081S021)
    // ------------------------------------------------------------------
    reg [15:0] mosi_captured;
    reg [15:0] miso_pattern;
    integer    rise_cnt;        // SCLK rising edges in this frame
    integer    fall_cnt;        // SCLK falling edges in this frame
    integer    rise_at_cs_high; // rising edges seen when cs_n went high
    time       t_cs_low, t_first_fall;

    always @(negedge cs_n) begin
        mosi_captured = 16'd0;
        rise_cnt      = 0;
        fall_cnt      = 0;
        t_cs_low      = $time;
        t_first_fall  = 0;
    end

    always @(posedge cs_n) begin
        rise_at_cs_high = rise_cnt;
    end

    always @(posedge sclk) begin
        if (cs_n === 1'b0) begin
            if (rise_cnt < 16)
                mosi_captured[15 - rise_cnt] = mosi;
            rise_cnt = rise_cnt + 1;
        end
    end

    always @(negedge sclk) begin
        if (cs_n === 1'b0) begin
            if (fall_cnt == 0) t_first_fall = $time;
            if (fall_cnt < 16) miso = miso_pattern[15 - fall_cnt];
            fall_cnt = fall_cnt + 1;
        end
    end

    // Monitor: SCLK must never fall while cs_n is high (after reset)
    integer sclk_cs_err;
    always @(negedge sclk) begin
        if (sys_rst_n === 1'b1 && cs_n !== 1'b0) begin
            $display("  [monitor] ERROR: SCLK fell while cs_n=1 at %0t ns", $time);
            sclk_cs_err = sclk_cs_err + 1;
        end
    end

    // rx_data seen DURING the done cycle. Part 2's AXI block copies rx_data
    // when it sees done, so rx_data must already be the new value here.
    reg [15:0] rx_at_done;
    always @(posedge sys_clk) if (done === 1'b1) rx_at_done = rx_data;

    // Count transfers started (load pulses inside the DUT)
    integer n_load;
    always @(posedge sys_clk) if (dut.load) n_load = n_load + 1;

    // ------------------------------------------------------------------
    // Helpers
    // ------------------------------------------------------------------
    task pulse_start;
        begin
            start = 1'b1;
            @(posedge sys_clk); #1;
            start = 1'b0;
        end
    endtask

    // Wait for done, then one more cycle so rx_data / cs_n / busy settle
    task wait_done;
        integer guard;
        begin
            guard = 0;
            while (done !== 1'b1 && guard < 5000) begin
                @(posedge sys_clk); #1;
                guard = guard + 1;
            end
            @(posedge sys_clk); #1;
        end
    endtask

    integer i, idle_ok, n_before;

    initial begin
        fail_count   = 0;
        pass_count   = 0;
        sclk_cs_err  = 0;
        n_load       = 0;
        sys_rst_n    = 1'b0;
        spi_en       = 1'b0;
        clk_div      = 8'd2;
        start        = 1'b0;
        tx_data      = 16'd0;
        miso         = 1'b0;
        miso_pattern = 16'd0;

        $display("");
        $display("============================================================");
        $display("  TESTBENCH: tb_spi_master  (integrated SPI master)");
        $display("============================================================");

        // ---------------------------------------------------------------
        // Test 1: Reset behavior
        // ---------------------------------------------------------------
        $display("");
        $display("[ Test 1 ] Reset behavior");
        $display("  sys_rst_n=0 for 5 cycles. Expect cs_n=1, sclk=1, busy=0, mosi=0.");

        repeat (5) @(posedge sys_clk);
        #1 sys_rst_n = 1'b1;
        @(posedge sys_clk); #1;
        $display("  cs_n=%0b sclk=%0b busy=%0b mosi=%0b (expect 1 1 0 0)",
                 cs_n, sclk, busy, mosi);
        check("cs_n=1 after 5-cycle reset", cs_n === 1'b1);
        check("sclk=1 after 5-cycle reset", sclk === 1'b1);
        check("busy=0 after 5-cycle reset", busy === 1'b0);
        check("mosi=0 after 5-cycle reset", mosi === 1'b0);

        repeat (2) @(posedge sys_clk); #1;

        // ---------------------------------------------------------------
        // Test 2 + Test 3: one full-duplex transfer
        // ---------------------------------------------------------------
        $display("");
        $display("[ Test 2 ] Full transfer: clk_div=2, spi_en=1, tx_data=0xA5C3");
        $display("  Expect: cs_n low before 1st SCLK fall; mosi at each SCLK rise");
        $display("          = 0xA5C3 MSB first; cs_n high after the 16th rise.");
        $display("[ Test 3 ] miso frame 0x1940 (0001_1001_0100_0000)");
        $display("  Expect: rx_data=0x1940, ADC = (rx_data>>5)&0xFF = 0xCA = 202.");

        spi_en       = 1'b1;
        clk_div      = 8'd2;
        tx_data      = 16'hA5C3;
        miso_pattern = 16'h1940;

        pulse_start;
        wait_done;

        $display("  cs_n low %0d ns before 1st SCLK fall", t_first_fall - t_cs_low);
        $display("  SCLK rising edges before cs_n went high = %0d (expect 16)", rise_at_cs_high);
        $display("  mosi at SCLK rises = 0x%04X (expect 0xA5C3)", mosi_captured);
        $display("  rx_data            = 0x%04X (expect 0x1940)", rx_data);
        $display("  ADC result         = 0x%02X = %0d (expect 0xCA = 202)",
                 (rx_data >> 5) & 16'h00FF, (rx_data >> 5) & 16'h00FF);
        check("cs_n asserted before 1st SCLK falling edge (T2)", t_first_fall > t_cs_low);
        check("no SCLK edge while cs_n=1 (T2)",                  sclk_cs_err == 0);
        check("mosi = 0xA5C3 at SCLK rising edges (T2)",         mosi_captured === 16'hA5C3);
        check("cs_n high only after 16th SCLK rise (T2)",        rise_at_cs_high == 16);
        check("cs_n=1 after transfer (T2)",                      cs_n === 1'b1);
        check("busy=0 after transfer (T2)",                      busy === 1'b0);
        check("sclk=1 after transfer (T2)",                      sclk === 1'b1);
        check("rx_data = 0x1940 (T3)",                           rx_data === 16'h1940);
        check("rx_data already 0x1940 while done=1 (T3, Part 2)", rx_at_done === 16'h1940);
        check("(rx_data>>5)&0xFF = 0xCA (T3)",                   ((rx_data >> 5) & 16'h00FF) === 16'h00CA);

        // ---------------------------------------------------------------
        // Test 4: start while busy
        // ---------------------------------------------------------------
        $display("");
        $display("[ Test 4 ] start pulsed while busy=1");
        $display("  Expect: transfer completes correctly, no second transfer begins.");

        repeat (5) @(posedge sys_clk); #1;
        tx_data      = 16'hDEAD;
        miso_pattern = 16'h1234;
        n_before     = n_load;

        pulse_start;
        repeat (20) @(posedge sys_clk); #1;
        $display("  busy mid-transfer = %0b (expect 1)", busy);
        check("busy=1 mid-transfer (T4)", busy === 1'b1);
        pulse_start;                               // should be ignored
        wait_done;
        $display("  mosi=0x%04X rx_data=0x%04X (expect 0xDEAD 0x1234)", mosi_captured, rx_data);
        check("transfer completes: mosi = 0xDEAD (T4)",   mosi_captured === 16'hDEAD);
        check("transfer completes: rx_data = 0x1234 (T4)", rx_data === 16'h1234);
        check("rx_data valid while done=1 (T4)",           rx_at_done === 16'h1234);
        check("cs_n=1 after transfer (T4)",               cs_n === 1'b1);

        idle_ok = 1;
        for (i = 0; i < 40; i = i + 1) begin
            @(posedge sys_clk); #1;
            if (busy !== 1'b0 || cs_n !== 1'b1) idle_ok = 0;
        end
        check("no second transfer afterward (T4)",        idle_ok == 1);
        check("only one transfer started (T4)",           (n_load - n_before) == 1);

        // ---------------------------------------------------------------
        // Test 5: back-to-back transfers with idle gap
        // ---------------------------------------------------------------
        $display("");
        $display("[ Test 5 ] Two back-to-back transfers, 5+ idle cycles between");
        $display("  Expect: sclk=1 and cs_n=1 for the whole idle gap.");

        tx_data      = 16'hAAAA;
        miso_pattern = 16'h5555;
        pulse_start;
        wait_done;
        check("1st transfer: rx_data = 0x5555 (T5)", rx_data === 16'h5555);
        check("1st transfer: mosi = 0xAAAA (T5)",    mosi_captured === 16'hAAAA);

        idle_ok = 1;
        for (i = 0; i < 6; i = i + 1) begin
            @(posedge sys_clk); #1;
            if (sclk !== 1'b1 || cs_n !== 1'b1 || busy !== 1'b0) idle_ok = 0;
        end
        check("sclk=1, cs_n=1 during idle gap (T5)", idle_ok == 1);

        tx_data      = 16'h5555;
        miso_pattern = 16'hAAAA;
        pulse_start;
        wait_done;
        check("2nd transfer: rx_data = 0xAAAA (T5)", rx_data === 16'hAAAA);
        check("2nd transfer: rx_data valid while done=1 (T5)", rx_at_done === 16'hAAAA);
        check("2nd transfer: mosi = 0x5555 (T5)",    mosi_captured === 16'h5555);

        // ---------------------------------------------------------------
        // Test 6: spi_en = 0 blocks start
        // ---------------------------------------------------------------
        $display("");
        $display("[ Test 6 ] spi_en=0, pulse start");
        $display("  Expect: no transfer, busy=0, cs_n=1.");

        repeat (3) @(posedge sys_clk); #1;
        spi_en   = 1'b0;
        n_before = n_load;
        pulse_start;
        idle_ok = 1;
        for (i = 0; i < 20; i = i + 1) begin
            @(posedge sys_clk); #1;
            if (busy !== 1'b0 || cs_n !== 1'b1 || sclk !== 1'b1) idle_ok = 0;
        end
        $display("  busy=%0b cs_n=%0b sclk=%0b (expect 0 1 1)", busy, cs_n, sclk);
        check("spi_en=0: busy=0, cs_n=1, sclk=1 (T6)", idle_ok == 1);
        check("spi_en=0: no transfer started (T6)",    n_load == n_before);

        // ---------------------------------------------------------------
        // Summary
        // ---------------------------------------------------------------
        $display("");
        $display("  RESULTS: %0d passed, %0d failed", pass_count, fail_count);
        if (fail_count == 0)
            $display("  ALL TESTS PASSED");
        else
            $display("  *** %0d TEST(S) FAILED ***", fail_count);

        $finish;
    end

endmodule
