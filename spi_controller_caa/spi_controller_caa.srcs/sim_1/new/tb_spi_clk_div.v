`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Testbench:   tb_spi_clk_div   (ECE 520L Fall 2026, Design Project Part 1, 7.1)
//   Test 1: reset -> no pulses during and right after reset
//   Test 2: clk_div = 2 -> first pulse is fall_en, pulses alternate,
//           (clk_div + 1) = 3 cycles apart, SCLK period = 6 cycles
//   Test 3: en 1 -> 0 -> pulses stop, counter and phase held at zero
//   Test 4: clk_div = 0 -> a pulse on every cycle, alternating
//   Test 5: (extra) clk_div lowered mid-count -> counter wraps next cycle
//////////////////////////////////////////////////////////////////////////////////

module tb_spi_clk_div;

    reg        sys_clk;
    reg        sys_rst_n;
    reg  [7:0] clk_div;
    reg        en;
    wire       fall_en;
    wire       rise_en;

    spi_clk_div dut (
        .sys_clk   (sys_clk),
        .sys_rst_n (sys_rst_n),
        .clk_div   (clk_div),
        .en        (en),
        .fall_en   (fall_en),
        .rise_en   (rise_en)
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

    // Current cycle number (sampled 1 ns after each rising edge)
    function integer cyc;
        input dummy;
        cyc = $time / 20;
    endfunction

    // Advance at least one cycle, then wait until a pulse is seen.
    // Returns pulse type (1 = fall_en, 0 = rise_en) and its cycle number.
    task wait_pulse;
        output         is_fall;
        output integer at_cyc;
        integer guard;
        begin
            guard = 0;
            @(posedge sys_clk); #1;
            while (!fall_en && !rise_en && guard < 1000) begin
                @(posedge sys_clk); #1;
                guard = guard + 1;
            end
            is_fall = fall_en;
            at_cyc  = cyc(0);
        end
    endtask

    integer fc, rc, i;
    integer t_en, t0, t_prev, t_now, t_fall1, t_fall2;
    reg     f_first, f_prev, f_now;
    integer alt_ok, gap_ok, both_ok, zero_ok;

    initial begin
        fail_count = 0;
        pass_count = 0;
        sys_rst_n  = 1'b0;
        en         = 1'b0;
        clk_div    = 8'd2;

        $display("");
        $display("============================================================");
        $display("  TESTBENCH: tb_spi_clk_div");
        $display("============================================================");

        // ---------------------------------------------------------------
        // Test 1: Reset behavior
        // ---------------------------------------------------------------
        $display("");
        $display("[ Test 1 ] Reset behavior");
        $display("  sys_rst_n=0 for 5 cycles. Expect fall_en=rise_en=0 during and after.");

        fc = 0; rc = 0;
        repeat (5) begin
            @(posedge sys_clk); #1;
            if (fall_en) fc = fc + 1;
            if (rise_en) rc = rc + 1;
        end
        check("fall_en=0 during 5-cycle reset", fc === 0);
        check("rise_en=0 during 5-cycle reset", rc === 0);

        sys_rst_n = 1'b1;
        @(posedge sys_clk); #1;
        check("fall_en=0 immediately after reset release", fall_en === 1'b0);
        check("rise_en=0 immediately after reset release", rise_en === 1'b0);

        // ---------------------------------------------------------------
        // Test 2: clk_div = 2
        // ---------------------------------------------------------------
        $display("");
        $display("[ Test 2 ] clk_div=2, en=1");
        $display("  Expect: first pulse fall_en, alternating, 3 cycles apart,");
        $display("          SCLK period = 2*(clk_div+1) = 6 cycles.");

        clk_div = 8'd2;
        en      = 1'b1;
        t_en    = cyc(0);

        wait_pulse(f_first, t0);
        $display("  first pulse: %0s, %0d cycles after en (expect fall_en, 3)",
                 f_first ? "fall_en" : "rise_en", t0 - t_en);
        check("first pulse after en is fall_en",         f_first === 1'b1);
        check("first fall_en is clk_div+1=3 cycles after en", (t0 - t_en) == 3);

        alt_ok = 1; gap_ok = 1; both_ok = 1;
        f_prev = f_first; t_prev = t0; t_fall1 = t0; t_fall2 = -1;
        for (i = 0; i < 8; i = i + 1) begin
            wait_pulse(f_now, t_now);
            if (fall_en && rise_en)        both_ok = 0;
            if (f_now === f_prev)          alt_ok  = 0;
            if ((t_now - t_prev) != 3)     gap_ok  = 0;
            if (f_now && t_fall2 < 0)      t_fall2 = t_now;
            f_prev = f_now; t_prev = t_now;
        end
        check("fall_en and rise_en alternate",             alt_ok  == 1);
        check("pulses are clk_div+1=3 cycles apart",       gap_ok  == 1);
        check("fall_en and rise_en never high together",   both_ok == 1);
        $display("  SCLK period = %0d cycles (expect 6 -> 50MHz/6 = 8.33 MHz)",
                 t_fall2 - t_fall1);
        check("SCLK period = 2*(clk_div+1) = 6 cycles",    (t_fall2 - t_fall1) == 6);

        // ---------------------------------------------------------------
        // Test 3: en 1 -> 0
        // ---------------------------------------------------------------
        $display("");
        $display("[ Test 3 ] en 1 -> 0");
        $display("  Expect: no pulses, counter and phase cleared on next edge and held.");

        // drop en in the middle of a half period
        @(posedge sys_clk); #1;
        en = 1'b0;
        @(posedge sys_clk); #1;
        check("counter=0 one edge after en=0",       dut.counter === 8'd0);
        check("phase=0 one edge after en=0",         dut.phase   === 1'b0);
        check("no pulse one edge after en=0",        (fall_en | rise_en) === 1'b0);

        fc = 0; rc = 0; zero_ok = 1;
        for (i = 0; i < 20; i = i + 1) begin
            @(posedge sys_clk); #1;
            if (fall_en) fc = fc + 1;
            if (rise_en) rc = rc + 1;
            if (dut.counter !== 8'd0) zero_ok = 0;
        end
        check("no fall_en pulses during 20 cycles of en=0", fc === 0);
        check("no rise_en pulses during 20 cycles of en=0", rc === 0);
        check("counter held at 0 while en=0",               zero_ok == 1);

        // ---------------------------------------------------------------
        // Test 4: clk_div = 0
        // ---------------------------------------------------------------
        $display("");
        $display("[ Test 4 ] clk_div=0, en=1");
        $display("  Expect: a pulse every sys_clk cycle, fall_en first, alternating.");

        clk_div = 8'd0;
        en      = 1'b1;
        wait_pulse(f_first, t0);
        check("clk_div=0: first pulse is fall_en", f_first === 1'b1);

        alt_ok = 1; gap_ok = 1;
        f_prev = f_first; t_prev = t0;
        for (i = 0; i < 10; i = i + 1) begin
            wait_pulse(f_now, t_now);
            if (f_now === f_prev)      alt_ok = 0;
            if ((t_now - t_prev) != 1) gap_ok = 0;
            f_prev = f_now; t_prev = t_now;
        end
        check("clk_div=0: pulse on every cycle",   gap_ok == 1);
        check("clk_div=0: fall_en/rise_en alternate", alt_ok == 1);

        en = 1'b0;
        repeat (3) @(posedge sys_clk); #1;

        // ---------------------------------------------------------------
        // Test 5 (extra): clk_div lowered mid-count
        // ---------------------------------------------------------------
        $display("");
        $display("[ Test 5 ] (extra) clk_div lowered below the current count");
        $display("  clk_div=10, wait for counter=8, set clk_div=3.");
        $display("  Expect: counter wraps on the very next cycle with a pulse.");

        clk_div = 8'd10;
        en      = 1'b1;
        while (dut.counter !== 8'd8) begin
            @(posedge sys_clk); #1;
        end
        clk_div = 8'd3;
        @(posedge sys_clk); #1;
        $display("  counter=%0d fall_en=%0b (expect 0 1)", dut.counter, fall_en);
        check("counter >= clk_div wraps next cycle", dut.counter === 8'd0);
        check("wrap after lowering clk_div gives a pulse", fall_en === 1'b1);

        en = 1'b0;
        repeat (2) @(posedge sys_clk); #1;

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
