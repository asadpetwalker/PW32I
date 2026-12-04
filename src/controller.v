`default_nettype none
`include "defines.vh"

module Controller (
    input wire clk,
    input wire rst_n,

    input wire [3:0] sflags,
    input wire [2:0] state,

    input wire [6:0] opcode,
    input wire [4:0] rd,
    input wire [3:0] funct3,
    input wire [5:0] rs1,
    input wire [5:0] rs2,
    input wire [7:0] funct7
);



endmodule