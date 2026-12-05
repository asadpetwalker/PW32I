import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles

OP_LUI    = 0x37
OP_AUIPC  = 0x17
OP_JAL    = 0x6F
OP_JALR   = 0x67
OP_BRANCH = 0x63
OP_LOAD   = 0x03
OP_STORE  = 0x23
OP_IMM    = 0x13
OP_REG    = 0x33
OP_FENCE  = 0x0F
OP_SYSTEM = 0x73

F3_JALR   = 0x0
F3_BEQ    = 0x0
F3_BNE    = 0x1
F3_BLT    = 0x4
F3_BGE    = 0x5
F3_BLTU   = 0x6
F3_BGEU   = 0x7

F3_LB     = 0x0
F3_LH     = 0x1
F3_LW     = 0x2
F3_LBU    = 0x4
F3_LHU    = 0x5

F3_SB     = 0x0
F3_SH     = 0x1
F3_SW     = 0x2

F3_ADDI   = 0x0
F3_SLLI   = 0x1
F3_SLTI   = 0x2
F3_SLTIU  = 0x3
F3_XORI   = 0x4
F3_SRLI   = 0x5
F3_SRAI   = 0x5
F3_ORI    = 0x6
F3_ANDI   = 0x7

F3_ADD    = 0x0
F3_SUB    = 0x0
F3_SLL    = 0x1
F3_SLT    = 0x2
F3_SLTU   = 0x3
F3_XOR    = 0x4
F3_SRL    = 0x5
F3_SRA    = 0x5
F3_OR     = 0x6
F3_AND    = 0x7

F3_FENCE  = 0x0
F3_SYSTEM = 0x0

F7_ZERO   = 0x00
F7_ALT    = 0x20

F12_ECALL  = 0x000
F12_EBREAK = 0x001

PIN_CS_N   = 1 << 0
PIN_SCK    = 1 << 1
PIN_MOSI   = 1 << 2
PIN_EN_RUN = 1 << 3

SPI_HALF_CLKS = 8


def _to_le_bytes(word):
    return [
        (word >> 0) & 0xFF,
        (word >> 8) & 0xFF,
        (word >> 16) & 0xFF,
        (word >> 24) & 0xFF,
    ]


def asm_r(op, rd, f3, rs1, rs2, f7):
    w = ((f7 & 0x7F) << 25) | ((rs2 & 0x1F) << 20) | ((rs1 & 0x1F) << 15) | ((f3 & 0x7) << 12) | ((rd & 0x1F) << 7) | (op & 0x7F)
    return _to_le_bytes(w)


def asm_i(op, rd, f3, rs1, imm):
    w = ((imm & 0xFFF) << 20) | ((rs1 & 0x1F) << 15) | ((f3 & 0x7) << 12) | ((rd & 0x1F) << 7) | (op & 0x7F)
    return _to_le_bytes(w)


def asm_s(op, f3, rs1, rs2, imm):
    imm12 = imm & 0xFFF
    w = (((imm12 >> 5) & 0x7F) << 25) | ((rs2 & 0x1F) << 20) | ((rs1 & 0x1F) << 15) | ((f3 & 0x7) << 12) | ((imm12 & 0x1F) << 7) | (op & 0x7F)
    return _to_le_bytes(w)


def asm_b(op, f3, rs1, rs2, imm):
    imm13 = imm & 0x1FFF
    w = (
        (((imm13 >> 12) & 0x1) << 31)
        | (((imm13 >> 5) & 0x3F) << 25)
        | ((rs2 & 0x1F) << 20)
        | ((rs1 & 0x1F) << 15)
        | ((f3 & 0x7) << 12)
        | (((imm13 >> 1) & 0xF) << 8)
        | (((imm13 >> 11) & 0x1) << 7)
        | (op & 0x7F)
    )
    return _to_le_bytes(w)


def asm_u(op, rd, imm20):
    w = ((imm20 & 0xFFFFF) << 12) | ((rd & 0x1F) << 7) | (op & 0x7F)
    return _to_le_bytes(w)


def asm_j(op, rd, imm):
    imm21 = imm & 0x1FFFFF
    w = (
        (((imm21 >> 20) & 0x1) << 31)
        | (((imm21 >> 1) & 0x3FF) << 21)
        | (((imm21 >> 11) & 0x1) << 20)
        | (((imm21 >> 12) & 0xFF) << 12)
        | ((rd & 0x1F) << 7)
        | (op & 0x7F)
    )
    return _to_le_bytes(w)


def asm_lui(rd, imm20):
    return asm_u(OP_LUI, rd, imm20)


def asm_auipc(rd, imm20):
    return asm_u(OP_AUIPC, rd, imm20)


def asm_jal(rd, imm):
    return asm_j(OP_JAL, rd, imm)


def asm_jalr(rd, rs1, imm):
    return asm_i(OP_JALR, rd, F3_JALR, rs1, imm)


def asm_beq(rs1, rs2, imm):
    return asm_b(OP_BRANCH, F3_BEQ, rs1, rs2, imm)


def asm_bne(rs1, rs2, imm):
    return asm_b(OP_BRANCH, F3_BNE, rs1, rs2, imm)


def asm_blt(rs1, rs2, imm):
    return asm_b(OP_BRANCH, F3_BLT, rs1, rs2, imm)


def asm_bge(rs1, rs2, imm):
    return asm_b(OP_BRANCH, F3_BGE, rs1, rs2, imm)


def asm_bltu(rs1, rs2, imm):
    return asm_b(OP_BRANCH, F3_BLTU, rs1, rs2, imm)


def asm_bgeu(rs1, rs2, imm):
    return asm_b(OP_BRANCH, F3_BGEU, rs1, rs2, imm)


def asm_lb(rd, rs1, imm):
    return asm_i(OP_LOAD, rd, F3_LB, rs1, imm)


def asm_lh(rd, rs1, imm):
    return asm_i(OP_LOAD, rd, F3_LH, rs1, imm)


def asm_lw(rd, rs1, imm):
    return asm_i(OP_LOAD, rd, F3_LW, rs1, imm)


def asm_lbu(rd, rs1, imm):
    return asm_i(OP_LOAD, rd, F3_LBU, rs1, imm)


def asm_lhu(rd, rs1, imm):
    return asm_i(OP_LOAD, rd, F3_LHU, rs1, imm)


def asm_sb(rs2, rs1, imm):
    return asm_s(OP_STORE, F3_SB, rs1, rs2, imm)


def asm_sh(rs2, rs1, imm):
    return asm_s(OP_STORE, F3_SH, rs1, rs2, imm)


def asm_sw(rs2, rs1, imm):
    return asm_s(OP_STORE, F3_SW, rs1, rs2, imm)


def asm_addi(rd, rs1, imm):
    return asm_i(OP_IMM, rd, F3_ADDI, rs1, imm)


def asm_slti(rd, rs1, imm):
    return asm_i(OP_IMM, rd, F3_SLTI, rs1, imm)


def asm_sltiu(rd, rs1, imm):
    return asm_i(OP_IMM, rd, F3_SLTIU, rs1, imm)


def asm_xori(rd, rs1, imm):
    return asm_i(OP_IMM, rd, F3_XORI, rs1, imm)


def asm_ori(rd, rs1, imm):
    return asm_i(OP_IMM, rd, F3_ORI, rs1, imm)


def asm_andi(rd, rs1, imm):
    return asm_i(OP_IMM, rd, F3_ANDI, rs1, imm)


def asm_slli(rd, rs1, shamt):
    return asm_i(OP_IMM, rd, F3_SLLI, rs1, (F7_ZERO << 5) | (shamt & 0x1F))


def asm_srli(rd, rs1, shamt):
    return asm_i(OP_IMM, rd, F3_SRLI, rs1, (F7_ZERO << 5) | (shamt & 0x1F))


def asm_srai(rd, rs1, shamt):
    return asm_i(OP_IMM, rd, F3_SRAI, rs1, (F7_ALT << 5) | (shamt & 0x1F))


def asm_add(rd, rs1, rs2):
    return asm_r(OP_REG, rd, F3_ADD, rs1, rs2, F7_ZERO)


def asm_sub(rd, rs1, rs2):
    return asm_r(OP_REG, rd, F3_SUB, rs1, rs2, F7_ALT)


def asm_sll(rd, rs1, rs2):
    return asm_r(OP_REG, rd, F3_SLL, rs1, rs2, F7_ZERO)


def asm_slt(rd, rs1, rs2):
    return asm_r(OP_REG, rd, F3_SLT, rs1, rs2, F7_ZERO)


def asm_sltu(rd, rs1, rs2):
    return asm_r(OP_REG, rd, F3_SLTU, rs1, rs2, F7_ZERO)


def asm_xor(rd, rs1, rs2):
    return asm_r(OP_REG, rd, F3_XOR, rs1, rs2, F7_ZERO)


def asm_srl(rd, rs1, rs2):
    return asm_r(OP_REG, rd, F3_SRL, rs1, rs2, F7_ZERO)


def asm_sra(rd, rs1, rs2):
    return asm_r(OP_REG, rd, F3_SRA, rs1, rs2, F7_ALT)


def asm_or(rd, rs1, rs2):
    return asm_r(OP_REG, rd, F3_OR, rs1, rs2, F7_ZERO)


def asm_and(rd, rs1, rs2):
    return asm_r(OP_REG, rd, F3_AND, rs1, rs2, F7_ZERO)


def asm_nop():
    return asm_addi(0, 0, 0)


def asm_ecall():
    return asm_i(OP_SYSTEM, 0, F3_SYSTEM, 0, F12_ECALL)


def asm_ebreak():
    return asm_i(OP_SYSTEM, 0, F3_SYSTEM, 0, F12_EBREAK)


def encode_program(instructions):
    prog = []
    for ins in instructions:
        prog.extend(ins)
    return prog


def make_clock(clk, period=50, unit="ns"):
    try:
        return Clock(clk, period, unit=unit)
    except TypeError:
        return Clock(clk, period, units=unit)


async def reset_dut(dut):
    clock = make_clock(dut.clk, 50, "ns")
    cocotb.start_soon(clock.start())

    dut.ena.value = 1
    dut.ui_in.value = PIN_CS_N
    dut.uio_in.value = 0x00
    dut.rst_n.value = 0
    await ClockCycles(dut.clk, 10)
    dut.rst_n.value = 1
    await ClockCycles(dut.clk, 5)


def _drive_spi(dut, cs_n, sck, mosi, en_run=0):
    dut.ui_in.value = (
        (PIN_CS_N if cs_n else 0)
        | (PIN_SCK if sck else 0)
        | (PIN_MOSI if mosi else 0)
        | (PIN_EN_RUN if en_run else 0)
    )


async def spi_cs_low(dut):
    _drive_spi(dut, cs_n=0, sck=0, mosi=0, en_run=0)
    await ClockCycles(dut.clk, 4)


async def spi_cs_high(dut, en_run=0):
    _drive_spi(dut, cs_n=1, sck=0, mosi=0, en_run=en_run)
    await ClockCycles(dut.clk, 6)


async def spi_transfer_byte(dut, tx_byte):
    for bit in range(7, -1, -1):
        mosi = (tx_byte >> bit) & 1
        _drive_spi(dut, cs_n=0, sck=0, mosi=mosi, en_run=0)
        await ClockCycles(dut.clk, SPI_HALF_CLKS)

        _drive_spi(dut, cs_n=0, sck=1, mosi=mosi, en_run=0)
        await ClockCycles(dut.clk, SPI_HALF_CLKS)

    _drive_spi(dut, cs_n=0, sck=0, mosi=0, en_run=0)
    await ClockCycles(dut.clk, SPI_HALF_CLKS)


async def spi_write_program(dut, data):
    await spi_cs_low(dut)
    for b in data:
        await spi_transfer_byte(dut, b & 0xFF)
    await spi_cs_high(dut, en_run=0)


async def spi_exec(dut, cycles=80):
    _drive_spi(dut, cs_n=1, sck=0, mosi=0, en_run=1)
    seen = []
    for cyc in range(cycles):
        await ClockCycles(dut.clk, 1)
        if cyc < 12:
            try:
                dut._log.info(
                    f"cyc={cyc} state={dut.user_project.state.value} "
                    f"pc={dut.user_project.pc.value} "
                    f"instr={dut.user_project.instr.value} "
                    f"halt={dut.user_project.ctrl_halt.value} "
                    f"next_pc={dut.user_project.ctrl_next_pc.value} "
                    f"q={dut.user_project.sram_q_word.value}"
                )
            except AttributeError:
                pass
        try:
            seen.append(int(dut.uo_out.value))
        except ValueError:
            pass
    return seen


@cocotb.test()
async def test_xor_branch_all_ones(dut):
    """Verify XOR > R1 takes the branch and outputs 0xFF via SW/LW."""
    dut._log.info("Running Test: XOR Greater Than R1 (Expect 0xFF)")
    await reset_dut(dut)

    assert int(dut.uio_out.value) == 0x00
    assert int(dut.uio_oe.value) == 0x00

    prog = encode_program([
        asm_addi(1, 0, 5),      # 0x00: R1 = 5
        asm_addi(2, 0, 10),     # 0x04: R2 = 10
        asm_xor(3, 1, 2),       # 0x08: R3 = 5 ^ 10 = 15
        asm_blt(1, 3, 12),      # 0x0C: if R3 > R1 -> 0x18
        asm_addi(4, 0, 0x0F),   # 0x10: R4 = 0x0F (half 1s)
        asm_jal(0, 8),          # 0x14: -> 0x1C
        asm_addi(4, 0, 0xFF),   # 0x18: R4 = 0xFF (all 1s)
        asm_sw(4, 0, 0x40),     # 0x1C: mem[0x40] = R4
        asm_lw(5, 0, 0x40),     # 0x20: R5 = mem[0x40] (sram_q0 -> uo_out)
        asm_ebreak(),           # 0x24: halt
    ])

    await spi_write_program(dut, prog)
    seen = await spi_exec(dut, cycles=80)

    dut._log.info(f"Observed uo_out: {[hex(x) for x in seen]}")
    assert 0xFF in seen, f"Expected 0xFF on uo_out, got {[hex(x) for x in seen]}"
    assert 0x0F not in seen, f"Did not expect 0x0F on uo_out, got {[hex(x) for x in seen]}"
    assert 0x73 in seen, f"Expected EBREAK byte 0x73 on uo_out, got {[hex(x) for x in seen]}"


@cocotb.test()
async def test_xor_branch_half_ones(dut):
    """Verify XOR <= R1 falls through and outputs 0x0F via SW/LW."""
    dut._log.info("Running Test: XOR Not Greater Than R1 (Expect 0x0F)")
    await reset_dut(dut)

    prog = encode_program([
        asm_addi(1, 0, 10),     # 0x00: R1 = 10
        asm_addi(2, 0, 3),      # 0x04: R2 = 3
        asm_xor(3, 1, 2),       # 0x08: R3 = 10 ^ 3 = 9
        asm_blt(1, 3, 12),      # 0x0C: if R3 > R1 -> 0x18 (not taken)
        asm_addi(4, 0, 0x0F),   # 0x10: R4 = 0x0F (half 1s)
        asm_jal(0, 8),          # 0x14: -> 0x1C
        asm_addi(4, 0, 0xFF),   # 0x18: R4 = 0xFF (skipped)
        asm_sw(4, 0, 0x40),     # 0x1C: mem[0x40] = R4
        asm_lw(5, 0, 0x40),     # 0x20: R5 = mem[0x40] (sram_q0 -> uo_out)
        asm_ebreak(),           # 0x24: halt
    ])

    await spi_write_program(dut, prog)
    seen = await spi_exec(dut, cycles=80)

    dut._log.info(f"Observed uo_out: {[hex(x) for x in seen]}")
    assert 0x0F in seen, f"Expected 0x0F on uo_out, got {[hex(x) for x in seen]}"
    assert 0xFF not in seen, f"Did not expect 0xFF on uo_out, got {[hex(x) for x in seen]}"
    assert 0x73 in seen, f"Expected EBREAK byte 0x73 on uo_out, got {[hex(x) for x in seen]}"


@cocotb.test()
async def test_alu_and_mem_ops(dut):
    """Verify arithmetic, shifts, comparisons, and byte/halfword/word SRAM ops."""
    dut._log.info("Running Test: RV32I ALU and Byte/Halfword Memory Operations")
    await reset_dut(dut)

    prog = encode_program([
        asm_addi(1, 0, 0x10),   # 0x00: R1 = 0x10
        asm_addi(2, 0, 0x03),   # 0x04: R2 = 0x03
        asm_sub(3, 1, 2),       # 0x08: R3 = 0x0D
        asm_sll(3, 3, 2),       # 0x0C: R3 = 0x68
        asm_srl(3, 3, 2),       # 0x10: R3 = 0x0D
        asm_ori(3, 3, 0xA0),    # 0x14: R3 = 0xAD
        asm_andi(3, 3, 0xA5),   # 0x18: R3 = 0xA5
        asm_sb(3, 0, 0x81),     # 0x1C: mem[0x81] = 0xA5
        asm_lbu(4, 0, 0x81),    # 0x20: R4 = 0x000000A5
        asm_lb(5, 0, 0x81),     # 0x24: R5 = 0xFFFFFFA5
        asm_slt(6, 5, 0),       # 0x28: R6 = 1 (-91 < 0)
        asm_sltu(7, 0, 5),      # 0x2C: R7 = 1 (0 < 0xFFFFFFA5)
        asm_add(4, 4, 6),       # 0x30: R4 = 0xA6
        asm_sub(4, 4, 7),       # 0x34: R4 = 0xA5
        asm_sh(4, 0, 0x82),     # 0x38: mem[0x82..0x83] = 0x00A5
        asm_lhu(8, 0, 0x82),    # 0x3C: R8 = 0x000000A5
        asm_sw(8, 0, 0x84),     # 0x40: mem[0x84] = 0x000000A5
        asm_lw(9, 0, 0x84),     # 0x44: R9 = 0x000000A5 -> uo_out = 0xA5
        asm_ebreak(),           # 0x48: halt
    ])

    await spi_write_program(dut, prog)
    seen = await spi_exec(dut, cycles=100)

    dut._log.info(f"Observed uo_out: {[hex(x) for x in seen]}")
    assert 0xA5 in seen, f"Expected 0xA5 on uo_out, got {[hex(x) for x in seen]}"
    assert 0x73 in seen, f"Expected EBREAK byte 0x73 on uo_out, got {[hex(x) for x in seen]}"


@cocotb.test()
async def test_halt_freezes_core(dut):
    """Verify EBREAK enters HALT and keeps outputs stable."""
    dut._log.info("Running Test: EBREAK Halt Behavior")
    await reset_dut(dut)

    prog = encode_program([
        asm_addi(1, 0, 0x5A),   # 0x00: R1 = 0x5A
        asm_ebreak(),           # 0x04: halt
        asm_addi(1, 0, 0xEE),   # 0x08: must never execute
        asm_sw(1, 0, 0x40),     # 0x0C: must never execute
        asm_lw(2, 0, 0x40),     # 0x10: must never execute
    ])

    await spi_write_program(dut, prog)
    await spi_exec(dut, cycles=30)

    val1 = int(dut.uo_out.value)
    await ClockCycles(dut.clk, 40)
    val2 = int(dut.uo_out.value)

    assert val1 == 0x73, f"Expected halted uo_out at EBREAK opcode 0x73, got {val1:#x}"
    assert val1 == val2, f"CPU did not stay halted: uo_out changed from {val1:#x} to {val2:#x}"
    dut._log.info("EBREAK Halt verified successfully.")