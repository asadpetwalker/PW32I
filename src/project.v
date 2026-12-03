/*
- Copyright (c) 2024 Asad Patwekar
- SPDX-License-Identifier: Apache-2.0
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

    wire               spi_mem_we;
    wire [7:0]         spi_ram_dout;
    wire [ADDRw - 1:0] spi_ram_addr;

    assign uo_out  = 8'b0000_0000;
    assign uio_out = 8'b0000_0000;
    assign uio_oe  = 8'b0000_0000;

    SPIHandler spiHandle (
      .clk(clk),
      .sck(sck),
      .mosi(mosi),
      .cs_n(cs_n),
      .rst_n(rst_n),
      .en_run(en_run),
      .mem_we(spi_mem_we),
      .ram_dout(spi_ram_dout),
      .ram_addr(spi_ram_addr)
    );

endmodule