<!---

This file is used to generate your project datasheet. Please fill in the information below and delete any unused
sections.

You can also include images in this folder and reference them in the markdown. Each image must be less than
512 kb in size, and the name of the image must contain ONLY letters, numbers, underscores, and dashes.

-->

## How it works

DFPuter is a 32-bit CPU with exact regards to the RV32I architecture.

## How to test

1. Set `ena = 1` and hold `rst_n = 0` for several clock cycles on `clk` to reset the CPU registers and program counter.
2. Release reset (`rst_n = 1`) and drive `ui_in` with the desired input data while pulsing `clk`.
3. Observe the CPU state and output data on `uo_out`.

## External hardware

None required.