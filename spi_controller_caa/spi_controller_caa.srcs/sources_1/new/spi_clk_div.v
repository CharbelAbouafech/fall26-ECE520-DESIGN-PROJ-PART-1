`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Module:      spi_clk_div
// Description: Makes two single-cycle enable pulses in the sys_clk domain:
//                fall_en -> one pulse at each SCLK falling-edge event
//                rise_en -> one pulse at each SCLK rising-edge event
//              No divided clock is created. SCLK itself is a registered
//              output of spi_fsm.
//
//              SCLK frequency = sys_clk / (2 * (clk_div + 1))
//              e.g. clk_div = 24 -> 50 MHz / 50 = 1 MHz
//
//              counter counts 0 .. clk_div, then wraps (one SCLK half period).
//              phase picks which edge a wrap stands for:
//                phase = 0 at wrap -> fall_en   (first pulse after en = 1)
//                phase = 1 at wrap -> rise_en
//
// Reset:       sys_rst_n is ACTIVE LOW and synchronous.
//////////////////////////////////////////////////////////////////////////////////

module spi_clk_div (
    input            sys_clk,
    input            sys_rst_n,
    input      [7:0] clk_div,
    input            en,
    output reg       fall_en,
    output reg       rise_en
);

    reg [7:0] counter;
    reg       phase;   // 0 = high half (ends with fall_en), 1 = low half (ends with rise_en)

    always @(posedge sys_clk) begin
        if (!sys_rst_n) begin
            counter <= 8'd0;
            phase   <= 1'b0;
            fall_en <= 1'b0;
            rise_en <= 1'b0;
        end else if (!en) begin
            // Enable gating: clear counter and phase, no pulses
            counter <= 8'd0;
            phase   <= 1'b0;
            fall_en <= 1'b0;
            rise_en <= 1'b0;
        end else begin
            fall_en <= 1'b0;
            rise_en <= 1'b0;
            // ">=" (not "==") so that if clk_div is lowered below the
            // current count, the counter wraps on the next cycle instead
            // of running all the way up to 255.
            if (counter >= clk_div) begin
                counter <= 8'd0;
                phase   <= ~phase;
                if (phase == 1'b0)
                    fall_en <= 1'b1;
                else
                    rise_en <= 1'b1;
            end else
                counter <= counter + 8'd1;
        end
    end

endmodule
