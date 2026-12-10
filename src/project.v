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
    reg  [7:0] sram_addr;
    reg  [7:0] sram_d0, sram_d1, sram_d2, sram_d3;

    wire [7:0]  sram_q0, sram_q1, sram_q2, sram_q3;
    wire [31:0] sram_q_word = {sram_q3, sram_q2, sram_q1, sram_q0};

    // Registers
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
    reg  [32:0] op_acc;
    reg  [31:0] op_aux;
    reg  [31:0] op_z;
    reg  [4:0]  iter_cnt;
    reg  [2:0]  sub_step;
    reg         cordic_d;
    reg         cordic_load_x;
    reg         cordic_load_y;
    reg         cordic_fpu_wait;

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
    wire                  ctrl_is_multi;
    wire                  ctrl_is_mul;
    wire                  ctrl_is_fpu_multi;
    wire                  ctrl_cordic_d_now;
    wire [32:0]           ctrl_alu_sum;
    wire                  ctrl_alu_cout;
    wire [31:0]           ctrl_imm_i;
    wire                  ctrl_fp_a_ge_b;
    wire [7:0]            ctrl_fp_exp_diff;
    wire                  ctrl_f2i_fast_a;
    wire                  ctrl_f2i_fast_b;
    wire [31:0]           ctrl_f2i_fast_a_val;
    wire [31:0]           ctrl_f2i_fast_b_val;

    wire [47:0] mul_prod48    = {ctrl_alu_sum[24:0], op_acc[23:1]};
    wire [24:0] div_sub       = ctrl_alu_cout ? ctrl_alu_sum[24:0] : op_aux[24:0];
    wire [26:0] div_q_next    = {op_acc[25:0], ctrl_alu_cout};
    wire [31:0] cordic_res_q  = (instr[14:12] == SIN_F3)   ? op_aux :
                                (instr[14:12] == ATAN2_F3) ? ctrl_alu_sum[31:0] : op_acc[31:0];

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
      .state(state),
      .instr(instr),
      .rs1_dat(rs1_dat),
      .rs2_dat(rs2_dat),
      .pc(pc),
      .mem_dat_in(sram_q_word),
      .op_acc(op_acc),
      .op_aux(op_aux),
      .op_z(op_z),
      .iter_cnt(iter_cnt),
      .sub_step(sub_step),
      .cordic_d(cordic_d),
      .cordic_load_x(cordic_load_x),
      .cordic_load_y(cordic_load_y),
      .cordic_fpu_wait(cordic_fpu_wait),
      .reg_we(ctrl_reg_we),
      .mem_we(ctrl_mem_we),
      .mem_re(ctrl_mem_re),
      .halt(ctrl_halt),
      .mem_addr(ctrl_mem_addr),
      .reg_dat(ctrl_reg_dat),
      .next_pc(ctrl_next_pc),
      .is_multi(ctrl_is_multi),
      .is_mul(ctrl_is_mul),
      .is_fpu_multi(ctrl_is_fpu_multi),
      .cordic_d_now(ctrl_cordic_d_now),
      .alu_sum_out(ctrl_alu_sum),
      .alu_cout_out(ctrl_alu_cout),
      .imm_i_out(ctrl_imm_i),
      .fp_a_ge_b(ctrl_fp_a_ge_b),
      .fp_exp_diff(ctrl_fp_exp_diff),
      .f2i_fast_a(ctrl_f2i_fast_a),
      .f2i_fast_b(ctrl_f2i_fast_b),
      .f2i_fast_a_val(ctrl_f2i_fast_a_val),
      .f2i_fast_b_val(ctrl_f2i_fast_b_val)
    );

`ifdef SYNTH
    reg [7:0] sram_b0_mem [0:15];
    reg [7:0] sram_b1_mem [0:15];
    reg [7:0] sram_b2_mem [0:15];
    reg [7:0] sram_b3_mem [0:15];
    reg [7:0] sram_q0_r, sram_q1_r, sram_q2_r, sram_q3_r;

    always @(posedge clk) begin
        if (!sram_cen[0]) begin
            if (!sram_gwen[0])
                sram_b0_mem[sram_addr[3:0]] <= sram_d0;
            else
                sram_q0_r <= sram_b0_mem[sram_addr[3:0]];
        end
        if (!sram_cen[1]) begin
            if (!sram_gwen[1])
                sram_b1_mem[sram_addr[3:0]] <= sram_d1;
            else
                sram_q1_r <= sram_b1_mem[sram_addr[3:0]];
        end
        if (!sram_cen[2]) begin
            if (!sram_gwen[2])
                sram_b2_mem[sram_addr[3:0]] <= sram_d2;
            else
                sram_q2_r <= sram_b2_mem[sram_addr[3:0]];
        end
        if (!sram_cen[3]) begin
            if (!sram_gwen[3])
                sram_b3_mem[sram_addr[3:0]] <= sram_d3;
            else
                sram_q3_r <= sram_b3_mem[sram_addr[3:0]];
        end
    end

    assign sram_q0 = sram_q0_r;
    assign sram_q1 = sram_q1_r;
    assign sram_q2 = sram_q2_r;
    assign sram_q3 = sram_q3_r;
`else
    gf180mcu_ocd_ip_sram__sram256x8m8wm1 sram_b0 (
      .CLK(clk),
      .CEN(sram_cen[0]),
      .GWEN(sram_gwen[0]),
      .WEN(8'h00),
      .A(sram_addr),
      .D(sram_d0),
      .Q(sram_q0)
    );

    gf180mcu_ocd_ip_sram__sram256x8m8wm1 sram_b1 (
      .CLK(clk),
      .CEN(sram_cen[1]),
      .GWEN(sram_gwen[1]),
      .WEN(8'h00),
      .A(sram_addr),
      .D(sram_d1),
      .Q(sram_q1)
    );

    gf180mcu_ocd_ip_sram__sram256x8m8wm1 sram_b2 (
      .CLK(clk),
      .CEN(sram_cen[2]),
      .GWEN(sram_gwen[2]),
      .WEN(8'h00),
      .A(sram_addr),
      .D(sram_d2),
      .Q(sram_q2)
    );

    gf180mcu_ocd_ip_sram__sram256x8m8wm1 sram_b3 (
      .CLK(clk),
      .CEN(sram_cen[3]),
      .GWEN(sram_gwen[3]),
      .WEN(8'h00),
      .A(sram_addr),
      .D(sram_d3),
      .Q(sram_q3)
    );
`endif

    // RAM Write/Reader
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

    // Register Banks
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (i0 = 1; i0 < 8; i0 = i0 + 1)
                regs_b0[i0] <= 32'h0;
        end else if (wb_commit && wb_bank_we[0] && (wb_rd != 3'd0)) begin
            regs_b0[wb_rd] <= wb_reg_dat;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (i1 = 0; i1 < 8; i1 = i1 + 1)
                regs_b1[i1] <= 32'h0;
        end else if (wb_commit && wb_bank_we[1]) begin
            regs_b1[wb_rd] <= wb_reg_dat;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (i2 = 0; i2 < 8; i2 = i2 + 1)
                regs_b2[i2] <= 32'h0;
        end else if (wb_commit && wb_bank_we[2]) begin
            regs_b2[wb_rd] <= wb_reg_dat;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (i3 = 0; i3 < 8; i3 = i3 + 1)
                regs_b3[i3] <= 32'h0;
        end else if (wb_commit && wb_bank_we[3]) begin
            regs_b3[wb_rd] <= wb_reg_dat;
        end
    end

    // Controller Block
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state           <= FETCH;
            pc              <= 32'h0;
            instr           <= 32'h0;
            rs1_dat         <= 32'h0;
            rs2_dat         <= 32'h0;
            op_acc          <= 33'h0;
            op_aux          <= 32'h0;
            op_z            <= 32'h0;
            iter_cnt        <= 5'd0;
            sub_step        <= 3'd0;
            cordic_d        <= 1'b0;
            cordic_load_x   <= 1'b0;
            cordic_load_y   <= 1'b0;
            cordic_fpu_wait <= 1'b0;
            wb_bank_we      <= 4'h0;
            wb_rd           <= 3'd0;
            wb_mem_re       <= 1'b0;
            wb_mem_we       <= 4'h0;
            wb_mem_addr     <= {(ADDRw - 2){1'b0}};
            wb_reg_dat      <= 32'h0;
        end else if (!execute_mode) begin
            state           <= FETCH;
            pc              <= 32'h0;
            cordic_load_x   <= 1'b0;
            cordic_load_y   <= 1'b0;
            cordic_fpu_wait <= 1'b0;
            wb_bank_we      <= 4'h0;
            wb_mem_re       <= 1'b0;
            wb_mem_we       <= 4'h0;
        end else if (!spi_mem_we) begin
            case (state)
                FETCH: begin
                    state <= DECODE;
                end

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
                    end else if (ctrl_is_multi) begin
                        pc              <= ctrl_next_pc;
                        wb_bank_we      <= (instr[11:7] != 5'd0) ? (4'b0001 << instr[11:10]) : 4'h0;
                        wb_rd           <= instr[9:7];
                        wb_mem_re       <= 1'b0;
                        wb_mem_we       <= 4'h0;
                        wb_mem_addr     <= {(ADDRw - 2){1'b0}};
                        iter_cnt        <= 5'd0;
                        sub_step        <= 3'd0;
                        cordic_d        <= 1'b0;
                        cordic_load_x   <= 1'b0;
                        cordic_load_y   <= 1'b0;
                        cordic_fpu_wait <= 1'b0;

                        if (ctrl_is_mul) begin
                            op_acc <= 33'h0;
                            op_aux <= (instr[6:0] == CUSTOM0_OP) ? ctrl_imm_i : rs2_dat;
                        end else if (ctrl_is_fpu_multi) begin
                            case (instr[31:25])
                                FADD_F7, FSUB_F7: begin
                                    op_acc   <= ctrl_fp_a_ge_b ? {2'b01, rs2_dat[22:0], 8'h0} : {2'b01, rs1_dat[22:0], 8'h0};
                                    op_aux   <= ctrl_fp_a_ge_b ? {9'b01, rs1_dat[22:0]} : {9'b01, rs2_dat[22:0]};
                                    op_z     <= {20'h0, (rs1_dat[31] ^ (rs2_dat[31] ^ (instr[31:25] == FSUB_F7))),
                                                 (ctrl_fp_a_ge_b ? rs1_dat[31] : (rs2_dat[31] ^ (instr[31:25] == FSUB_F7))),
                                                 (ctrl_fp_a_ge_b ? {2'b00, rs1_dat[30:23]} : {2'b00, rs2_dat[30:23]})};
                                    iter_cnt <= (ctrl_fp_exp_diff >= 8'd27) ? 5'd27 : ctrl_fp_exp_diff[4:0];
                                    sub_step <= 3'd1;
                                end
                                FMUL_F7: begin
                                    op_acc   <= {10'b01, rs2_dat[22:0]};
                                    op_aux   <= 32'h0;
                                    op_z     <= {21'h0, (rs1_dat[31] ^ rs2_dat[31]),
                                                 ($signed({2'b00, rs1_dat[30:23]}) + $signed({2'b00, rs2_dat[30:23]}) - 10'sd127)};
                                    sub_step <= 3'd2;
                                end
                                FDIV_F7: begin
                                    op_acc   <= 33'h0;
                                    op_aux   <= {9'b01, rs1_dat[22:0]};
                                    op_z     <= {21'h0, (rs1_dat[31] ^ rs2_dat[31]),
                                                 ($signed({2'b00, rs1_dat[30:23]}) - $signed({2'b00, rs2_dat[30:23]}) + 10'sd127)};
                                    sub_step <= 3'd3;
                                end
                                FCVT_WS_F7: begin
                                    op_acc   <= {10'h0, 1'b1, rs1_dat[22:0]};
                                    op_z     <= {21'h0, (!instr[20] & rs1_dat[31]), ($signed({2'b00, rs1_dat[30:23]}) - 10'sd150)};
                                    sub_step <= 3'd4;
                                end
                                default: begin
                                    op_acc   <= {1'b0, rs1_dat};
                                    op_z     <= {21'h0, (!instr[20] & rs1_dat[31]), 10'sd158};
                                    sub_step <= (!instr[20] & rs1_dat[31]) ? 3'd5 : 3'd6;
                                end
                            endcase
                        end else begin
                            if (instr[14:12] == COS_F3 || instr[14:12] == SIN_F3) begin
                                if (ctrl_f2i_fast_a) begin
                                    op_acc <= 33'h0000_9B75;
                                    op_aux <= 32'h0;
                                    op_z   <= ctrl_f2i_fast_a_val;
                                end else begin
                                    op_acc        <= {10'h0, 1'b1, rs1_dat[22:0]};
                                    op_z          <= {21'h0, rs1_dat[31], ($signed({2'b00, rs1_dat[30:23]}) - 10'sd134)};
                                    cordic_load_x <= 1'b1;
                                    sub_step      <= 3'd4;
                                end
                            end else begin
                                if (ctrl_f2i_fast_a) begin
                                    if (ctrl_f2i_fast_b) begin
                                        op_acc <= {1'b0, ctrl_f2i_fast_a_val};
                                        op_aux <= ctrl_f2i_fast_b_val;
                                        op_z   <= 32'h0;
                                    end else begin
                                        op_aux        <= ctrl_f2i_fast_a_val;
                                        op_acc        <= {10'h0, 1'b1, rs2_dat[22:0]};
                                        op_z          <= {21'h0, rs2_dat[31], ($signed({2'b00, rs2_dat[30:23]}) - 10'sd134)};
                                        cordic_load_y <= 1'b1;
                                        sub_step      <= 3'd4;
                                    end
                                end else begin
                                    op_acc        <= {10'h0, 1'b1, rs1_dat[22:0]};
                                    op_z          <= {21'h0, rs1_dat[31], ($signed({2'b00, rs1_dat[30:23]}) - 10'sd134)};
                                    cordic_load_x <= 1'b1;
                                    sub_step      <= 3'd4;
                                end
                            end
                        end

                        state <= MULTI_EXEC;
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

                MULTI_EXEC: begin
                    if (ctrl_is_fpu_multi || cordic_load_x || cordic_load_y || cordic_fpu_wait) begin
                        case (sub_step)
                            3'd1: begin
                                if (iter_cnt == 5'd27 || iter_cnt == 5'd0) begin
                                    op_acc   <= ctrl_alu_sum;
                                    sub_step <= 3'd6;
                                end else begin
                                    op_acc   <= {1'b0, op_acc[32:7], op_acc[6] | op_acc[5], 5'b0};
                                    iter_cnt <= iter_cnt - 5'd1;
                                end
                            end

                            3'd2: begin
                                if (iter_cnt == 5'd23) begin
                                    if (mul_prod48[47]) begin
                                        op_z[9:0] <= op_z[9:0] + 10'd1;
                                        op_acc    <= {1'b0, mul_prod48[47:17], |mul_prod48[16:0]};
                                    end else begin
                                        op_acc    <= {1'b0, mul_prod48[46:16], |mul_prod48[15:0]};
                                    end
                                    sub_step <= 3'd7;
                                end else begin
                                    op_aux   <= {7'h0, 1'b0, ctrl_alu_sum[24:1]};
                                    op_acc   <= {9'h0, ctrl_alu_sum[0], op_acc[23:1]};
                                    iter_cnt <= iter_cnt + 5'd1;
                                end
                            end

                            3'd3: begin
                                if (iter_cnt == 5'd26) begin
                                    op_acc   <= {1'b0, div_q_next, 4'b0, (div_sub != 25'h0)};
                                    sub_step <= 3'd6;
                                end else begin
                                    op_aux   <= {7'h0, div_sub[23:0], 1'b0};
                                    op_acc   <= {6'h0, div_q_next};
                                    iter_cnt <= iter_cnt + 5'd1;
                                end
                            end

                            3'd4: begin
                                if ($signed(op_z[9:0]) > 10'sd0) begin
                                    op_acc    <= {op_acc[31:0], 1'b0};
                                    op_z[9:0] <= op_z[9:0] - 10'd1;
                                end else if ($signed(op_z[9:0]) < 10'sd0) begin
                                    op_acc    <= {1'b0, op_acc[32:1]};
                                    op_z[9:0] <= op_z[9:0] + 10'd1;
                                end else if (cordic_load_x) begin
                                    cordic_load_x <= 1'b0;
                                    if (instr[14:12] == COS_F3 || instr[14:12] == SIN_F3) begin
                                        op_acc   <= 33'h0000_9B75;
                                        op_aux   <= 32'h0;
                                        op_z     <= ctrl_reg_dat;
                                        sub_step <= 3'd0;
                                    end else if (ctrl_f2i_fast_b) begin
                                        op_acc   <= {1'b0, ctrl_reg_dat};
                                        op_aux   <= ctrl_f2i_fast_b_val;
                                        op_z     <= 32'h0;
                                        sub_step <= 3'd0;
                                    end else begin
                                        op_aux        <= ctrl_reg_dat;
                                        op_acc        <= {10'h0, 1'b1, rs2_dat[22:0]};
                                        op_z          <= {21'h0, rs2_dat[31], ($signed({2'b00, rs2_dat[30:23]}) - 10'sd134)};
                                        cordic_load_y <= 1'b1;
                                        sub_step      <= 3'd4;
                                    end
                                end else if (cordic_load_y) begin
                                    cordic_load_y <= 1'b0;
                                    op_acc        <= {1'b0, op_aux};
                                    op_aux        <= ctrl_reg_dat;
                                    op_z          <= 32'h0;
                                    sub_step      <= 3'd0;
                                end else begin
                                    wb_reg_dat <= ctrl_reg_dat;
                                    state      <= WRITEBACK;
                                end
                            end

                            3'd5: begin
                                op_acc   <= {1'b0, ctrl_alu_sum[31:0]};
                                sub_step <= 3'd6;
                            end

                            3'd6: begin
                                if (op_acc == 33'h0) begin
                                    wb_reg_dat      <= 32'h0;
                                    cordic_fpu_wait <= 1'b0;
                                    state           <= WRITEBACK;
                                end else if (op_acc[32]) begin
                                    op_acc    <= {1'b0, op_acc[32:2], op_acc[1] | op_acc[0]};
                                    op_z[9:0] <= op_z[9:0] + 10'd1;
                                    sub_step  <= 3'd7;
                                end else if ($signed(op_z[9:0]) <= 10'sd0) begin
                                    wb_reg_dat      <= {op_z[10], 31'h0};
                                    cordic_fpu_wait <= 1'b0;
                                    state           <= WRITEBACK;
                                end else if (!op_acc[31]) begin
                                    op_acc    <= {op_acc[31:0], 1'b0};
                                    op_z[9:0] <= op_z[9:0] - 10'd1;
                                end else begin
                                    sub_step <= 3'd7;
                                end
                            end

                            3'd7: begin
                                wb_reg_dat      <= ctrl_reg_dat;
                                cordic_fpu_wait <= 1'b0;
                                state           <= WRITEBACK;
                            end

                            default: begin
                                state <= HALT;
                            end
                        endcase
                    end else if (ctrl_is_mul) begin
                        if (op_aux[0])
                            op_acc <= {1'b0, ctrl_alu_sum[31:0]};

                        if (op_aux[31:1] == 31'h0 || iter_cnt == 5'd31) begin
                            wb_reg_dat <= op_aux[0] ? ctrl_alu_sum[31:0] : op_acc[31:0];
                            state      <= WRITEBACK;
                        end else begin
                            op_aux   <= {1'b0, op_aux[31:1]};
                            iter_cnt <= iter_cnt + 5'd1;
                        end
                    end else begin
                        case (sub_step)
                            3'd0: begin
                                cordic_d   <= ctrl_cordic_d_now;
                                wb_reg_dat <= ctrl_alu_sum[31:0];
                                sub_step   <= 3'd1;
                            end

                            3'd1: begin
                                op_aux   <= ctrl_alu_sum[31:0];
                                op_acc   <= {1'b0, wb_reg_dat};
                                sub_step <= 3'd2;
                            end

                            3'd2: begin
                                op_z     <= ctrl_alu_sum[31:0];
                                sub_step <= 3'd0;

                                if (iter_cnt == 5'd15) begin
                                    iter_cnt <= 5'd0;
                                    if (cordic_res_q == 32'h0) begin
                                        wb_reg_dat <= 32'h0;
                                        state      <= WRITEBACK;
                                    end else begin
                                        op_acc          <= {1'b0, cordic_res_q};
                                        op_z            <= {21'h0, cordic_res_q[31], 10'sd142};
                                        cordic_fpu_wait <= 1'b1;
                                        sub_step        <= cordic_res_q[31] ? 3'd5 : 3'd6;
                                    end
                                end else begin
                                    iter_cnt <= iter_cnt + 5'd1;
                                end
                            end

                            default: begin
                                state <= HALT;
                            end
                        endcase
                    end
                end

                MEM_ACCESS: begin
                    state <= WRITEBACK;
                end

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