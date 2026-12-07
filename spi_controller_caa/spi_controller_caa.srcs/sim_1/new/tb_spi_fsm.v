`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Testbench:   tb_spi_fsm   (ECE 520L Fall 2026, Design Project Part 1, 7.4)
//   fall_en / rise_en come from a simple testbench counter (no spi_clk_div).
//   Test 1: reset -> sclk = 1, busy = 0, done = 0
//   Test 2: start with spi_en = 1 -> TRANSFER, busy = 1, assert_cs and load
//           pulse once, sclk follows fall_en / rise_en
//   Test 3: after the 16th rise_en: latch_rx pulses once in the last TRANSFER
//           cycle, then DONE: deassert_cs and done pulse once (busy = 1,
//           sclk = 1, clk_div_en = 0 during DONE), then busy deasserts in IDLE
//   Test 4: start while busy -> ignored, transfer finishes, no 2nd transfer
//   Test 5: (extra) spi_en dropped mid-transfer -> transfer still finishes
//   Test 6: (extra) start with spi_en = 0 -> no transfer
//////////////////////////////////////////////////////////////////////////////////

module tb_spi_fsm;

    reg  sys_clk;
    reg  sys_rst_n;
    reg  spi_en;
    reg  start;
    reg  fall_en;
    reg  rise_en;
    wire sclk;
    wire clk_div_en;
    wire load;
    wire latch_rx;
    wire assert_cs;
    wire deassert_cs;
    wire busy;
    wire done;

    spi_fsm dut (
        .sys_clk     (sys_clk),
        .sys_rst_n   (sys_rst_n),
        .spi_en      (spi_en),
        .start       (start),
        .fall_en     (fall_en),
        .rise_en     (rise_en),
        .sclk        (sclk),
        .clk_div_en  (clk_div_en),
        .load        (load),
        .latch_rx    (latch_rx),
        .assert_cs   (assert_cs),
        .deassert_cs (deassert_cs),
        .busy        (busy),
        .done        (done)
    );

    // 50 MHz clock, 20 ns period
    initial sys_clk = 1'b0;
    always #10 sys_clk = ~sys_clk;

    localparam IDLE     = 2'b00;
    localparam TRANSFER = 2'b01;
    localparam DONE     = 2'b10;

    // ------------------------------------------------------------------
    // Simple testbench clock-divider model: a counter that makes
    // fall_en / rise_en pulses HALF_P cycles apart while clk_div_en = 1.
    // ------------------------------------------------------------------
    localparam HALF_P = 4;
    integer div_cnt;
    reg     div_phase;

    always @(posedge sys_clk) begin
        if (!sys_rst_n || !clk_div_en) begin
            div_cnt   <= 0;
            div_phase <= 1'b0;
            fall_en   <= 1'b0;
            rise_en   <= 1'b0;
        end else begin
            fall_en <= 1'b0;
            rise_en <= 1'b0;
            if (div_cnt == HALF_P - 1) begin
                div_cnt   <= 0;
                div_phase <= ~div_phase;
                if (div_phase == 1'b0) fall_en <= 1'b1;
                else                   rise_en <= 1'b1;
            end else
                div_cnt <= div_cnt + 1;
        end
    end

    // ------------------------------------------------------------------
    // Pulse counters (reset by the test before each check)
    // ------------------------------------------------------------------
    integer n_load, n_assert, n_deassert, n_latch, n_done, n_rise;
    integer sclk_follow_ok;
    integer latch_where_ok;   // latch_rx only in last TRANSFER cycle (bit_count = 16)

    always @(posedge sys_clk) begin
        if (load)        n_load     = n_load     + 1;
        if (assert_cs)   n_assert   = n_assert   + 1;
        if (deassert_cs) n_deassert = n_deassert + 1;
        if (latch_rx)    n_latch    = n_latch    + 1;
        if (done)        n_done     = n_done     + 1;
        if (rise_en && dut.state == TRANSFER) n_rise = n_rise + 1;
        if (latch_rx && !(dut.state == TRANSFER && dut.bit_count == 5'd16))
            latch_where_ok = 0;
    end

    // sclk must be 0 the cycle after fall_en and 1 the cycle after rise_en
    always @(posedge sys_clk) begin
        if (sys_rst_n && dut.state == TRANSFER) begin
            if (fall_en) #1 if (sclk !== 1'b0) sclk_follow_ok = 0;
            if (rise_en) #1 if (sclk !== 1'b1) sclk_follow_ok = 0;
        end
    end

    task clear_counts;
        begin
            n_load = 0; n_assert = 0; n_deassert = 0;
            n_latch = 0; n_done = 0; n_rise = 0;
            sclk_follow_ok = 1;
            latch_where_ok = 1;
        end
    endtask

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

    // Wait (at most 2000 cycles) until the FSM is in DONE, sampled 1 ns after an edge
    task wait_for_done_state;
        integer guard;
        begin
            guard = 0;
            while (dut.state !== DONE && guard < 2000) begin
                @(posedge sys_clk); #1;
                guard = guard + 1;
            end
        end
    endtask

    task pulse_start;
        begin
            start = 1'b1;
            @(posedge sys_clk); #1;
            start = 1'b0;
        end
    endtask

    integer i, idle_ok;

    initial begin
        fail_count = 0;
        pass_count = 0;
        sys_rst_n  = 1'b0;
        spi_en     = 1'b0;
        start      = 1'b0;
        clear_counts;

        $display("");
        $display("============================================================");
        $display("  TESTBENCH: tb_spi_fsm");
        $display("============================================================");

        // ---------------------------------------------------------------
        // Test 1: Reset behavior
        // ---------------------------------------------------------------
        $display("");
        $display("[ Test 1 ] Reset behavior");
        $display("  sys_rst_n=0 for 5 cycles. Expect sclk=1, busy=0, done=0.");

        repeat (5) @(posedge sys_clk);
        #1 sys_rst_n = 1'b1;
        @(posedge sys_clk); #1;
        $display("  sclk=%0b busy=%0b done=%0b (expect 1 0 0)", sclk, busy, done);
        check("sclk=1 after 5-cycle reset", sclk === 1'b1);
        check("busy=0 after 5-cycle reset", busy === 1'b0);
        check("done=0 after 5-cycle reset", done === 1'b0);
        check("state=IDLE after reset",     dut.state === IDLE);

        repeat (2) @(posedge sys_clk); #1;

        // ---------------------------------------------------------------
        // Test 2: IDLE -> TRANSFER
        // ---------------------------------------------------------------
        $display("");
        $display("[ Test 2 ] spi_en=1, pulse start");
        $display("  Expect: TRANSFER, busy=1, assert_cs and load pulse 1 cycle,");
        $display("          sclk follows fall_en (0) and rise_en (1).");

        clear_counts;
        spi_en = 1'b1;
        pulse_start;
        // now in the 1st cycle of TRANSFER
        $display("  state=%0d busy=%0b assert_cs=%0b load=%0b clk_div_en=%0b (expect 1 1 1 1 1)",
                 dut.state, busy, assert_cs, load, clk_div_en);
        check("state=TRANSFER after start",           dut.state === TRANSFER);
        check("busy=1 in TRANSFER",                   busy       === 1'b1);
        check("assert_cs=1 in 1st cycle of TRANSFER", assert_cs  === 1'b1);
        check("load=1 in 1st cycle of TRANSFER",      load       === 1'b1);
        check("clk_div_en=1 in TRANSFER",             clk_div_en === 1'b1);
        check("bit_count cleared at start",           dut.bit_count === 5'd0);

        @(posedge sys_clk); #1;
        check("assert_cs back to 0 after one cycle",  assert_cs === 1'b0);
        check("load back to 0 after one cycle",       load      === 1'b0);

        // first SCLK low/high
        while (!fall_en) begin @(posedge sys_clk); #1; end
        @(posedge sys_clk); #1;
        $display("  sclk after first fall_en = %0b (expect 0)", sclk);
        check("sclk=0 after first fall_en", sclk === 1'b0);
        while (!rise_en) begin @(posedge sys_clk); #1; end
        @(posedge sys_clk); #1;
        $display("  sclk after first rise_en = %0b (expect 1)", sclk);
        check("sclk=1 after first rise_en", sclk === 1'b1);

        // ---------------------------------------------------------------
        // Test 3: TRANSFER -> DONE -> IDLE
        // ---------------------------------------------------------------
        $display("");
        $display("[ Test 3 ] After the 16th rise_en");
        $display("  Expect: latch_rx=1 in the last TRANSFER cycle (bit_count=16).");
        $display("  DONE cycle: done=1, deassert_cs=1, busy=1, sclk=1, clk_div_en=0.");
        $display("  Next cycle: IDLE, busy=0, pulses gone.");

        wait_for_done_state;
        $display("  DONE: done=%0b deassert_cs=%0b latch_rx=%0b busy=%0b sclk=%0b clk_div_en=%0b",
                 done, deassert_cs, latch_rx, busy, sclk, clk_div_en);
        $display("        (expect 1 1 0 1 1 0)");
        check("16 rise_en pulses counted in TRANSFER", n_rise == 16);
        check("bit_count = 16 in DONE",                dut.bit_count === 5'd16);
        check("done=1 in DONE",                        done        === 1'b1);
        check("deassert_cs=1 in DONE",                 deassert_cs === 1'b1);
        check("latch_rx pulsed once, in last TRANSFER cycle", n_latch == 1 && latch_where_ok == 1);
        check("latch_rx=0 in DONE (already done)",     latch_rx    === 1'b0);
        check("busy=1 in DONE",                        busy        === 1'b1);
        check("sclk=1 in DONE",                        sclk        === 1'b1);
        check("clk_div_en=0 in DONE",                  clk_div_en  === 1'b0);
        check("sclk followed fall_en/rise_en all transfer", sclk_follow_ok == 1);

        @(posedge sys_clk); #1;
        $display("  next cycle: state=%0d busy=%0b done=%0b (expect 0 0 0)", dut.state, busy, done);
        check("back to IDLE after one DONE cycle",     dut.state === IDLE);
        check("busy=0 back in IDLE",                   busy      === 1'b0);
        check("sclk=1 back in IDLE",                   sclk      === 1'b1);
        check("done pulsed exactly once",              n_done     == 1);
        check("deassert_cs pulsed exactly once",       n_deassert == 1);
        check("latch_rx pulsed exactly once",          n_latch    == 1);
        check("load pulsed exactly once",              n_load     == 1);
        check("assert_cs pulsed exactly once",         n_assert   == 1);

        repeat (5) @(posedge sys_clk); #1;

        // ---------------------------------------------------------------
        // Test 4: start while busy
        // ---------------------------------------------------------------
        $display("");
        $display("[ Test 4 ] start pulsed while busy=1");
        $display("  Expect: transfer completes normally, NO second transfer after.");

        clear_counts;
        pulse_start;
        repeat (40) @(posedge sys_clk); #1;       // about 5 bits in
        $display("  busy mid-transfer = %0b (expect 1)", busy);
        check("busy=1 mid-transfer", busy === 1'b1);
        pulse_start;                              // should be ignored
        check("still in TRANSFER after extra start",   dut.state === TRANSFER);

        wait_for_done_state;
        check("transfer completed: 16 rise_en",        n_rise == 16);
        check("transfer completed: done=1 in DONE",    done   === 1'b1);

        idle_ok = 1;
        for (i = 0; i < 30; i = i + 1) begin
            @(posedge sys_clk); #1;
            if (busy !== 1'b0 || dut.state !== IDLE) idle_ok = 0;
        end
        check("no second transfer: stays IDLE, busy=0", idle_ok == 1);
        check("no second transfer: load pulsed once",   n_load   == 1);
        check("no second transfer: assert_cs once",     n_assert == 1);

        // ---------------------------------------------------------------
        // Test 5 (extra): spi_en dropped mid-transfer
        // ---------------------------------------------------------------
        $display("");
        $display("[ Test 5 ] (extra) spi_en 1 -> 0 during a transfer");
        $display("  Expect: spi_en only checked at start, transfer completes.");

        clear_counts;
        pulse_start;
        repeat (20) @(posedge sys_clk); #1;
        spi_en = 1'b0;
        wait_for_done_state;
        check("transfer completes with spi_en=0 mid-way", n_rise == 16 && done === 1'b1);

        repeat (3) @(posedge sys_clk); #1;

        // ---------------------------------------------------------------
        // Test 6 (extra): start with spi_en = 0
        // ---------------------------------------------------------------
        $display("");
        $display("[ Test 6 ] (extra) start with spi_en=0");
        $display("  Expect: stays IDLE, no load / assert_cs.");

        clear_counts;
        pulse_start;
        repeat (10) @(posedge sys_clk); #1;
        check("spi_en=0: stays IDLE",           dut.state === IDLE);
        check("spi_en=0: busy=0",               busy === 1'b0);
        check("spi_en=0: no load or assert_cs", n_load == 0 && n_assert == 0);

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
