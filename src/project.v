/*
- Copyright (c) 2024 Asad Patwekar
- SPDX-License-Identifier: Apache-2.0
 */

`default_nettype none
`include "defines.vh"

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

    // SRAM signals
    reg               sram_cen;
    reg               sram_gwen;
    reg [7:0]         sram_wen;
    reg [ADDRw - 1:0] sram_addr;
    reg [7:0]         sram_d;

    wire               core_mem_we   = 1'b0;
    wire [7:0]         core_ram_din  = 8'h00;
    wire [ADDRw - 1:0] core_ram_addr = {ADDRw{1'b0}};
    wire [7:0]         sram_q;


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

    gf180mcu_ocd_ip_sram__sram512x8m8wm1 sram_512b (
      .CLK(clk),
      .CEN(sram_cen),
      .GWEN(sram_gwen),
      .WEN(sram_wen),
      .A(sram_addr[8:0]),
      .D(sram_d),
      .Q(sram_q)
    );

    // writes SPI bytes to SRAM, or hands SRAM to core in execute_mode
    always @(posedge clk) begin
        if (!rst_n) begin
            sram_cen  <= 1'b1;
            sram_gwen <= 1'b1;
            sram_wen  <= 8'hFF;
            sram_addr <= {ADDRw{1'b0}};
            sram_d    <= 8'h00;
        end else begin
            // default: keep SRAM disabled between SPI bytes
            sram_cen  <= 1'b1;
            sram_gwen <= 1'b1;
            sram_wen  <= 8'hFF;

            if (spi_mem_we) begin
                // write full byte from spiHandle to SRAM
                sram_cen  <= 1'b0;
                sram_gwen <= 1'b0;
                sram_wen  <= 8'h00;
                sram_addr <= spi_ram_addr;
                sram_d    <= spi_ram_dout;
            end else if (execute_mode) begin
                // core owns SRAM in execute mode
                sram_cen  <= 1'b0;
                sram_gwen <= ~core_mem_we;
                sram_wen  <= core_mem_we ? 8'h00 : 8'hFF;
                sram_addr <= core_ram_addr;
                sram_d    <= core_ram_din;
            end
        end
    end

    always @(posedge clk) begin
      if (execute_mode) begin
        
      end
    end

    assign uo_out  = sram_q;
    assign uio_out = 8'b0000_0000;
    assign uio_oe  = 8'b0000_0000;


endmodule