/*
 * Copyright (c) 2024 Asad Patwekar
 * SPDX-License-Identifier: Apache-2.0
 */

`default_nettype none

module tt_um_pw32i (
    input  wire [7:0] ui_in,    // Dedicated inputs
    output wire [7:0] uo_out,   // Dedicated outputs
    input  wire [7:0] uio_in,   // IOs: Input path
    output wire [7:0] uio_out,  // IOs: Output path
    output wire [7:0] uio_oe,   // IOs: Enable path (active high: 0=input, 1=output)
    input  wire       ena,      // always 1 when the design is powered, so you can ignore it
    input  wire       clk,      // clock
    input  wire       rst_n     // reset_n - low to reset
);

    wire cs_n = ui_in[0]; // spi: write to memory
    wire sck  = ui_in[1]; // spi: clock
    wire mosi = ui_in[2]; // spi: data

    wire en_run = ui_in[3]; // run mode

    wire execute_mode = cs_n & en_run; // will only start executing if both write to memory and run mode

    




endmodule
