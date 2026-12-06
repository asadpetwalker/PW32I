/*
- Copyright (c) 2024 Asad Patwekar
- SPDX-License-Identifier: Apache-2.0
 */

`default_nettype none
`include "defines.vh"

module tt_um_pw32i (
    input  wire [7:0] ui_in,
    output wire [7:0] uo_out,
    input  wire [7:0] uio_in,
    output wire [7:0] uio_out,
    output wire [7:0] uio_oe,
    input  wire       ena,
    input  wire       clk,
    input  wire       rst_n
`ifdef USE_POWER_PINS
    , inout wire VPWR
    , inout wire VGND
`endif
);

    // -----------------------------------------------------------------
    // Keep unused top-level ports alive so Yosys does not prune them.
    // &{1'b0, a, b, 1'b0} is always 0, but it reads every signal so
    // they survive opt_clean. This is the standard Tiny Tapeout trick.
    // -----------------------------------------------------------------
    (* keep *) wire _unused_ok = &{1'b0, ui_in[7:4], uio_in, ena, 1'b0};

    wire cs_n = ui_in[0];
    wire sck  = ui_in[1];
    wire mosi = ui_in[2];
    wire en_run = ui_in[3];
    wire execute_mode = cs_n & en_run;

    wire               spi_mem_we;
    wire [7:0]         spi_ram_dout;
    wire [ADDRw - 1:0] spi_ram_addr;

    reg  [3:0] sram_cen;
    reg  [3:0] sram_gwen;
    reg  [7:0] sram_addr;
    reg  [7:0] sram_d0, sram_d1, sram_d2, sram_d3;

    wire [7:0]  sram_q0, sram_q1, sram_q2, sram_q3;
    wire [31:0] sram_q_word = {sram_q3, sram_q2, sram_q1, sram_q0};

    reg  [31:0] regs_b0 [0:7];
    reg  [31:0] regs_b1 [0:7];
    reg  [31:0] regs_b2 [0:7];
    reg  [31:0] regs_b3 [0:7];
    integer i0, i1, i2, i3;

    reg  [2:0]  state;
    reg  [31:0] pc;
    reg  [31:0] instr;
    reg  [31:0] rs1_dat;
    reg  [31:0] rs2_dat;

    reg  [3:0]           wb_bank_we;
    reg  [2:0]           wb_rd;
    reg                  wb_mem_re;
    reg  [3:0]           wb_mem_we;
    reg  [(ADDRw - 3):0] wb_mem_addr;
    reg  [31:0]          wb_reg_dat;

    wire                  ctrl_reg_we;
    wire [3:0]            ctrl_mem_we;
    wire                  ctrl_mem_re;
    wire                  ctrl_halt;
    wire [(ADDRw - 3):0]  ctrl_mem_addr;
    wire [31:0]           ctrl_reg_dat;
    wire [31:0]           ctrl_next_pc;

    wire [31:0] rs1_b0 = (sram_q_word[17:15] == 3'd0) ? 32'h0 : regs_b0[sram_q_word[17:15]];
    wire [31:0] rs1_b1 = regs_b1[sram_q_word[17:15]];
    wire [31:0] rs1_b2 = regs_b2[sram_q_word[17:15]];
    wire [31:0] rs1_b3 = regs_b3[sram_q_word[17:15]];

    wire [31:0] rs2_b0 = (sram_q_word[22:20] == 3'd0) ? 32'h0 : regs_b0[sram_q_word[22:20]];
    wire [31:0] rs2_b1 = regs_b1[sram_q_word[22:20]];
    wire [31:0] rs2_b2 = regs_b2[sram_q_word[22:20]];
    wire [31:0] rs2_b3 = regs_b3[sram_q_word[22:20]];

    wire wb_commit = (state == WRITEBACK && !wb_mem_re) || (state == LOAD_WB);

    SPIHandler spiHandle (
      .clk(clk), .sck(sck), .mosi(mosi), .cs_n(cs_n),
      .rst_n(rst_n), .en_run(en_run),
      .mem_we(spi_mem_we), .ram_dout(spi_ram_dout), .ram_addr(spi_ram_addr)
    );

    Controller ctrl (
      .state(state), .instr(instr), .rs1_dat(rs1_dat), .rs2_dat(rs2_dat),
      .pc(pc), .mem_dat_in(sram_q_word),
      .reg_we(ctrl_reg_we), .mem_we(ctrl_mem_we), .mem_re(ctrl_mem_re),
      .halt(ctrl_halt), .mem_addr(ctrl_mem_addr),
      .reg_dat(ctrl_reg_dat), .next_pc(ctrl_next_pc)
    );

`ifdef SYNTH
    reg [7:0] sram_b0_mem [0:15];
    reg [7:0] sram_b1_mem [0:15];
    reg [7:0] sram_b2_mem [0:15];
    reg [7:0] sram_b3_mem [0:15];
    reg [7:0] sram_q0_r, sram_q1_r, sram_q2_r, sram_q3_r;

    always @(posedge clk) begin
        if (!sram_cen[0]) begin
            if (!sram_gwen[0]) sram_b0_mem[sram_addr[3:0]] <= sram_d0;
            else               sram_q0_r <= sram_b0_mem[sram_addr[3:0]];
        end
        if (!sram_cen[1]) begin
            if (!sram_gwen[1]) sram_b1_mem[sram_addr[3:0]] <= sram_d1;
            else               sram_q1_r <= sram_b1_mem[sram_addr[3:0]];
        end
        if (!sram_cen[2]) begin
            if (!sram_gwen[2]) sram_b2_mem[sram_addr[3:0]] <= sram_d2;
            else               sram_q2_r <= sram_b2_mem[sram_addr[3:0]];
        end
        if (!sram_cen[3]) begin
            if (!sram_gwen[3]) sram_b3_mem[sram_addr[3:0]] <= sram_d3;
            else               sram_q3_r <= sram_b3_mem[sram_addr[3:0]];
        end
    end

    assign sram_q0 = sram_q0_r;
    assign sram_q1 = sram_q1_r;
    assign sram_q2 = sram_q2_r;
    assign sram_q3 = sram_q3_r;
`else
    // -----------------------------------------------------------------
    // Power pins on the SRAM macro MUST be connected to VPWR/VGND in
    // the netlist, otherwise LVS reports "unmatched pins" because the
    // layout connects them (via PDN_MACRO_CONNECTIONS) but the
    // schematic leaves them floating.
    // -----------------------------------------------------------------
    gf180mcu_ocd_ip_sram__sram256x8m8wm1 sram_b0 (
      .CLK(clk), .CEN(sram_cen[0]), .GWEN(sram_gwen[0]),
      .WEN(8'h00), .A(sram_addr), .D(sram_d0), .Q(sram_q0)
`ifdef USE_POWER_PINS
      , .VDD(VPWR), .VSS(VGND)
`endif
    );

    gf180mcu_ocd_ip_sram__sram256x8m8wm1 sram_b1 (
      .CLK(clk), .CEN(sram_cen[1]), .GWEN(sram_gwen[1]),
      .WEN(8'h00), .A(sram_addr), .D(sram_d1), .Q(sram_q1)
`ifdef USE_POWER_PINS
      , .VDD(VPWR), .VSS(VGND)
`endif
    );

    gf180mcu_ocd_ip_sram__sram256x8m8wm1 sram_b2 (
      .CLK(clk), .CEN(sram_cen[2]), .GWEN(sram_gwen[2]),
      .WEN(8'h00), .A(sram_addr), .D(sram_d2), .Q(sram_q2)
`ifdef USE_POWER_PINS
      , .VDD(VPWR), .VSS(VGND)
`endif
    );

    gf180mcu_ocd_ip_sram__sram256x8m8wm1 sram_b3 (
      .CLK(clk), .CEN(sram_cen[3]), .GWEN(sram_gwen[3]),
      .WEN(8'h00), .A(sram_addr), .D(sram_d3), .Q(sram_q3)
`ifdef USE_POWER_PINS
      , .VDD(VPWR), .VSS(VGND)
`endif
    );
`endif

    // RAM Write/Reader (unchanged)
    always @(*) begin
        sram_cen  = 4'hF;
        sram_gwen = 4'hF;
        sram_addr = 8'h00;
        sram_d0   = 8'h00;
        sram_d1   = 8'h00;
        sram_d2   = 8'h00;
        sram_d3   = 8'h00;

        if (spi_mem_we) begin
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
        end else if (execute_mode && state != HALT) begin
            sram_cen  = 4'h0;
            sram_gwen = 4'hF;
            sram_addr = pc[ADDRw - 1:2];

            if (state == MEM_ACCESS || (state == WRITEBACK && wb_mem_re) || state == LOAD_WB) begin
                sram_addr = wb_mem_addr;
            end else if (state == WRITEBACK && |wb_mem_we) begin
                sram_gwen = ~wb_mem_we;
                sram_addr = wb_mem_addr;
                sram_d0   = rs2_dat[7:0];
                sram_d1   = (wb_mem_we == 4'b0010) ? rs2_dat[7:0] : rs2_dat[15:8];
                sram_d2   = (wb_mem_we == 4'b1111) ? rs2_dat[23:16] : rs2_dat[7:0];
                sram_d3   = (wb_mem_we == 4'b1111) ? rs2_dat[31:24] : ((wb_mem_we == 4'b1100) ? rs2_dat[15:8] : rs2_dat[7:0]);
            end
        end
    end

    // Register banks (unchanged)
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (i0 = 1; i0 < 8; i0 = i0 + 1) regs_b0[i0] <= 32'h0;
        end else if (wb_commit && wb_bank_we[0] && (wb_rd != 3'd0)) begin
            regs_b0[wb_rd] <= wb_reg_dat;
        end
    end
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (i1 = 0; i1 < 8; i1 = i1 + 1) regs_b1[i1] <= 32'h0;
        end else if (wb_commit && wb_bank_we[1]) begin
            regs_b1[wb_rd] <= wb_reg_dat;
        end
    end
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (i2 = 0; i2 < 8; i2 = i2 + 1) regs_b2[i2] <= 32'h0;
        end else if (wb_commit && wb_bank_we[2]) begin
            regs_b2[wb_rd] <= wb_reg_dat;
        end
    end
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (i3 = 0; i3 < 8; i3 = i3 + 1) regs_b3[i3] <= 32'h0;
        end else if (wb_commit && wb_bank_we[3]) begin
            regs_b3[wb_rd] <= wb_reg_dat;
        end
    end

    // Controller (unchanged)
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state       <= FETCH;
            pc          <= 32'h0;
            instr       <= 32'h0;
            rs1_dat     <= 32'h0;
            rs2_dat     <= 32'h0;
            wb_bank_we  <= 4'h0;
            wb_rd       <= 3'd0;
            wb_mem_re   <= 1'b0;
            wb_mem_we   <= 4'h0;
            wb_mem_addr <= {(ADDRw - 2){1'b0}};
            wb_reg_dat  <= 32'h0;
        end else if (!execute_mode) begin
            state      <= FETCH;
            pc         <= 32'h0;
            wb_bank_we <= 4'h0;
            wb_mem_re  <= 1'b0;
            wb_mem_we  <= 4'h0;
        end else if (!spi_mem_we) begin
            case (state)
                FETCH: state <= DECODE;
                DECODE: begin
                    instr <= sram_q_word;
                    case (sram_q_word[19:18])
                        2'b00: rs1_dat <= rs1_b0;
                        2'b01: rs1_dat <= rs1_b1;
                        2'b10: rs1_dat <= rs1_b2;
                        2'b11: rs1_dat <= rs1_b3;
                    endcase
                    case (sram_q_word[24:23])
                        2'b00: rs2_dat <= rs2_b0;
                        2'b01: rs2_dat <= rs2_b1;
                        2'b10: rs2_dat <= rs2_b2;
                        2'b11: rs2_dat <= rs2_b3;
                    endcase
                    state <= EXECUTE;
                end
                EXECUTE: begin
                    if (ctrl_halt) begin
                        state <= HALT;
                    end else begin
                        pc          <= ctrl_next_pc;
                        wb_bank_we  <= ((ctrl_reg_we || ctrl_mem_re) && (instr[11:7] != 5'd0)) ? (4'b0001 << instr[11:10]) : 4'h0;
                        wb_rd       <= instr[9:7];
                        wb_mem_re   <= ctrl_mem_re;
                        wb_mem_we   <= ctrl_mem_we;
                        wb_mem_addr <= ctrl_mem_addr;
                        wb_reg_dat  <= ctrl_reg_dat;
                        state       <= ctrl_mem_re ? MEM_ACCESS : WRITEBACK;
                    end
                end
                MEM_ACCESS: state <= WRITEBACK;
                WRITEBACK: begin
                    if (wb_mem_re) begin
                        wb_reg_dat <= ctrl_reg_dat;
                        state      <= LOAD_WB;
                    end else begin
                        wb_bank_we <= 4'h0;
                        wb_mem_we  <= 4'h0;
                        state      <= FETCH;
                    end
                end
                LOAD_WB: begin
                    wb_bank_we <= 4'h0;
                    wb_mem_re  <= 1'b0;
                    state      <= FETCH;
                end
                HALT:    state <= HALT;
                default: state <= HALT;
            endcase
        end
    end

    assign uo_out  = sram_q0;
    assign uio_out = 8'b00000000;
    assign uio_oe  = 8'b00000000;

endmodule