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
    reg  [7:0] sram_d0, sram_d1, sram_d2, sram_d3;

    wire [7:0]  sram_q0, sram_q1, sram_q2, sram_q3;
    wire [31:0] sram_q_word = {sram_q3, sram_q2, sram_q1, sram_q0};

    // Registers
    reg  [31:0] regs [0:31];
    integer i;

    reg  [2:0]  state;
    reg  [31:0] pc;
    reg  [31:0] instr;

    wire [6:0] opcode = instr[6:0];
    wire [4:0] rd     = instr[11:7];
    wire [2:0] funct3 = instr[14:12];
    wire [4:0] rs1    = instr[19:15];
    wire [4:0] rs2    = instr[24:20];
    wire [6:0] funct7 = instr[31:25];

    wire [31:0] rs1_dat = (rs1 == 5'd0) ? 32'h0 : regs[rs1];
    wire [31:0] rs2_dat = (rs2 == 5'd0) ? 32'h0 : regs[rs2];
    wire [3:0]  sflags  = {1'b0, (rs1_dat < rs2_dat), ($signed(rs1_dat) < $signed(rs2_dat)), (rs1_dat == rs2_dat)};

    wire                  ctrl_reg_we;
    wire [3:0]            ctrl_mem_we;
    wire                  ctrl_mem_re;
    wire                  ctrl_halt;
    wire [(ADDRw - 1):0]  ctrl_mem_addr;
    wire [4:0]            ctrl_reg_addr;
    wire [31:0]           ctrl_reg_dat;
    wire [31:0]           ctrl_mem_dat;
    wire [31:0]           ctrl_next_pc;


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
      .instr(instr),
      .opcode(opcode),
      .rd(rd),
      .funct3(funct3),
      .rs1(rs1),
      .rs2(rs2),
      .funct7(funct7),
      .rs1_dat(rs1_dat),
      .rs2_dat(rs2_dat),
      .pc(pc),
      .mem_dat_in(sram_q_word),
      .reg_we(ctrl_reg_we),
      .mem_we(ctrl_mem_we),
      .mem_re(ctrl_mem_re),
      .halt(ctrl_halt),
      .mem_addr(ctrl_mem_addr),
      .reg_addr(ctrl_reg_addr),
      .reg_dat(ctrl_reg_dat),
      .mem_dat(ctrl_mem_dat),
      .next_pc(ctrl_next_pc)
    );

    gf180mcu_ocd_ip_sram__sram256x8m8wm1 sram_b0 (
      .CLK(clk),
      .CEN(sram_cen[0]),
      .GWEN(sram_gwen[0]),
      .WEN(sram_wen),
      .A(sram_addr),
      .D(sram_d0),
      .Q(sram_q0)
    );

    gf180mcu_ocd_ip_sram__sram256x8m8wm1 sram_b1 (
      .CLK(clk),
      .CEN(sram_cen[1]),
      .GWEN(sram_gwen[1]),
      .WEN(sram_wen),
      .A(sram_addr),
      .D(sram_d1),
      .Q(sram_q1)
    );

    gf180mcu_ocd_ip_sram__sram256x8m8wm1 sram_b2 (
      .CLK(clk),
      .CEN(sram_cen[2]),
      .GWEN(sram_gwen[2]),
      .WEN(sram_wen),
      .A(sram_addr),
      .D(sram_d2),
      .Q(sram_q2)
    );

    gf180mcu_ocd_ip_sram__sram256x8m8wm1 sram_b3 (
      .CLK(clk),
      .CEN(sram_cen[3]),
      .GWEN(sram_gwen[3]),
      .WEN(sram_wen),
      .A(sram_addr),
      .D(sram_d3),
      .Q(sram_q3)
    );

    // RAM Write/Reader
    always @(*) begin
        sram_cen  = 4'b1111;
        sram_gwen = 4'b1111;
        sram_wen  = 8'hFF;
        sram_addr = 8'h00;
        sram_d0   = 8'h00;
        sram_d1   = 8'h00;
        sram_d2   = 8'h00;
        sram_d3   = 8'h00;

        if (spi_mem_we) begin
            sram_wen  = 8'h00;
            sram_addr = spi_ram_addr[ADDRw - 1:2];
            sram_d0   = spi_ram_dout;
            sram_d1   = spi_ram_dout;
            sram_d2   = spi_ram_dout;
            sram_d3   = spi_ram_dout;

            case (spi_ram_addr[1:0])
                2'b00: begin sram_cen = 4'b1110; sram_gwen = 4'b1110; end
                2'b01: begin sram_cen = 4'b1101; sram_gwen = 4'b1101; end
                2'b10: begin sram_cen = 4'b1011; sram_gwen = 4'b1011; end
                2'b11: begin sram_cen = 4'b0111; sram_gwen = 4'b0111; end
            endcase
        end else if (execute_mode) begin
            if (state == FETCH) begin
                sram_cen  = 4'h0;
                sram_gwen = 4'hF;
                sram_addr = pc[ADDRw - 1:2];
            end else if (state == EXECUTE && ctrl_mem_re) begin
                sram_cen  = 4'h0;
                sram_gwen = 4'hF;
                sram_addr = ctrl_mem_addr[ADDRw - 1:2];
            end else if (state == EXECUTE && |ctrl_mem_we) begin
                sram_cen  = ~ctrl_mem_we;
                sram_gwen = ~ctrl_mem_we;
                sram_wen  = 8'h00;
                sram_addr = ctrl_mem_addr[ADDRw - 1:2];
                sram_d0   = ctrl_mem_dat[7:0];
                sram_d1   = ctrl_mem_dat[15:8];
                sram_d2   = ctrl_mem_dat[23:16];
                sram_d3   = ctrl_mem_dat[31:24];
            end
        end
    end

    // Controller Block
    always @(posedge clk) begin
        if (!rst_n) begin
            state <= FETCH;
            pc    <= 32'h0;
            instr <= 32'h0;
            for (i = 0; i < 32; i = i + 1)
                regs[i] <= 32'h0;
        end else if (!execute_mode) begin
            state <= FETCH;
            pc    <= 32'h0;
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
                    if (ctrl_halt) begin
                        state <= HALT;
                    end else if (ctrl_mem_re) begin
                        state <= WRITEBACK;
                    end else begin
                        if (ctrl_reg_we && (ctrl_reg_addr != 5'd0))
                            regs[ctrl_reg_addr] <= ctrl_reg_dat;
                        pc    <= ctrl_next_pc;
                        state <= FETCH;
                    end
                end

                WRITEBACK: begin
                    if (ctrl_reg_we && (ctrl_reg_addr != 5'd0))
                        regs[ctrl_reg_addr] <= ctrl_reg_dat;
                    pc    <= ctrl_next_pc;
                    state <= FETCH;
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
    assign uio_out = 8'b00000000;
    assign uio_oe  = 8'b00000000;

endmodule