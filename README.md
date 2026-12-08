# ECE 520/L - Design Project Part 1: SPI Master

**Author: Charbel Abou Afech**

## Overview

This part builds a 16-bit SPI master in Verilog for the Zybo Z7-10. It uses SPI Mode 3, where the clock idles high, data goes out on the falling edge, and data comes in on the rising edge. Each transfer sends and receives 16 bits at the same time, MSB first.

## Design Summary

The design has four small modules and a top module. spi_clk_div makes the SPI clock timing from the 50 MHz system clock, and clk_div sets the speed. spi_shift_reg shifts data out on MOSI and shifts data in from MISO. spi_cs_ctrl drives the chip select line. spi_fsm controls the transfer with three states: IDLE, TRANSFER, and DONE. spi_master connects all four modules together.

A transfer only starts when spi_en is 1 and start is pulsed. During the transfer busy is high, and when it ends done goes high for one clock and rx_data holds the received word.

## Verification and Results

Each module has its own self-checking testbench, and tb_spi_master tests the full design with a model of a SPI slave. The tests check reset, the clock timing, sending and receiving data, chip select timing, start while busy, and spi_en = 0. All tests passed.

<!-- Add screenshots here -->

## Known Issues or Limitations

No known issues. The design works as intended.

## References

Course lecture materials for ECE 520/L.
