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
    reg  [3:0] sram_cen;
    reg  [3:0] sram_gwen;
    reg  [7:0] sram_wen;
    reg  [7:0] sram_addr;
    reg  [7:0] sram_d;

    wire [7:0]  core_ram_addr = 8'h00;
    wire [7:0]  sram_q0, sram_q1, sram_q2, sram_q3;
    wire [31:0] sram_q_word = {sram_q3, sram_q2, sram_q1, sram_q0};

    reg  [2:0]  state;
    reg  [3:0]  sflags;
    reg  [31:0] instr;

    wire [6:0] opcode = instr[6:0];
    wire [4:0] rd     = instr[11:7];
    wire [2:0] funct3 = instr[14:12];
    wire [4:0] rs1    = instr[19:15];
    wire [4:0] rs2    = instr[24:20];
    wire [6:0] funct7 = instr[31:25];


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

    Controller ctrl (
      .clk(clk),
      .rst_n(rst_n),
      .sflags(sflags),
      .state(state),
      .opcode(opcode),
      .rd(rd),
      .funct3(funct3),
      .rs1(rs1),
      .rs2(rs2),
      .funct7(funct7)
    );

    gf180mcu_ocd_ip_sram__sram256x8m8wm1 sram_b0 (
      .CLK(clk),
      .CEN(sram_cen[0]),
      .GWEN(sram_gwen[0]),
      .WEN(sram_wen),
      .A(sram_addr),
      .D(sram_d),
      .Q(sram_q0)
    );

    gf180mcu_ocd_ip_sram__sram256x8m8wm1 sram_b1 (
      .CLK(clk),
      .CEN(sram_cen[1]),
      .GWEN(sram_gwen[1]),
      .WEN(sram_wen),
      .A(sram_addr),
      .D(sram_d),
      .Q(sram_q1)
    );

    gf180mcu_ocd_ip_sram__sram256x8m8wm1 sram_b2 (
      .CLK(clk),
      .CEN(sram_cen[2]),
      .GWEN(sram_gwen[2]),
      .WEN(sram_wen),
      .A(sram_addr),
      .D(sram_d),
      .Q(sram_q2)
    );

    gf180mcu_ocd_ip_sram__sram256x8m8wm1 sram_b3 (
      .CLK(clk),
      .CEN(sram_cen[3]),
      .GWEN(sram_gwen[3]),
      .WEN(sram_wen),
      .A(sram_addr),
      .D(sram_d),
      .Q(sram_q3)
    );

    // RAM Write/Reader
    always @(*) begin
        sram_cen  = 4'b1111;
        sram_gwen = 4'b1111;
        sram_wen  = 8'hFF;
        sram_addr = 8'h00;
        sram_d    = 8'h00;

        if (spi_mem_we) begin
            sram_wen  = 8'h00;
            sram_addr = spi_ram_addr[ADDRw - 1:2];
            sram_d    = spi_ram_dout;

            case (spi_ram_addr[1:0])
                2'b00: begin sram_cen = 4'b1110; sram_gwen = 4'b1110; end
                2'b01: begin sram_cen = 4'b1101; sram_gwen = 4'b1101; end
                2'b10: begin sram_cen = 4'b1011; sram_gwen = 4'b1011; end
                2'b11: begin sram_cen = 4'b0111; sram_gwen = 4'b0111; end
            endcase
        end else if (execute_mode) begin
            if (state == FETCH) begin
                sram_cen  = 4'0;
                sram_gwen = 4'hF;
                sram_addr = core_ram_addr;
            end
        end
    end

    // Controller Block
    always @(posedge clk) begin
        if (!rst_n) begin
            state  <= FETCH;
            sflags <= 4'h0;
            instr  <= 32'h0;
        end else if (!execute_mode) begin
            state  <= FETCH;
        end else if (!spi_mem_we) begin
            case (state)
                FETCH: begin
                    state <= DECODE;
                end

                DECODE: begin
                    instr <= sram_q_word;
                    state <= EXECUTE;
                end

                EXECUTE: begin
                    state <= HALT;
                end

                HALT: begin
                    state <= HALT;
                end

                default: begin
                    state <= HALT;
                end
            endcase
        end
    end

    assign uo_out  = sram_q0;
    assign uio_out = 8'b0000_0000;
    assign uio_oe  = 8'b0000_0000;

endmodule