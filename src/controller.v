`default_nettype none
`include "defines.vh"

module Controller (
    input wire [2:0] state,

    input wire [31:0] instr,
    input wire [31:0] rs1_dat,
    input wire [31:0] rs2_dat,
    input wire [31:0] pc,
    input wire [31:0] mem_dat_in,
    input wire [31:0] op_acc,
    input wire [31:0] op_aux,
    input wire [31:0] op_z,
    input wire [4:0]  iter_cnt,
    input wire [1:0]  sub_step,
    input wire        cordic_d,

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
    output wire                 is_fpu_comb,
    output wire                 cordic_d_now,
    output wire [31:0]          alu_sum_out,
    output wire [31:0]          imm_i_out
);

    wire [6:0] opcode = instr[6:0];
    wire [2:0] funct3 = instr[14:12];
    wire [6:0] funct7 = instr[31:25];

    wire [31:0] imm_i = {{20{instr[31]}}, instr[31:20]};
    wire [31:0] imm_s = {{20{instr[31]}}, instr[31:25], instr[11:7]};
    wire [31:0] imm_b = {{20{instr[31]}}, instr[7], instr[30:25], instr[11:8], 1'b0};
    wire [31:0] imm_u = {instr[31:12], 12'h0};
    wire [31:0] imm_j = {{12{instr[31]}}, instr[19:12], instr[20], instr[30:21], 1'b0};

    wire is_mul_op   = ((opcode == OP_REG_OP) && (funct3 == ADD_F3) && (funct7 == MUL_F7)) ||
                       ((opcode == CUSTOM0_OP) && (funct3 == MULI_F3));
    wire is_cordic   = (opcode == CUSTOM0_OP) &&
                       (funct3 == COS_F3 || funct3 == SIN_F3 || funct3 == ATAN2_F3 || funct3 == HYPOT_F3);
    wire is_vec_mode = (opcode == CUSTOM0_OP) && (funct3 == ATAN2_F3 || funct3 == HYPOT_F3);

    wire is_fp_multi_dec = (opcode == OP_FP_OP) &&
                           (funct7 == FADD_F7 || funct7 == FSUB_F7 || funct7 == FMUL_F7 ||
                            funct7 == FDIV_F7 || (funct7 == FCVT_SW_F7 && instr[24:21] == 4'h0));
    wire is_fp_comb_dec  = (opcode == OP_FP_OP) &&
                           ((funct7 == FSGNJ_F7 && (funct3 == FSGNJ_F3 || funct3 == FSGNJN_F3 || funct3 == FSGNJX_F3)) ||
                            (funct7 == FMINMAX_F7 && (funct3 == FMIN_F3 || funct3 == FMAX_F3)) ||
                            (funct7 == FCMP_F7 && (funct3 == FLE_F3 || funct3 == FLT_F3 || funct3 == FEQ_F3)) ||
                            (funct7 == FCLASS_F7 && funct3 == FCLASS_F3 && instr[24:20] == 5'h0) ||
                            (funct7 == FCVT_WS_F7 && instr[24:21] == 4'h0));

    wire in_multi = (state == MULTI_EXEC);

    assign is_mul       = is_mul_op;
    assign is_fpu_multi = is_fp_multi_dec;
    assign is_fpu_comb  = is_fp_comb_dec;
    assign is_multi     = is_mul_op || is_cordic || is_fp_multi_dec;
    assign imm_i_out    = imm_i;
    assign cordic_d_now = is_vec_mode ? ~op_aux[31] : op_z[31];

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

    wire [4:0]  shamt   = in_multi ? iter_cnt : ((opcode == OP_IMM_OP) ? instr[24:20] : rs2_dat[4:0]);
    wire        is_sub  = !in_multi ? ((opcode == OP_REG_OP) && (funct3 == SUB_F3) && (funct7 == SUB_F7)) :
                          is_mul_op ? 1'b0 :
                          (sub_step == 2'd0) ? ~cordic_d_now :
                          (sub_step == 2'd1) ? cordic_d      : ~cordic_d;

    wire [31:0]        shift_l     = rs1_dat << shamt;
    wire [31:0]        shift_r_in  = in_multi ? ((sub_step == 2'd0) ? op_aux : op_acc) : rs1_dat;
    wire               shift_arith = in_multi ? 1'b1 : funct7[5];
    wire signed [32:0] shift_r_ext = $signed({shift_arith & shift_r_in[31], shift_r_in}) >>> shamt;
    wire [31:0]        shift_r     = shift_r_ext[31:0];

    wire [31:0] alu_a   = !in_multi ? rs1_dat :
                          is_mul_op ? op_acc  :
                          (sub_step == 2'd0) ? op_acc :
                          (sub_step == 2'd1) ? op_aux : op_z;
    wire [31:0] alu_b_i = (opcode == STORE_OP) ? imm_s : ((opcode == OP_REG_OP) ? rs2_dat : imm_i);
    wire [31:0] alu_b_m = is_mul_op ? shift_l : ((sub_step == 2'd2) ? {16'h0, atan_lut} : shift_r);
    wire [31:0] alu_b   = is_sub ? ~(in_multi ? alu_b_m : alu_b_i) : (in_multi ? alu_b_m : alu_b_i);
    wire [31:0] alu_sum = alu_a + alu_b + {31'h0, is_sub};

    assign alu_sum_out = alu_sum;

    wire [31:0] pc_plus_imm = pc + ((opcode == AUIPC) ? imm_u : ((opcode == JAL) ? imm_j : imm_b));
    wire [31:0] pc_plus_4   = pc + 32'd4;

    wire [31:0] cmp_b   = (opcode == OP_IMM_OP) ? imm_i : rs2_dat;
    wire        cmp_eq  = (rs1_dat == cmp_b);
    wire        cmp_lt  = ($signed(rs1_dat) < $signed(cmp_b));
    wire        cmp_ltu = (rs1_dat < cmp_b);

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
                    next_pc = alu_sum & ~32'd1;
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
                    ADDI_F3:  reg_dat = alu_sum;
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
                            reg_dat = alu_sum;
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
                if (is_fp_multi_dec || is_fp_comb_dec)
                    reg_we = 1'b1;
                else
                    halt = 1'b1;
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

endmodule