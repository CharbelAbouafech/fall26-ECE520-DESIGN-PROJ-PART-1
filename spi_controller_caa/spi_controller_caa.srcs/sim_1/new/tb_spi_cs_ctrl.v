`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Testbench:   tb_spi_cs_ctrl   (ECE 520L Fall 2026, Design Project Part 1, 7.3)
//   Test 1: reset -> cs_n = 1
//   Test 2: pulse assert_cs -> cs_n = 0 next cycle, holds low
//   Test 3: pulse deassert_cs -> cs_n = 1 next cycle, holds high
//   Test 4: (extra) assert_cs and deassert_cs together -> deassert wins
//////////////////////////////////////////////////////////////////////////////////

module tb_spi_cs_ctrl;

    reg  sys_clk;
    reg  sys_rst_n;
    reg  assert_cs;
    reg  deassert_cs;
    wire cs_n;

    spi_cs_ctrl dut (
        .sys_clk     (sys_clk),
        .sys_rst_n   (sys_rst_n),
        .assert_cs   (assert_cs),
        .deassert_cs (deassert_cs),
        .cs_n        (cs_n)
    );

    // 50 MHz clock, 20 ns period
    initial sys_clk = 1'b0;
    always #10 sys_clk = ~sys_clk;

    integer fail_count;
    integer pass_count;
    integer i, hold_ok;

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

    initial begin
        fail_count  = 0;
        pass_count  = 0;
        sys_rst_n   = 1'b0;
        assert_cs   = 1'b0;
        deassert_cs = 1'b0;

        $display("");
        $display("============================================================");
        $display("  TESTBENCH: tb_spi_cs_ctrl");
        $display("============================================================");

        // ---------------------------------------------------------------
        // Test 1: Reset behavior
        // ---------------------------------------------------------------
        $display("");
        $display("[ Test 1 ] Reset behavior");
        $display("  sys_rst_n=0 for 5 cycles. Expect cs_n=1 after release.");

        repeat (5) @(posedge sys_clk);
        #1 sys_rst_n = 1'b1;
        @(posedge sys_clk); #1;
        $display("  cs_n = %0b (expect 1)", cs_n);
        check("cs_n=1 after 5-cycle reset", cs_n === 1'b1);

        // ---------------------------------------------------------------
        // Test 2: assert_cs
        // ---------------------------------------------------------------
        $display("");
        $display("[ Test 2 ] Pulse assert_cs for one cycle");
        $display("  Expect: cs_n=0 on the following cycle, holds low.");

        assert_cs = 1'b1;
        @(posedge sys_clk); #1;
        assert_cs = 1'b0;
        $display("  cs_n after assert_cs = %0b (expect 0)", cs_n);
        check("cs_n=0 one cycle after assert_cs", cs_n === 1'b0);

        hold_ok = 1;
        for (i = 0; i < 5; i = i + 1) begin
            @(posedge sys_clk); #1;
            if (cs_n !== 1'b0) hold_ok = 0;
        end
        check("cs_n holds low for 5 more cycles", hold_ok == 1);

        // ---------------------------------------------------------------
        // Test 3: deassert_cs
        // ---------------------------------------------------------------
        $display("");
        $display("[ Test 3 ] Pulse deassert_cs for one cycle");
        $display("  Expect: cs_n=1 on the following cycle, holds high.");

        deassert_cs = 1'b1;
        @(posedge sys_clk); #1;
        deassert_cs = 1'b0;
        $display("  cs_n after deassert_cs = %0b (expect 1)", cs_n);
        check("cs_n=1 one cycle after deassert_cs", cs_n === 1'b1);

        hold_ok = 1;
        for (i = 0; i < 5; i = i + 1) begin
            @(posedge sys_clk); #1;
            if (cs_n !== 1'b1) hold_ok = 0;
        end
        check("cs_n holds high for 5 more cycles", hold_ok == 1);

        // ---------------------------------------------------------------
        // Test 4 (extra): simultaneous requests
        // ---------------------------------------------------------------
        $display("");
        $display("[ Test 4 ] (extra) assert_cs and deassert_cs in the same cycle");
        $display("  Expect: deassert_cs wins, cs_n=1 (from cs_n=0 and from cs_n=1).");

        // starting from cs_n = 0
        assert_cs = 1'b1;
        @(posedge sys_clk); #1;
        assert_cs = 1'b0;
        check("setup: cs_n=0", cs_n === 1'b0);
        assert_cs = 1'b1; deassert_cs = 1'b1;
        @(posedge sys_clk); #1;
        assert_cs = 1'b0; deassert_cs = 1'b0;
        check("both high from cs_n=0 -> cs_n=1", cs_n === 1'b1);

        // starting from cs_n = 1
        assert_cs = 1'b1; deassert_cs = 1'b1;
        @(posedge sys_clk); #1;
        assert_cs = 1'b0; deassert_cs = 1'b0;
        check("both high from cs_n=1 -> cs_n stays 1", cs_n === 1'b1);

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
