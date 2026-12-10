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

// Requires:

// OPCODE
localparam LUI   = 7'h37; // instruction[31:12] -> rd
localparam AUIPC = 7'h17; // instruction[31:12] + PC -> rd
localparam JAL   = 7'h6F; // PC + imm -> pc, PC + 4 -> rd

// OPCODE, FUNCT3
localparam JALR_OP     = 7'h67; // (rs1 + imm) & ~1 -> pc, PC + 4 -> rd
localparam JALR_F3     = 3'h0;  // [JALR_OP funct3] jump and link register
        
localparam BRANCH_OP   = 7'h63; // conditional branch group (selected by funct3)
localparam BEQ_F3      = 3'h0;  // [BRANCH_OP funct3] rs1 == rs2 -> PC + imm -> pc
localparam BNE_F3      = 3'h1;  // [BRANCH_OP funct3] rs1 != rs2 -> PC + imm -> pc
localparam BLT_F3      = 3'h4;  // [BRANCH_OP funct3] $signed(rs1) < $signed(rs2) -> PC + imm -> pc
localparam BGE_F3      = 3'h5;  // [BRANCH_OP funct3] $signed(rs1) >= $signed(rs2) -> PC + imm -> pc
localparam BLTU_F3     = 3'h6;  // [BRANCH_OP funct3] rs1 < rs2 -> PC + imm -> pc
localparam BGEU_F3     = 3'h7;  // [BRANCH_OP funct3] rs1 >= rs2 -> PC + imm -> pc

localparam LOAD_OP     = 7'h03; // memory load group (selected by funct3)
localparam LB_F3       = 3'h0;  // [LOAD_OP funct3] sext(mem[rs1 + imm][7:0]) -> rd
localparam LH_F3       = 3'h1;  // [LOAD_OP funct3] sext(mem[rs1 + imm +: 2][15:0]) -> rd
localparam LW_F3       = 3'h2;  // [LOAD_OP funct3] mem[rs1 + imm +: 4] -> rd
localparam LBU_F3      = 3'h4;  // [LOAD_OP funct3] zext(mem[rs1 + imm][7:0]) -> rd
localparam LHU_F3      = 3'h5;  // [LOAD_OP funct3] zext(mem[rs1 + imm +: 2][15:0]) -> rd

localparam STORE_OP    = 7'h23; // memory store group (selected by funct3)
localparam SB_F3       = 3'h0;  // [STORE_OP funct3] rs2[7:0] -> mem[rs1 + imm]
localparam SH_F3       = 3'h1;  // [STORE_OP funct3] rs2[15:0] -> mem[rs1 + imm +: 2]
localparam SW_F3       = 3'h2;  // [STORE_OP funct3] rs2[31:0] -> mem[rs1 + imm +: 4]

localparam OP_IMM_OP   = 7'h13; // ALU immediate group (selected by funct3, plus funct7 for shifts)
localparam ADDI_F3     = 3'h0;  // [OP_IMM_OP funct3] rs1 + imm -> rd
localparam SLTI_F3     = 3'h2;  // [OP_IMM_OP funct3] ($signed(rs1) < $signed(imm)) ? 1 : 0 -> rd
localparam SLTIU_F3    = 3'h3;  // [OP_IMM_OP funct3] (rs1 < imm) ? 1 : 0 -> rd
localparam XORI_F3     = 3'h4;  // [OP_IMM_OP funct3] rs1 ^ imm -> rd
localparam ORI_F3      = 3'h6;  // [OP_IMM_OP funct3] rs1 | imm -> rd
localparam ANDI_F3     = 3'h7;  // [OP_IMM_OP funct3] rs1 & imm -> rd

localparam FENCE_OP    = 7'h0F; // memory/IO ordering group
localparam FENCE_F3    = 3'h0;  // [FENCE_OP funct3] order pred -> succ memory/IO accesses

// OPCODE, FUNCT3, FUNCT7
localparam SLLI_F3     = 3'h1;  // [OP_IMM_OP funct3] shift left logical immediate
localparam SLLI_F7     = 7'h00; // [OP_IMM_OP + SLLI_F3 funct7] rs1 << shamt -> rd

localparam SRLI_F3     = 3'h5;  // [OP_IMM_OP funct3] shift right immediate (logical or arithmetic via funct7)
localparam SRLI_F7     = 7'h00; // [OP_IMM_OP + SRLI_F3 funct7] rs1 >> shamt (logical) -> rd

localparam SRAI_F3     = 3'h5;  // [OP_IMM_OP funct3] shift right immediate (logical or arithmetic via funct7)
localparam SRAI_F7     = 7'h20; // [OP_IMM_OP + SRAI_F3 funct7] $signed(rs1) >>> shamt (arithmetic) -> rd

localparam OP_REG_OP   = 7'h33; // ALU register-register group (selected by funct3 + funct7)
localparam ADD_F3      = 3'h0;  // [OP_REG_OP funct3] add/sub (selected by funct7)
localparam ADD_F7      = 7'h00; // [OP_REG_OP + ADD_F3 funct7] rs1 + rs2 -> rd

localparam SUB_F3      = 3'h0;  // [OP_REG_OP funct3] add/sub (selected by funct7)
localparam SUB_F7      = 7'h20; // [OP_REG_OP + SUB_F3 funct7] rs1 - rs2 -> rd

localparam MUL_F7      = 7'h01;

localparam SLL_F3      = 3'h1;  // [OP_REG_OP funct3] shift left logical register
localparam SLL_F7      = 7'h00; // [OP_REG_OP + SLL_F3 funct7] rs1 << rs2[4:0] -> rd

localparam SLT_F3      = 3'h2;  // [OP_REG_OP funct3] set less than signed
localparam SLT_F7      = 7'h00; // [OP_REG_OP + SLT_F3 funct7] ($signed(rs1) < $signed(rs2)) ? 1 : 0 -> rd

localparam SLTU_F3     = 3'h3;  // [OP_REG_OP funct3] set less than unsigned
localparam SLTU_F7     = 7'h00; // [OP_REG_OP + SLTU_F3 funct7] (rs1 < rs2) ? 1 : 0 -> rd

localparam XOR_F3      = 3'h4;  // [OP_REG_OP funct3] bitwise XOR register
localparam XOR_F7      = 7'h00; // [OP_REG_OP + XOR_F3 funct7] rs1 ^ rs2 -> rd

localparam SRL_F3      = 3'h5;  // [OP_REG_OP funct3] shift right register (logical or arithmetic via funct7)
localparam SRL_F7      = 7'h00; // [OP_REG_OP + SRL_F3 funct7] rs1 >> rs2[4:0] (logical) -> rd

localparam SRA_F3      = 3'h5;  // [OP_REG_OP funct3] shift right register (logical or arithmetic via funct7)
localparam SRA_F7      = 7'h20; // [OP_REG_OP + SRA_F3 funct7] $signed(rs1) >>> rs2[4:0] (arithmetic) -> rd

localparam OR_F3       = 3'h6;  // [OP_REG_OP funct3] bitwise OR register
localparam OR_F7       = 7'h00; // [OP_REG_OP + OR_F3 funct7] rs1 | rs2 -> rd

localparam AND_F3      = 3'h7;  // [OP_REG_OP funct3] bitwise AND register
localparam AND_F7      = 7'h00; // [OP_REG_OP + AND_F3 funct7] rs1 & rs2 -> rd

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
localparam SYSTEM_OP   = 7'h73;   // system/environment trap group
localparam SYSTEM_F3   = 3'h0;    // [SYSTEM_OP funct3] environment call/break
localparam ECALL_F12   = 12'h000; // [SYSTEM_OP + SYSTEM_F3 funct12] environment call trap
localparam EBREAK_F12  = 12'h001; // [SYSTEM_OP + SYSTEM_F3 funct12] breakpoint trap

`endif