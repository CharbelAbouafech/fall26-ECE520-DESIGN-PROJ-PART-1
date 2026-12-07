`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Module:      spi_fsm
// Description: Sequencer for one 16-bit SPI Mode 3 transfer.
//              All outputs are registered, so each output is set on the
//              clock edge that ENTERS the state it belongs to.
//
//   State     | sclk   | busy | clk_div_en | one-cycle pulses during state
//   ----------+--------+------+------------+-------------------------------------
//   IDLE      | 1      | 0    | 0          | -
//   TRANSFER  | toggles| 1    | 1          | load, assert_cs   (1st cycle)
//             |        |      |            | latch_rx          (last cycle)
//   DONE      | 1      | 1    | 0          | done, deassert_cs
//
//   IDLE     -> TRANSFER : start && spi_en  (spi_en checked only here)
//   TRANSFER -> DONE     : one cycle after the 16th rise_en (bit_count = 16).
//                          That extra TRANSFER cycle is the latch_rx cycle,
//                          so rx_data is ALREADY valid while done = 1
//                          (Part 2 copies rx_data when it sees done).
//   DONE     -> IDLE     : always, after one cycle
//
// Reset:       sys_rst_n is ACTIVE LOW and synchronous.
//////////////////////////////////////////////////////////////////////////////////

module spi_fsm (
    input      sys_clk,
    input      sys_rst_n,
    input      spi_en,
    input      start,
    input      fall_en,
    input      rise_en,
    output reg sclk,
    output reg clk_div_en,
    output reg load,
    output reg latch_rx,
    output reg assert_cs,
    output reg deassert_cs,
    output reg busy,
    output reg done
);

    localparam IDLE     = 2'b00;
    localparam TRANSFER = 2'b01;
    localparam DONE     = 2'b10;

    reg [1:0] state;
    reg [4:0] bit_count;

    always @(posedge sys_clk) begin
        if (!sys_rst_n) begin
            state       <= IDLE;
            bit_count   <= 5'd0;
            sclk        <= 1'b1;
            clk_div_en  <= 1'b0;
            load        <= 1'b0;
            latch_rx    <= 1'b0;
            assert_cs   <= 1'b0;
            deassert_cs <= 1'b0;
            busy        <= 1'b0;
            done        <= 1'b0;
        end else begin
            // Default: single-cycle strobes are low unless set below
            load        <= 1'b0;
            latch_rx    <= 1'b0;
            assert_cs   <= 1'b0;
            deassert_cs <= 1'b0;
            done        <= 1'b0;

            case (state)
                IDLE: begin
                    sclk       <= 1'b1;
                    clk_div_en <= 1'b0;
                    busy       <= 1'b0;
                    if (start && spi_en) begin
                        // Outputs for the 1st cycle of TRANSFER
                        state      <= TRANSFER;
                        load       <= 1'b1;
                        assert_cs  <= 1'b1;
                        clk_div_en <= 1'b1;
                        busy       <= 1'b1;
                        bit_count  <= 5'd0;
                    end
                end

                TRANSFER: begin
                    busy <= 1'b1;
                    if (bit_count == 5'd16) begin
                        // Last TRANSFER cycle: latch_rx is high right now,
                        // rx_data updates at the end of this cycle.
                        // Outputs for the DONE cycle
                        state       <= DONE;
                        done        <= 1'b1;
                        deassert_cs <= 1'b1;
                        clk_div_en  <= 1'b0;
                        sclk        <= 1'b1;
                    end else begin
                        clk_div_en <= 1'b1;
                        if (fall_en)
                            sclk <= 1'b0;
                        if (rise_en) begin
                            sclk      <= 1'b1;
                            bit_count <= bit_count + 5'd1;
                            if (bit_count == 5'd15)
                                // 16th rising edge: bit_count becomes 16,
                                // latch_rx is high in the next (last) cycle
                                latch_rx <= 1'b1;
                        end
                    end
                end

                DONE: begin
                    // Outputs for the IDLE state that follows
                    sclk       <= 1'b1;
                    clk_div_en <= 1'b0;
                    busy       <= 1'b0;
                    state      <= IDLE;
                end

                default: state <= IDLE;
            endcase
        end
    end

endmodule
