`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Module:      spi_cs_ctrl
// Description: Active-low chip select register.
//                deassert_cs -> cs_n = 1 on the next clock (HIGHEST priority)
//                assert_cs   -> cs_n = 0 on the next clock
//                neither     -> cs_n holds
//
// Reset:       sys_rst_n is ACTIVE LOW and synchronous. cs_n = 1 on reset.
//////////////////////////////////////////////////////////////////////////////////

module spi_cs_ctrl (
    input      sys_clk,
    input      sys_rst_n,
    input      assert_cs,
    input      deassert_cs,
    output reg cs_n
);

    always @(posedge sys_clk) begin
        if (!sys_rst_n)
            cs_n <= 1'b1;
        else if (deassert_cs)       // deassert wins if both are high
            cs_n <= 1'b1;
        else if (assert_cs)
            cs_n <= 1'b0;
    end

endmodule
