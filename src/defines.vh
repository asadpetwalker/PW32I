`ifndef DEFINESvh
`define DEFINESvh

// ADDR Width
localparam ADDRw = 10;

// States

localparam FETCH   = 2'h0;
localparam DECODE  = 2'h1;
localparam EXECUTE = 2'h2;
localparam HALT    = 2'h3;

`endif