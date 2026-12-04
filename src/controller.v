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
    end

endmodule