`default_nettype none
`include "defines.vh"

module Controller (
    input wire [2:0] state,

    input wire [31:0] instr,
    input wire [31:0] rs1_dat,
    input wire [31:0] rs2_dat,
    input wire [31:0] pc,
    input wire [31:0] mem_dat_in,
    input wire [32:0] op_acc,
    input wire [31:0] op_aux,
    input wire [31:0] op_z,
    input wire [4:0]  iter_cnt,
    input wire [2:0]  sub_step,
    input wire        cordic_d,
    input wire        cordic_load_x,
    input wire        cordic_load_y,
    input wire        cordic_fpu_wait,

    output reg                  reg_we,
    output reg  [3:0]           mem_we,
    output reg                  mem_re,
    output reg                  halt,
    output reg  [(ADDRw - 3):0] mem_addr,
    output reg  [31:0]          reg_dat,
    output reg  [31:0]          next_pc,
    output wire                 is_multi,
    output wire                 is_mul,
    output wire                 is_fpu_multi,
    output wire                 cordic_d_now,
    output wire [32:0]          alu_sum_out,
    output wire                 alu_cout_out,
    output wire [31:0]          imm_i_out,
    output wire                 fp_a_ge_b,
    output wire [7:0]           fp_exp_diff,
    output wire                 f2i_fast_a,
    output wire                 f2i_fast_b,
    output wire [31:0]          f2i_fast_a_val,
    output wire [31:0]          f2i_fast_b_val
);

    localparam [31:0] QNAN = 32'h7FC0_0000;

    function [31:0] bitrev32;
        input [31:0] v;
        integer k;
        begin
            for (k = 0; k < 32; k = k + 1)
                bitrev32[k] = v[31 - k];
        end
    endfunction

    wire [6:0] opcode = instr[6:0];
    wire [2:0] funct3 = instr[14:12];
    wire [6:0] funct7 = instr[31:25];

    wire [31:0] imm_i = {{20{instr[31]}}, instr[31:20]};
    wire [31:0] imm_s = {{20{instr[31]}}, instr[31:25], instr[11:7]};
    wire [31:0] imm_b = {{20{instr[31]}}, instr[7], instr[30:25], instr[11:8], 1'b0};
    wire [31:0] imm_u = {instr[31:12], 12'h0};
    wire [31:0] imm_j = {{12{instr[31]}}, instr[19:12], instr[20], instr[30:21], 1'b0};

    wire        sa     = rs1_dat[31];
    wire [7:0]  ea     = rs1_dat[30:23];
    wire [22:0] fa     = rs1_dat[22:0];
    wire        sb_raw = rs2_dat[31];
    wire [7:0]  eb     = rs2_dat[30:23];
    wire [22:0] fb     = rs2_dat[22:0];

    wire is_fsub = (funct7 == FSUB_F7);
    wire sb      = is_fsub ? ~sb_raw : sb_raw;

    wire a_zero = (ea == 8'h00);
    wire b_zero = (eb == 8'h00);
    wire a_inf  = (ea == 8'hFF) && (fa == 23'h0);
    wire b_inf  = (eb == 8'hFF) && (fb == 23'h0);
    wire a_nan  = (ea == 8'hFF) && (fa != 23'h0);
    wire b_nan  = (eb == 8'hFF) && (fb != 23'h0);

    wire is_mul_op   = ((opcode == OP_REG_OP) && (funct3 == ADD_F3) && (funct7 == MUL_F7)) ||
                       ((opcode == CUSTOM0_OP) && (funct3 == MULI_F3));
    wire is_cordic   = (opcode == CUSTOM0_OP) &&
                       (funct3 == COS_F3 || funct3 == SIN_F3 || funct3 == ATAN2_F3 || funct3 == HYPOT_F3);
    wire is_vec_mode = (opcode == CUSTOM0_OP) && (funct3 == ATAN2_F3 || funct3 == HYPOT_F3);

    wire is_fp_multi_dec = (opcode == OP_FP_OP) &&
                           (funct7 == FADD_F7 || funct7 == FSUB_F7 || funct7 == FMUL_F7 ||
                            funct7 == FDIV_F7 ||
                            ((funct7 == FCVT_SW_F7 || funct7 == FCVT_WS_F7) && instr[24:21] == 4'h0));
    wire is_fp_comb_dec  = (opcode == OP_FP_OP) &&
                           ((funct7 == FSGNJ_F7 && (funct3 == FSGNJ_F3 || funct3 == FSGNJN_F3 || funct3 == FSGNJX_F3)) ||
                            (funct7 == FMINMAX_F7 && (funct3 == FMIN_F3 || funct3 == FMAX_F3)) ||
                            (funct7 == FCMP_F7 && (funct3 == FLE_F3 || funct3 == FLT_F3 || funct3 == FEQ_F3)) ||
                            (funct7 == FCLASS_F7 && funct3 == FCLASS_F3 && instr[24:20] == 5'h0));

    reg        fp_fast_done;
    reg [31:0] fp_fast_res;

    wire in_multi      = (state == MULTI_EXEC);
    wire fpu_active    = in_multi && (is_fp_multi_dec || cordic_load_x || cordic_load_y || cordic_fpu_wait);
    wire cordic_active = in_multi && is_cordic && !cordic_load_x && !cordic_load_y && !cordic_fpu_wait;
    wire mul_active    = in_multi && is_mul_op;

    assign is_mul       = is_mul_op;
    assign is_fpu_multi = is_fp_multi_dec && !fp_fast_done;
    assign is_multi     = is_mul_op || is_cordic || is_fpu_multi;
    assign imm_i_out    = imm_i;
    assign cordic_d_now = is_vec_mode ? ~op_aux[31] : op_z[31];

    assign f2i_fast_a     = (ea == 8'h00 || ea < 8'd111 || ea >= 8'd142);
    assign f2i_fast_b     = (eb == 8'h00 || eb < 8'd111 || eb >= 8'd142);
    assign f2i_fast_a_val = (ea >= 8'd142) ? ((ea == 8'hFF && fa != 23'h0) ? 32'h7FFF_FFFF : (sa ? 32'h8000_0000 : 32'h7FFF_FFFF)) : 32'h0;
    assign f2i_fast_b_val = (eb >= 8'd142) ? ((eb == 8'hFF && fb != 23'h0) ? 32'h7FFF_FFFF : (sb_raw ? 32'h8000_0000 : 32'h7FFF_FFFF)) : 32'h0;

    reg [15:0] atan_lut;
    always @(*) begin
        case (iter_cnt[3:0])
            4'd0:  atan_lut = 16'hC910;
            4'd1:  atan_lut = 16'h76B2;
            4'd2:  atan_lut = 16'h3EB7;
            4'd3:  atan_lut = 16'h1FD6;
            4'd4:  atan_lut = 16'h0FFB;
            4'd5:  atan_lut = 16'h07FF;
            4'd6:  atan_lut = 16'h0400;
            4'd7:  atan_lut = 16'h0200;
            4'd8:  atan_lut = 16'h0100;
            4'd9:  atan_lut = 16'h0080;
            4'd10: atan_lut = 16'h0040;
            4'd11: atan_lut = 16'h0020;
            4'd12: atan_lut = 16'h0010;
            4'd13: atan_lut = 16'h0008;
            4'd14: atan_lut = 16'h0004;
            4'd15: atan_lut = 16'h0002;
        endcase
    end

    wire is_shift_l = mul_active ||
                      (!in_multi && ((opcode == OP_IMM_OP && funct3 == SLLI_F3) ||
                                     (opcode == OP_REG_OP && funct3 == SLL_F3)));

    wire [4:0]         shamt       = in_multi ? iter_cnt : ((opcode == OP_IMM_OP) ? instr[24:20] : rs2_dat[4:0]);
    wire [31:0]        shift_r_in  = is_shift_l ? bitrev32(rs1_dat) :
                                     (cordic_active ? ((sub_step == 3'd0) ? op_aux : op_acc[31:0]) : rs1_dat);
    wire               shift_arith = is_shift_l ? 1'b0 : (cordic_active ? 1'b1 : funct7[5]);
    /* verilator lint_off UNUSEDSIGNAL */
    wire signed [32:0] shift_r_ext = $signed({shift_arith & shift_r_in[31], shift_r_in}) >>> shamt;
    /* verilator lint_on UNUSEDSIGNAL */
    wire [31:0]        shift_r     = shift_r_ext[31:0];
    wire [31:0]        shift_l     = bitrev32(shift_r);

    wire is_cmp_op = (opcode == BRANCH_OP) ||
                     ((opcode == OP_IMM_OP) && (funct3 == SLTI_F3 || funct3 == SLTIU_F3)) ||
                     ((opcode == OP_REG_OP) && (funct3 == SLT_F3  || funct3 == SLTU_F3));

    wire round_sticky = |op_acc[5:0];
    wire round_up     = op_acc[7] & (op_acc[6] | round_sticky | op_acc[8]);

    reg [32:0] alu_a;
    reg [32:0] alu_b_raw;
    reg        is_sub;
    always @(*) begin
        alu_a     = {1'b0, rs1_dat};
        alu_b_raw = {1'b0, (opcode == STORE_OP) ? imm_s : ((opcode == OP_REG_OP || opcode == BRANCH_OP) ? rs2_dat : imm_i)};
        is_sub    = 1'b0;

        if (!in_multi) begin
            if (opcode == OP_FP_OP) begin
                alu_a     = {2'b00, ea, fa};
                alu_b_raw = {2'b00, eb, fb};
                is_sub    = 1'b1;
            end else begin
                is_sub = ((opcode == OP_REG_OP) && (funct3 == SUB_F3) && (funct7 == SUB_F7)) || is_cmp_op;
            end
        end else if (fpu_active) begin
            case (sub_step)
                3'd1: begin
                    alu_a     = {1'b0, op_aux[23:0], 8'h0};
                    alu_b_raw = (iter_cnt == 5'd27) ? 33'h20 : op_acc;
                    is_sub    = op_z[11];
                end
                3'd2: begin
                    alu_a     = {8'h0, op_aux[24:0]};
                    alu_b_raw = op_acc[0] ? {10'b01, fa} : 33'h0;
                    is_sub    = 1'b0;
                end
                3'd3: begin
                    alu_a     = {8'h0, op_aux[24:0]};
                    alu_b_raw = {10'b01, fb};
                    is_sub    = 1'b1;
                end
                3'd4, 3'd5: begin
                    alu_a     = 33'h0;
                    alu_b_raw = op_acc;
                    is_sub    = 1'b1;
                end
                3'd7: begin
                    alu_a     = {9'h0, op_acc[31:8]};
                    alu_b_raw = {32'h0, round_up};
                    is_sub    = 1'b0;
                end
                default: begin
                    alu_a     = 33'h0;
                    alu_b_raw = 33'h0;
                    is_sub    = 1'b0;
                end
            endcase
        end else if (mul_active) begin
            alu_a     = {1'b0, op_acc[31:0]};
            alu_b_raw = {1'b0, shift_l};
            is_sub    = 1'b0;
        end else begin
            alu_a     = {1'b0, (sub_step == 3'd0) ? op_acc[31:0] : ((sub_step == 3'd1) ? op_aux : op_z)};
            alu_b_raw = {1'b0, (sub_step == 3'd2) ? {16'h0, atan_lut} : shift_r};
            is_sub    = (sub_step == 3'd0) ? ~cordic_d_now : ((sub_step == 3'd1) ? cordic_d : ~cordic_d);
        end
    end

    wire [32:0] alu_b    = is_sub ? ~alu_b_raw : alu_b_raw;
    wire [33:0] alu_ext  = {1'b0, alu_a} + {1'b0, alu_b} + {33'h0, is_sub};
    wire [32:0] alu_sum  = alu_ext[32:0];
    wire        alu_cout = alu_ext[33];

    assign alu_sum_out  = alu_sum;
    assign alu_cout_out = alu_cout;

    wire [31:0] pc_plus_imm = pc + ((opcode == AUIPC) ? imm_u : ((opcode == JAL) ? imm_j : imm_b));
    wire [31:0] pc_plus_4   = pc + 32'd4;

    wire [31:0] cmp_b   = (opcode == OP_IMM_OP) ? imm_i : rs2_dat;
    wire        cmp_eq  = (alu_sum[31:0] == 32'h0);
    wire        cmp_lt  = (rs1_dat[31] != alu_b_raw[31]) ? rs1_dat[31] : alu_sum[31];
    wire        cmp_ltu = ~alu_cout;

    wire mag_lt = ~alu_cout;
    wire mag_eq = (alu_sum[31:0] == 32'h0);
    wire a_ge_b = alu_cout;
    wire mag_gt = alu_cout & ~mag_eq;

    assign fp_a_ge_b   = a_ge_b;
    assign fp_exp_diff = a_ge_b ? (ea - eb) : (eb - ea);

    wire f_eq = !(a_nan || b_nan) && ((sa == sb_raw && mag_eq) || (a_zero && b_zero));
    wire f_lt = !(a_nan || b_nan) && !(a_zero && b_zero) &&
                ((sa != sb_raw) ? sa : (!sa ? mag_lt : mag_gt));
    wire f_le = f_lt || f_eq;

    wire [9:0] fclass_mask = {
        a_nan && rs1_dat[22],
        a_nan && !rs1_dat[22],
        a_inf && !sa,
        !a_zero && !a_inf && !a_nan && !sa,
        1'b0,
        a_zero && !sa,
        a_zero && sa,
        1'b0,
        !a_zero && !a_inf && !a_nan && sa,
        a_inf && sa
    };

    wire signed [9:0] fp_exp_r      = op_z[9:0];
    wire              fp_res_sign   = op_z[10];
    wire signed [9:0] fp_exp_final  = alu_sum[24] ? (fp_exp_r + 10'sd1) : fp_exp_r;
    wire [22:0]       fp_frac_final = alu_sum[24] ? alu_sum[23:1] : alu_sum[22:0];
    wire [31:0]       fp_round_res  = (fp_exp_final >= 10'sd255) ? {fp_res_sign, 8'hFF, 23'h0} :
                                      (fp_exp_final <= 10'sd0)   ? {fp_res_sign, 31'h0} :
                                                                   {fp_res_sign, fp_exp_final[7:0], fp_frac_final};

    always @(*) begin
        fp_fast_done = 1'b0;
        fp_fast_res  = 32'h0;

        if (funct7 == FADD_F7 || funct7 == FSUB_F7) begin
            if (a_nan || b_nan) begin
                fp_fast_done = 1'b1;
                fp_fast_res  = QNAN;
            end else if (a_inf && b_inf) begin
                fp_fast_done = 1'b1;
                fp_fast_res  = (sa != sb) ? QNAN : {sa, 8'hFF, 23'h0};
            end else if (a_inf) begin
                fp_fast_done = 1'b1;
                fp_fast_res  = {sa, 8'hFF, 23'h0};
            end else if (b_inf) begin
                fp_fast_done = 1'b1;
                fp_fast_res  = {sb, 8'hFF, 23'h0};
            end else if (a_zero && b_zero) begin
                fp_fast_done = 1'b1;
                fp_fast_res  = {sa & sb, 31'h0};
            end else if (a_zero) begin
                fp_fast_done = 1'b1;
                fp_fast_res  = {sb, eb, fb};
            end else if (b_zero) begin
                fp_fast_done = 1'b1;
                fp_fast_res  = {sa, ea, fa};
            end
        end else if (funct7 == FMUL_F7) begin
            if (a_nan || b_nan || (a_inf && b_zero) || (b_inf && a_zero)) begin
                fp_fast_done = 1'b1;
                fp_fast_res  = QNAN;
            end else if (a_inf || b_inf) begin
                fp_fast_done = 1'b1;
                fp_fast_res  = {sa ^ sb_raw, 8'hFF, 23'h0};
            end else if (a_zero || b_zero) begin
                fp_fast_done = 1'b1;
                fp_fast_res  = {sa ^ sb_raw, 31'h0};
            end
        end else if (funct7 == FDIV_F7) begin
            if (a_nan || b_nan || (a_inf && b_inf) || (a_zero && b_zero)) begin
                fp_fast_done = 1'b1;
                fp_fast_res  = QNAN;
            end else if (a_inf || b_zero) begin
                fp_fast_done = 1'b1;
                fp_fast_res  = {sa ^ sb_raw, 8'hFF, 23'h0};
            end else if (a_zero || b_inf) begin
                fp_fast_done = 1'b1;
                fp_fast_res  = {sa ^ sb_raw, 31'h0};
            end
        end else if (funct7 == FCVT_WS_F7 && instr[24:21] == 4'h0) begin
            if (a_nan) begin
                fp_fast_done = 1'b1;
                fp_fast_res  = instr[20] ? 32'hFFFF_FFFF : 32'h7FFF_FFFF;
            end else if (a_zero || ea < 8'd127) begin
                fp_fast_done = 1'b1;
                fp_fast_res  = 32'h0;
            end else if (instr[20] && sa) begin
                fp_fast_done = 1'b1;
                fp_fast_res  = 32'h0;
            end else if (a_inf || ea >= (instr[20] ? 8'd159 : 8'd158)) begin
                fp_fast_done = 1'b1;
                if (!instr[20] && sa && ea == 8'd158 && fa == 23'h0)
                    fp_fast_res = 32'h8000_0000;
                else if (instr[20])
                    fp_fast_res = 32'hFFFF_FFFF;
                else
                    fp_fast_res = sa ? 32'h8000_0000 : 32'h7FFF_FFFF;
            end
        end else if (funct7 == FCVT_SW_F7 && instr[24:21] == 4'h0) begin
            if (rs1_dat == 32'h0) begin
                fp_fast_done = 1'b1;
                fp_fast_res  = 32'h0;
            end
        end
    end

    reg [7:0]  load_byte;
    reg [15:0] load_half;

    always @(*) begin
        reg_we   = 1'b0;
        mem_we   = 4'h0;
        mem_re   = 1'b0;
        halt     = 1'b0;
        mem_addr = {(ADDRw - 2){1'b0}};
        reg_dat  = 32'h0;
        next_pc  = pc_plus_4;

        load_byte = 8'h0;
        load_half = 16'h0;

        if (fpu_active) begin
            reg_we = 1'b1;
            if (sub_step == 3'd4)
                reg_dat = fp_res_sign ? alu_sum[31:0] : op_acc[31:0];
            else
                reg_dat = fp_round_res;
        end else begin
            case (opcode)
                LUI: begin
                    reg_we  = 1'b1;
                    reg_dat = imm_u;
                end

                AUIPC: begin
                    reg_we  = 1'b1;
                    reg_dat = pc_plus_imm;
                end

                JAL: begin
                    reg_we  = 1'b1;
                    reg_dat = pc_plus_4;
                    next_pc = pc_plus_imm;
                end

                JALR_OP: begin
                    if (funct3 == JALR_F3) begin
                        reg_we  = 1'b1;
                        reg_dat = pc_plus_4;
                        next_pc = alu_sum[31:0] & ~32'd1;
                    end else begin
                        halt = 1'b1;
                    end
                end

                BRANCH_OP: begin
                    case (funct3)
                        BEQ_F3:  if (cmp_eq)   next_pc = pc_plus_imm;
                        BNE_F3:  if (!cmp_eq)  next_pc = pc_plus_imm;
                        BLT_F3:  if (cmp_lt)   next_pc = pc_plus_imm;
                        BGE_F3:  if (!cmp_lt)  next_pc = pc_plus_imm;
                        BLTU_F3: if (cmp_ltu)  next_pc = pc_plus_imm;
                        BGEU_F3: if (!cmp_ltu) next_pc = pc_plus_imm;
                        default: halt = 1'b1;
                    endcase
                end

                LOAD_OP: begin
                    mem_re   = (state == EXECUTE);
                    mem_addr = alu_sum[(ADDRw - 1):2];
                    reg_we   = (state == WRITEBACK);

                    case (alu_sum[1:0])
                        2'b00: load_byte = mem_dat_in[7:0];
                        2'b01: load_byte = mem_dat_in[15:8];
                        2'b10: load_byte = mem_dat_in[23:16];
                        2'b11: load_byte = mem_dat_in[31:24];
                    endcase

                    load_half = alu_sum[1] ? mem_dat_in[31:16] : mem_dat_in[15:0];

                    case (funct3)
                        LB_F3:  reg_dat = {{24{load_byte[7]}}, load_byte};
                        LH_F3:  reg_dat = {{16{load_half[15]}}, load_half};
                        LW_F3:  reg_dat = mem_dat_in;
                        LBU_F3: reg_dat = {24'h0, load_byte};
                        LHU_F3: reg_dat = {16'h0, load_half};
                        default: begin
                            mem_re = 1'b0;
                            reg_we = 1'b0;
                            halt   = 1'b1;
                        end
                    endcase
                end

                STORE_OP: begin
                    mem_addr = alu_sum[(ADDRw - 1):2];

                    case (funct3)
                        SB_F3:   mem_we = 4'b0001 << alu_sum[1:0];
                        SH_F3:   mem_we = alu_sum[1] ? 4'b1100 : 4'b0011;
                        SW_F3:   mem_we = 4'b1111;
                        default: halt   = 1'b1;
                    endcase
                end

                OP_IMM_OP: begin
                    reg_we = 1'b1;

                    case (funct3)
                        ADDI_F3:  reg_dat = alu_sum[31:0];
                        SLTI_F3:  reg_dat = {31'h0, cmp_lt};
                        SLTIU_F3: reg_dat = {31'h0, cmp_ltu};
                        XORI_F3:  reg_dat = rs1_dat ^ cmp_b;
                        ORI_F3:   reg_dat = rs1_dat | cmp_b;
                        ANDI_F3:  reg_dat = rs1_dat & cmp_b;
                        SLLI_F3: begin
                            if (funct7 == SLLI_F7) begin
                                reg_dat = shift_l;
                            end else begin
                                reg_we = 1'b0;
                                halt   = 1'b1;
                            end
                        end
                        SRLI_F3: begin
                            if (funct7 == SRLI_F7 || funct7 == SRAI_F7) begin
                                reg_dat = shift_r;
                            end else begin
                                reg_we = 1'b0;
                                halt   = 1'b1;
                            end
                        end
                        default: begin
                            reg_we = 1'b0;
                            halt   = 1'b1;
                        end
                    endcase
                end

                OP_REG_OP: begin
                    reg_we = 1'b1;

                    case (funct3)
                        ADD_F3: begin
                            if (funct7 == ADD_F7 || funct7 == SUB_F7 || funct7 == MUL_F7) begin
                                reg_dat = alu_sum[31:0];
                            end else begin
                                reg_we = 1'b0;
                                halt   = 1'b1;
                            end
                        end
                        SLL_F3: begin
                            if (funct7 == SLL_F7) begin
                                reg_dat = shift_l;
                            end else begin
                                reg_we = 1'b0;
                                halt   = 1'b1;
                            end
                        end
                        SLT_F3: begin
                            if (funct7 == SLT_F7) begin
                                reg_dat = {31'h0, cmp_lt};
                            end else begin
                                reg_we = 1'b0;
                                halt   = 1'b1;
                            end
                        end
                        SLTU_F3: begin
                            if (funct7 == SLTU_F7) begin
                                reg_dat = {31'h0, cmp_ltu};
                            end else begin
                                reg_we = 1'b0;
                                halt   = 1'b1;
                            end
                        end
                        XOR_F3: begin
                            if (funct7 == XOR_F7) begin
                                reg_dat = rs1_dat ^ cmp_b;
                            end else begin
                                reg_we = 1'b0;
                                halt   = 1'b1;
                            end
                        end
                        SRL_F3: begin
                            if (funct7 == SRL_F7 || funct7 == SRA_F7) begin
                                reg_dat = shift_r;
                            end else begin
                                reg_we = 1'b0;
                                halt   = 1'b1;
                            end
                        end
                        OR_F3: begin
                            if (funct7 == OR_F7) begin
                                reg_dat = rs1_dat | cmp_b;
                            end else begin
                                reg_we = 1'b0;
                                halt   = 1'b1;
                            end
                        end
                        AND_F3: begin
                            if (funct7 == AND_F7) begin
                                reg_dat = rs1_dat & cmp_b;
                            end else begin
                                reg_we = 1'b0;
                                halt   = 1'b1;
                            end
                        end
                        default: begin
                            reg_we = 1'b0;
                            halt   = 1'b1;
                        end
                    endcase
                end

                CUSTOM0_OP: begin
                    case (funct3)
                        MULI_F3,
                        COS_F3,
                        SIN_F3,
                        ATAN2_F3,
                        HYPOT_F3: reg_we = 1'b1;
                        default:  halt   = 1'b1;
                    endcase
                end

                OP_FP_OP: begin
                    if (is_fp_multi_dec) begin
                        reg_we  = 1'b1;
                        reg_dat = fp_fast_res;
                    end else if (is_fp_comb_dec) begin
                        reg_we = 1'b1;
                        case (funct7)
                            FSGNJ_F7: begin
                                case (funct3)
                                    FSGNJ_F3:  reg_dat = {sb_raw, rs1_dat[30:0]};
                                    FSGNJN_F3: reg_dat = {~sb_raw, rs1_dat[30:0]};
                                    default:   reg_dat = {sa ^ sb_raw, rs1_dat[30:0]};
                                endcase
                            end
                            FMINMAX_F7: begin
                                if (a_nan && b_nan)
                                    reg_dat = QNAN;
                                else if (a_nan)
                                    reg_dat = rs2_dat;
                                else if (b_nan)
                                    reg_dat = rs1_dat;
                                else if (a_zero && b_zero)
                                    reg_dat = (funct3 == FMAX_F3) ? ((!sa) ? rs1_dat : rs2_dat) : (sa ? rs1_dat : rs2_dat);
                                else
                                    reg_dat = (funct3 == FMAX_F3) ? (f_lt ? rs2_dat : rs1_dat) : (f_lt ? rs1_dat : rs2_dat);
                            end
                            FCMP_F7: begin
                                case (funct3)
                                    FLE_F3:  reg_dat = {31'h0, f_le};
                                    FLT_F3:  reg_dat = {31'h0, f_lt};
                                    default: reg_dat = {31'h0, f_eq};
                                endcase
                            end
                            default: reg_dat = {22'h0, fclass_mask};
                        endcase
                    end else begin
                        halt = 1'b1;
                    end
                end

                FENCE_OP: begin
                    if (funct3 != FENCE_F3)
                        halt = 1'b1;
                end

                SYSTEM_OP: begin
                    halt = 1'b1;
                end

                default: begin
                    halt = 1'b1;
                end
            endcase
        end
    end

endmodule