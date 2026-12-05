`ifndef SRAM_BB_V
`define SRAM_BB_V

`ifndef SIM
(* blackbox *)
module gf180mcu_ocd_ip_sram__sram256x8m8wm1 (
  input           CLK,
  input           CEN,    //Chip Enable Negative
  input           GWEN,   //Global Write Enable Negative
  input   [7:0]   WEN,    //Write Enable Negative
  input   [7:0]   A,
  input   [7:0]   D,
  output  [7:0]   Q
);
endmodule
`endif

`endif