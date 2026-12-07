`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Testbench:   tb_spi_shift_reg   (ECE 520L Fall 2026, Design Project Part 1, 7.2)
//   Test 1: reset -> mosi = 0, rx_data = 0x0000
//   Test 2: load 0xA5C3, 16 fall_en/rise_en pairs, mosi read AT EACH rise_en
//           must give 1010_0101_1100_0011 (MSB first)
//   Test 3: miso = 1 on first 8 rise_en, 0 on last 8 -> rx_data = 0xFF00
//   Test 4: (extra) load and fall_en in the same cycle -> load wins
//////////////////////////////////////////////////////////////////////////////////

module tb_spi_shift_reg;

    reg         sys_clk;
    reg         sys_rst_n;
    reg         fall_en;
    reg         rise_en;
    reg         load;
    reg  [15:0] tx_data;
    reg         miso;
    reg         latch_rx;
    wire        mosi;
    wire [15:0] rx_data;

    spi_shift_reg dut (
        .sys_clk   (sys_clk),
        .sys_rst_n (sys_rst_n),
        .fall_en   (fall_en),
        .rise_en   (rise_en),
        .load      (load),
        .tx_data   (tx_data),
        .miso      (miso),
        .latch_rx  (latch_rx),
        .mosi      (mosi),
        .rx_data   (rx_data)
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

    localparam [15:0] TX_WORD = 16'hA5C3;

    reg [15:0] mosi_captured;
    reg        mosi_before_rise;
    integer    k, bit_ok, hold_ok;

    initial begin
        fail_count = 0;
        pass_count = 0;
        sys_rst_n  = 1'b0;
        fall_en    = 1'b0;
        rise_en    = 1'b0;
        load       = 1'b0;
        latch_rx   = 1'b0;
        tx_data    = 16'd0;
        miso       = 1'b0;

        $display("");
        $display("============================================================");
        $display("  TESTBENCH: tb_spi_shift_reg");
        $display("============================================================");

        // ---------------------------------------------------------------
        // Test 1: Reset behavior
        // ---------------------------------------------------------------
        $display("");
        $display("[ Test 1 ] Reset behavior");
        $display("  sys_rst_n=0 for 5 cycles. Expect mosi=0, rx_data=0x0000 after release.");

        repeat (5) @(posedge sys_clk);
        #1 sys_rst_n = 1'b1;
        @(posedge sys_clk); #1;
        check("mosi=0 after 5-cycle reset",         mosi    === 1'b0);
        check("rx_data=0x0000 after 5-cycle reset", rx_data === 16'h0000);

        // ---------------------------------------------------------------
        // Test 2: MOSI shift-out of 0xA5C3, read at each rise_en
        // Test 3: MISO 8 ones then 8 zeros -> rx_data = 0xFF00
        // (same 16-bit loop, like a real full-duplex transfer)
        // ---------------------------------------------------------------
        $display("");
        $display("[ Test 2 ] MOSI shift-out: tx_data=0xA5C3 (1010_0101_1100_0011)");
        $display("  mosi is read during each rise_en pulse (when the peripheral samples).");
        $display("[ Test 3 ] MISO: 1 on first 8 rise_en, 0 on last 8 -> rx_data=0xFF00");

        tx_data = TX_WORD;
        load    = 1'b1;
        @(posedge sys_clk); #1;
        load    = 1'b0;
        check("mosi not changed by load (still 0)", mosi === 1'b0);

        mosi_captured = 16'd0;
        bit_ok  = 1;
        hold_ok = 1;

        for (k = 0; k < 16; k = k + 1) begin
            // SCLK falling-edge event: mosi gets the next bit
            @(posedge sys_clk); #1; fall_en = 1'b1;
            @(posedge sys_clk); #1; fall_en = 1'b0;
            mosi_before_rise = mosi;

            // peripheral (or ADC) puts its bit on miso during SCLK low
            miso = (k < 8) ? 1'b1 : 1'b0;

            // SCLK rising-edge event: read mosi here
            @(posedge sys_clk); #1; rise_en = 1'b1;
            mosi_captured[15-k] = mosi;
            if (mosi !== TX_WORD[15-k]) begin
                bit_ok = 0;
                $display("    bit %0d: mosi=%0b expected %0b", 15-k, mosi, TX_WORD[15-k]);
            end
            @(posedge sys_clk); #1; rise_en = 1'b0;
            if (mosi !== mosi_before_rise) hold_ok = 0;   // mosi must not move on rise_en
        end
        miso = 1'b0;

        // latch the received word
        @(posedge sys_clk); #1; latch_rx = 1'b1;
        @(posedge sys_clk); #1; latch_rx = 1'b0;

        $display("  mosi at rise_en = 0x%04X (expect 0xA5C3)", mosi_captured);
        $display("  rx_data         = 0x%04X (expect 0xFF00)", rx_data);
        check("every mosi bit at rise_en matches 0xA5C3",  bit_ok == 1);
        check("mosi word at rise_en = 0xA5C3 (MSB first)", mosi_captured === TX_WORD);
        check("mosi holds its value through rise_en",      hold_ok == 1);
        check("rx_data = 0xFF00 after 8 ones then 8 zeros", rx_data === 16'hFF00);

        // ---------------------------------------------------------------
        // Test 4 (extra): load has priority over fall_en
        // ---------------------------------------------------------------
        $display("");
        $display("[ Test 4 ] (extra) load and fall_en in the same cycle");
        $display("  Expect: tx_data is loaded, no shift, mosi unchanged.");

        tx_data = 16'h8001;
        @(posedge sys_clk); #1;
        mosi_before_rise = mosi;
        load = 1'b1; fall_en = 1'b1;
        @(posedge sys_clk); #1;
        load = 1'b0; fall_en = 1'b0;
        check("load wins: tx_shift = 0x8001 (not shifted)", dut.tx_shift === 16'h8001);
        check("load wins: mosi unchanged",                   mosi === mosi_before_rise);

        @(posedge sys_clk); #1; fall_en = 1'b1;
        @(posedge sys_clk); #1; fall_en = 1'b0;
        check("next fall_en puts bit 15 (1) on mosi",        mosi === 1'b1);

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
