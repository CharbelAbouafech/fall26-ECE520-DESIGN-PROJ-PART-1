`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Module:      spi_shift_reg
// Description: Serial data path of the SPI master (Mode 3, MSB first).
//                fall_en : mosi <= MSB of tx_shift, then tx_shift shifts left
//                rise_en : rx_shift shifts left, miso goes into the LSB
//                load    : tx_data -> tx_shift (has priority over fall_en)
//                latch_rx: rx_shift -> rx_data
//
//              mosi is a REGISTER. It changes only on fall_en and holds
//              between fall_en pulses, so bit 15 is on mosi at the 1st SCLK
//              rising edge and bit 0 is on mosi at the 16th.
//
//              PMOD ALS: 8-bit ADC result = (rx_data >> 5) & 0xFF
//
// Reset:       sys_rst_n is ACTIVE LOW and synchronous.
//////////////////////////////////////////////////////////////////////////////////

module spi_shift_reg (
    input             sys_clk,
    input             sys_rst_n,
    input             fall_en,
    input             rise_en,
    input             load,
    input      [15:0] tx_data,
    input             miso,
    input             latch_rx,
    output reg        mosi,
    output reg [15:0] rx_data
);

    reg [15:0] tx_shift;
    reg [15:0] rx_shift;

    always @(posedge sys_clk) begin
        if (!sys_rst_n) begin
            tx_shift <= 16'd0;
            rx_shift <= 16'd0;
            rx_data  <= 16'd0;
            mosi     <= 1'b0;
        end else begin
            // Transmit side: load takes priority over fall_en
            if (load)
                tx_shift <= tx_data;
            else if (fall_en) begin
                mosi     <= tx_shift[15];              // put current MSB on the line
                tx_shift <= {tx_shift[14:0], 1'b0};    // then shift left
            end

            // Receive side: sample miso on the SCLK rising-edge event
            if (rise_en)
                rx_shift <= {rx_shift[14:0], miso};

            // Capture the finished 16-bit word
            if (latch_rx)
                rx_data <= rx_shift;
        end
    end

endmodule
