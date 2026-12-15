/* verilator lint_off UNUSEDPARAM */
`ifndef DEFINESvh
`define DEFINESvh

// ADDR Width
localparam ADDRw = 10;

// States
localparam FETCH      = 3'h0;
localparam DECODE     = 3'h1;
localparam EXECUTE    = 3'h2;
localparam HALT       = 3'h3;
localparam WRITEBACK  = 3'h4;
localparam MEM_ACCESS = 3'h5;
localparam LOAD_WB    = 3'h6;
localparam MULTI_EXEC = 3'h7;

// Default RV32I OPCODES
localparam LUI   = 7'h37; // instruction[31:12] -> rd
localparam AUIPC = 7'h17; // instruction[31:12] + PC -> rd
localparam JAL   = 7'h6F; // PC + imm -> pc, PC + 4 -> rd

// OPCODE, FUNCT3
localparam JALR_OP     = 7'h67; // (rs1 + imm) & ~1 -> pc, PC + 4 -> rd
localparam JALR_F3     = 3'h0;

localparam BRANCH_OP   = 7'h63;
localparam BEQ_F3      = 3'h0;
localparam BNE_F3      = 3'h1;
localparam BLT_F3      = 3'h4;
localparam BGE_F3      = 3'h5;
localparam BLTU_F3     = 3'h6;
localparam BGEU_F3     = 3'h7;

localparam LOAD_OP     = 7'h03;
localparam LB_F3       = 3'h0;
localparam LH_F3       = 3'h1;
localparam LW_F3       = 3'h2;
localparam LBU_F3      = 3'h4;
localparam LHU_F3      = 3'h5;

localparam STORE_OP    = 7'h23;
localparam SB_F3       = 3'h0;
localparam SH_F3       = 3'h1;
localparam SW_F3       = 3'h2;

localparam OP_IMM_OP   = 7'h13;
localparam ADDI_F3     = 3'h0;
localparam SLTI_F3     = 3'h2;
localparam SLTIU_F3    = 3'h3;
localparam XORI_F3     = 3'h4;
localparam ORI_F3      = 3'h6;
localparam ANDI_F3     = 3'h7;

localparam FENCE_OP    = 7'h0F;
localparam FENCE_F3    = 3'h0;

// OPCODE, FUNCT3, FUNCT7
localparam SLLI_F3     = 3'h1;
localparam SLLI_F7     = 7'h00;

localparam SRLI_F3     = 3'h5;
localparam SRLI_F7     = 7'h00;

localparam SRAI_F3     = 3'h5;
localparam SRAI_F7     = 7'h20;

localparam OP_REG_OP   = 7'h33;
localparam ADD_F3      = 3'h0;
localparam ADD_F7      = 7'h00;

localparam SUB_F3      = 3'h0;
localparam SUB_F7      = 7'h20;

localparam MUL_F7      = 7'h01;

localparam SLL_F3      = 3'h1;
localparam SLL_F7      = 7'h00;

localparam SLT_F3      = 3'h2;
localparam SLT_F7      = 7'h00;

localparam SLTU_F3     = 3'h3;
localparam SLTU_F7     = 7'h00;

localparam XOR_F3      = 3'h4;
localparam XOR_F7      = 7'h00;

localparam SRL_F3      = 3'h5;
localparam SRL_F7      = 7'h00;

localparam SRA_F3      = 3'h5;
localparam SRA_F7      = 7'h20;

localparam OR_F3       = 3'h6;
localparam OR_F7       = 7'h00;

localparam AND_F3      = 3'h7;
localparam AND_F7      = 7'h00;

localparam CUSTOM0_OP  = 7'h0B;
localparam MULI_F3     = 3'h0;
localparam COS_F3      = 3'h1;
localparam SIN_F3      = 3'h2;
localparam ATAN2_F3    = 3'h3;
localparam HYPOT_F3    = 3'h4;

localparam OP_FP_OP    = 7'h53;
localparam FADD_F7     = 7'h00;
localparam FSUB_F7     = 7'h04;
localparam FMUL_F7     = 7'h08;
localparam FDIV_F7     = 7'h0C;
localparam FSGNJ_F7    = 7'h10;
localparam FMINMAX_F7  = 7'h14;
localparam FCMP_F7     = 7'h50;
localparam FCVT_WS_F7  = 7'h60;
localparam FCVT_SW_F7  = 7'h68;
localparam FCLASS_F7   = 7'h70;

localparam FSGNJ_F3    = 3'h0;
localparam FSGNJN_F3   = 3'h1;
localparam FSGNJX_F3   = 3'h2;
localparam FMIN_F3     = 3'h0;
localparam FMAX_F3     = 3'h1;
localparam FLE_F3      = 3'h0;
localparam FLT_F3      = 3'h1;
localparam FEQ_F3      = 3'h2;
localparam FCLASS_F3   = 3'h1;

// SYSTEM (opcode 7'h73, funct3 3'h0, funct12 inst[31:20])
localparam SYSTEM_OP   = 7'h73;
localparam SYSTEM_F3   = 3'h0;
localparam ECALL_F12   = 12'h000;
localparam EBREAK_F12  = 12'h001;

`endif
/* verilator lint_on UNUSEDPARAM */
