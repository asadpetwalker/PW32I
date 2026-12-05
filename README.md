# PW32I

A 32-bit RV32I CPU with 32-bit wide instructions implemented in Verilog.

---

## Introduction

PW32I is a 32-bit RISC-V (RV32I) CPU with 32-bit wide instructions, built for Tiny Tapeout on the GF180MCU (`gf180mcuD`) process. After building my first 16-bit custom CPU ([DFPuter](https://github.com/asadpetwalker/DFPuter)), my goal for the next chip was to implement the full base RV32I instruction set properly in Verilog—complete with 32 general-purpose 32-bit registers, byte/halfword/word memory access, and an SPI program loader.

---

## Specs

- **Architecture:** 32-bit RV32I CPU (`32 × 32-bit` registers `x0`–`x31`, with `x0` hardwired to `0`)
- **Programmer:** 3-wire SPI Loader (`CS_N`, `SCK`, `MOSI`) + `EN_RUN` mode pin
- **Memory:** 1 KB of SRAM across 4× `256x8` (`gf180mcu_ocd_ip_sram__sram256x8m8wm1`) byte-lane banks for single-cycle 32-bit fetches (plus a 64-byte `` `ifdef SYNTH `` fallback for FPGA emulation)
- **Control:** 7-state Finite State Machine (FSM)
- **Footprint & Target Clock:** `3x4` GF180MCU tiles (`1075.76 × 736.96 µm`), `20 MHz` (`50 ns`)

---

## Instruction Set Architecture (ISA)

PW32I implements the standard 32-bit little-endian **RV32I** base integer instruction set. All decoding, immediate sign-extension, arithmetic, shifting, comparison, and memory byte-lane alignment are handled directly inside `Controller`.

### Instruction Word Formats

| Format | `[31:25]` | `[24:20]` | `[19:15]` | `[14:12]` | `[11:7]` | `[6:0]` |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **R-type** | `funct7` | `rs2` | `rs1` | `funct3` | `rd` | `opcode` |
| **I-type** | `imm[11:5]` | `imm[4:0]` | `rs1` | `funct3` | `rd` | `opcode` |
| **S-type** | `imm[11:5]` | `rs2` | `rs1` | `funct3` | `imm[4:0]` | `opcode` |
| **B-type** | `imm[12\|10:5]` | `rs2` | `rs1` | `funct3` | `imm[4:1\|11]` | `opcode` |
| **U-type** | `imm[31:12]` | `imm[31:12]` | `imm[31:12]` | `imm[31:12]` | `rd` | `opcode` |
| **J-type** | `imm[20\|10:1\|11\|19:12]` | `imm[20\|10:1\|11\|19:12]` | `imm[20\|10:1\|11\|19:12]` | `imm[20\|10:1\|11\|19:12]` | `rd` | `opcode` |

### Supported RV32I Opcodes (`[6:0]`)

| Hex | Group | Instructions Implemented |
| :--- | :--- | :--- |
| `7'h37` | `LUI` | `LUI` (`imm_u -> rd`) |
| `7'h17` | `AUIPC` | `AUIPC` (`pc + imm_u -> rd`) |
| `7'h6F` | `JAL` | `JAL` (`pc + 4 -> rd`, `pc + imm_j -> pc`) |
| `7'h67` | `JALR_OP` | `JALR` (`pc + 4 -> rd`, `(rs1 + imm_i) & ~1 -> pc`) |
| `7'h63` | `BRANCH_OP` | `BEQ`, `BNE`, `BLT`, `BGE`, `BLTU`, `BGEU` |
| `7'h03` | `LOAD_OP` | `LB`, `LH`, `LW`, `LBU`, `LHU` |
| `7'h23` | `STORE_OP` | `SB`, `SH`, `SW` |
| `7'h13` | `OP_IMM_OP` | `ADDI`, `SLTI`, `SLTIU`, `XORI`, `ORI`, `ANDI`, `SLLI`, `SRLI`, `SRAI` |
| `7'h33` | `OP_REG_OP` | `ADD`, `SUB`, `SLL`, `SLT`, `SLTU`, `XOR`, `SRL`, `SRA`, `OR`, `AND` |
| `7'h0F` | `FENCE_OP` | `FENCE` (NOP in single-core in-order execution) |
| `7'h73` | `SYSTEM_OP` | `ECALL`, `EBREAK` (transitions core to `HALT`) |

### SPI Programmer & Pinout

Rather than using command opcodes, `SPIHandler` streams raw bytes directly into SRAM starting at byte address `0x000` whenever `CS_N = 0` and `EN_RUN = 0`. Bits are shifted in MSB-first on rising `SCK` edges (synchronized through 2-FF stages to `clk`), and `ram_addr[1:0]` routes each byte into its matching SRAM bank (`sram_b0`–`sram_b3`) in little-endian order. Raising both `CS_N = 1` and `EN_RUN = 1` enters `execute_mode` and starts execution at `PC = 0`.

| Pin | Direction | Signal | Description |
| :--- | :--- | :--- | :--- |
| `ui_in[0]` | Input | `cs_n` | Active-low SPI chip select |
| `ui_in[1]` | Input | `sck` | SPI clock |
| `ui_in[2]` | Input | `mosi` | SPI serial data in |
| `ui_in[3]` | Input | `en_run` | Run enable (`cs_n & en_run` starts CPU execution) |
| `uo_out[7:0]` | Output | `sram_q0` | Low byte of SRAM bank 0 (`Q` output) |

---

## Architecture

To keep 1-cycle 32-bit instruction fetches while closing 20 MHz timing and routing cleanly inside `3x4` tiles, the datapath uses three key optimizations:

1. **4-Bank Byte-Striped SRAM (`sram_b0`–`sram_b3`):** Splitting the memory into four `256x8` banks lets `FETCH` read all 32 bits in a single clock cycle, while `SB`, `SH`, and `SW` only assert `GWEN` on the active byte lanes.
2. **Banked Register File & Pipelined Writeback:** The 32 registers are organized into 4 banks of 8 (`regs_b0`–`regs_b3`) with native async reset (`dffrnq`). Register operands `rs1_dat` and `rs2_dat` are latched at the end of `DECODE`, and `EXECUTE` registers its results into `wb_*` flip-flops before committing in `WRITEBACK`, cutting the critical path in half.
3. **Shared Controller Hardware:** `Controller` merges `ADD`, `SUB`, `ADDI`, `JALR`, `LOAD`, and `STORE` onto a single 32-bit adder (`alu_sum`), shares a single 32-bit left/right shifter (`shift_l`, `shift_r`), and shares one signed/unsigned comparator across all branches and `SLT`/`SLTU` instructions.

### Finite State Machine (7 States)

| Encoding | State | Description |
| :--- | :--- | :--- |
| `3'h0` | `FETCH` | Presents `pc[9:2]` to all 4 SRAM banks |
| `3'h1` | `DECODE` | Latches `sram_q_word` into `instr` and reads `rs1_dat` / `rs2_dat` |
| `3'h2` | `EXECUTE` | Evaluates `Controller`, updates `pc`, and latches `wb_*` (or halts) |
| `3'h3` | `HALT` | Freezes CPU state on `ECALL` / `EBREAK` / illegal opcode |
| `3'h4` | `WRITEBACK` | Commits ALU/store results (or latches `LOAD` data from SRAM) |
| `3'h5` | `MEM_ACCESS` | Reads target address from SRAM on `LOAD` instructions |
| `3'h6` | `LOAD_WB` | Commits loaded byte/halfword/word into `regs` |

---

## Conclusion & Next Steps

The main problem I had with this was with routing and architecture optimization, but it also allowed me to make an actually complete architecture with a not terrible ISA.

Next, I want to use the fact that I still have a couple opcodes left to add a hardware **CORDIC** or **matrix accelerator** directly onto this RV32I core, since it's pretty versatile.
