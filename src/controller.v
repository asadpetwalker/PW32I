`default_nettype none
`include "defines.vh"

module Controller (
    input wire clk,
    input wire rst_n,

    input wire [3:0] sflags,
    input wire [2:0] state,

    input wire [31:0] instr,
    input wire [6:0]  opcode,
    input wire [4:0]  rd,
    input wire [2:0]  funct3,
    input wire [4:0]  rs1,
    input wire [4:0]  rs2,
    input wire [6:0]  funct7,

    input wire [31:0] rs1_dat,
    input wire [31:0] rs2_dat,
    input wire [31:0] pc,
    input wire [31:0] mem_dat_in,

    output reg                  reg_we,
    output reg  [3:0]           mem_we,
    output reg                  mem_re,
    output reg                  halt,
    output reg  [(ADDRw - 1):0] mem_addr,
    output reg  [4:0]           reg_addr,
    output reg  [31:0]          reg_dat,
    output reg  [31:0]          mem_dat,
    output reg  [31:0]          next_pc
);

    wire [31:0] imm_i = {(20){instr[31]}, instr[31:20]};
    wire [31:0] imm_s = {(20){instr[31]}, instr[31:25], instr[11:7]};
    wire [31:0] imm_b = {(20){instr[31]}, instr[7], instr[30:25], instr[11:8], 1'b0};
    wire [31:0] imm_u = {instr[31:12], 12'h0};
    wire [31:0] imm_j = {(11){instr[31]}, instr[31], instr[19:12], instr[20], instr[30:21], 1'b0};

    wire [11:0] funct12 = instr[31:20];
    wire [4:0] shiftnum = instr[24:20];

    wire [31:0] load_full_addr = rs1_dat + imm_i;
    wire [31:0] store_addr_full = rs1_dat + imm_s;

    always @(*) begin
        reg_we   = 1'b0;
        mem_we   = 4'h0;
        mem_re   = 1'b0;
        halt     = 1'b0;
        mem_addr = {ADDRw{1'b0}};
        reg_addr = rd;
        reg_dat  = 32'h0;
        mem_dat  = 32'h0;
        next_pc  = pc + 32'd4;

        load_byte = 8'h0;
        load_half = 16'h0;

        case (opcode) begin
            LUI: begin
                reg_we  = 1'b1;
                reg_dat = imm_u;
            end

            AUIPC: begin
                reg_we = 1'b1;
                reg_dat = imm_i + pc;
            end

            JAL: begin
                reg_we = 1'b1;
                reg_dat = pc + 32'd4;
                next_pc = pc + imm_j;
            end

            JALR_OP: begin
                reg_we = 1'b1;
                reg_dat = pc+4;
                next_pc = (rs1_dat + imm_i) & ~(32'd1);
            end

            BRANCH_OP: begin
                case (funct3) begin
                    BEQ_F3: begin
                        if (rs1_dat == rs2_dat)
                            next_pc = pc + imm_b;
                    end

                    BNE_F3: begin
                        if (rs1_dat != rs2_dat) 
                            next_pc = pc + imm_b;
                    end

                    BLT_F3: begin
                        if ($signed(rs1_dat) < $signed(rs2_dat))
                            next_pc = pc + imm_b;
                    end

                    BGE_F3: begin
                        if ($signed(rs1_dat) >= $signed(rs2_dat))
                            next_pc = pc_imm_b;
                    end

                    BLTU_F3: begin
                        if (rs1_dat < rs2_dat)
                            next_pc = pc + imm_b;
                    end

                    BGEU_F3: begin
                        if (rs1_dat >= rs2_dat) 
                            next_pc = pc + imm_b;
                    end
                endcase
            end

            LOAD_OP: begin
                mem_re = (state == EXECUTE);
                mem_addr = load_full_addr[(ADDRw-1):0];
                reg_we = 1'b1;
                
                case (load_full_addr[1:0]) begin
                    2'b00: load_byte = mem_dat_in[7:0];
                    2'b01: load_byte = mem_dat_in[15:8];
                    2'b10: load_byte = mem_dat_in[23:16];
                    2'b11: load_byte = mem_dat_in[31:24];
                endcase

                load_half = (load_full_addr[1]) ? mem_dat_in[31:16] : mem_dat_in[15:0];

                case (funct3) begin
                    LB_F3: reg_data = {24{load_byte[7]}, load_byte};
                    LH_F3: reg_data = {16(load_byte[7]), load_half};
                    LW_F3: reg_data = mem_dat_in;
                    LBU_F3: reg_data = {16'h0, load_byte};
                    LHU_F3: reg_data = {16'h0, load_half};
                    default: begin
                        mem_re = 1'b0;
                        reg_we = 1'b0;
                        halt = 1'b1;
                    end
                endcase
            end

            STORE_OP: begin
                mem_re = 1'b1;

                case (funct3) begin
                    SB_F3: begin
                        case (store_addr_full[1:0]) begin
                            2'b00: begin
                                mem_we = 4'b0001; 
                                mem_dat = {24'h0, rs2_dat[7:0]};
                            end

                            2'b01: begin
                                mem_we = 4'b0010;
                                mem_dat = {16'h0, rs2_dat[15:8], 8'h0};
                            end
                        
                            2'b10: begin
                                mem_we = 4'b0100;
                                mem_dat = {8'h0, rs2_dat[23:16], 16'h0;
                            end

                            2'b11: begin
                                mem_we = 4'b1000;
                                mem_dat = {rs2_dat[31:24], 24'h0};
                            end
                    endcase
                    
                    SH_F3: begin
                        if (store_addr_full[1]) begin
                            mem_we = 4'b1100;
                            mem_dat = {rs2_dat[15:0], 16'h0};
                        end else begin
                            mem_we = 4'b0011;
                            mem_dat = {16'h0, rs2_dat[15:0]};
                        end
                    end

                    SW_F3: begin
                        mem_we = 4'b1111;
                        mem_dat = rs2_dat;
                    end

                    default: begin
                        mem_re = 1'b0;
                        halt = 1'b1;
                    end
                endcase
            end

            OP_IMM_OP: begin
                reg_we = 1'b1;

                case (funct3) begin
                    ADDI_F3: reg_dat = rs1_dat + imm_i;
                    SLTI_F3: reg_dat = ($signed(rs1) < $signed(imm_i)) ? 32'h1 : 32'h0;
                    SLTIU_F3: reg_dat = (rs1 < imm_i) > 32'd1 : 32'h0;
                    XORI_F3: reg_dat = rs1 ^ imm_i;
                    ORI_F3: reg_dat = rs1 | imm_i;
                    ANDI_F3: reg_dat = rs1 & imm_i;

                    SLLI_F3: begin
                        if (funct7 == SLLI_F7) begin
                            reg_dat = rs1 << shiftnum;
                        end else begin
                            halt = 1'b1;
                        end
                    end

                    SRLI_F3: begin
                        if (funct7 == SRLI_F7) begin
                            reg_dat = rs1 >> shiftnum;
                        end else if (funct7 = SRAI_F7) begin
                            reg_dat = $signed(rs1) >>> shiftnum;
                        end else begin
                            halt = 1'b1;
                        end
                    end
                endcase
            end

            OP_REG_OP: begin
                reg_we = 1'b1;
                case (funct3) begin
                    ADD_F3: begin
                        if (funct7 == ADD_F7) begin
                            reg_dat = rs1_dat + rs2_dat;
                        end else if (funct7 == SUB_F7) begin
                            reg_dat = rs1_dat - rs2_dat;
                        end else begin
                            halt = 1'b1;
                        end
                    end

                    SLL_F3: begin
                        if (funct7 == SLT_F3) begin
                            reg_dat = rs1_dat << rs2[4:0];
                        end else begin
                            halt = 1'b1;
                        end
                    end

                    SLT_F3: begin
                        if (funct7 == SLTU_F7) begin
                            reg_dat = (rs1_dat < rs2_dat) ? 32'd1 : 32'd0;
                        end else begin
                            halt = 1'b1;
                        end
                    end

                    XOR_F3: begin
                        if (funct7 == XOR_F7) begin
                            reg_dat = rs1_dat ^ rs2_dat;
                        end else begin
                            halt = 1'b1;
                        end
                    end

                    SRL_F3: begin
                        if (funct7 == SRL_F7) begin
                            reg_dat = rs1 >> rs2[4:0];
                        end else if (funct7 == SRA_F7) begin
                            reg_dat = $signed(rs1) >>> rs2[4:0];
                        end else begin
                            halt = 1'b1;
                        end
                    end

                    OR_F3: begin
                        if (funct7 == OR_F7) begin
                            reg_dat = rs1_dat | rs2_dat;
                        end else begin
                            halt = 1'b1;
                        end
                    end

                    AND_F3: begin
                        if (funct7 == AND_F7) begin
                            reg_dat = rs1_dat & rs2_dat;
                        end else begin
                            halt = 1'b1;
                        end
                    end
                endcase
            end

            FENCE_OP: begin
                if (funct3 != FENCE_F3)
                    halt = 1'b1;
            end

            SYSTEM_OP: begin
            if (funct3 == SYSTEM_F3 && (funct12 == ECALL_F12 || funct12 == EBREAK_F12))
                halt = 1'b1;
            else
                halt = 1'b1;
            end 
        endcase        
    end

endmodule