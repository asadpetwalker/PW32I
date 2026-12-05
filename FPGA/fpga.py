import time
from ttboard.demoboard import DemoBoard
from ttboard.mode import RPMode

OP_BRANCH = 0x63
OP_LOAD   = 0x03
OP_STORE  = 0x23
OP_IMM    = 0x13
OP_REG    = 0x33
OP_SYSTEM = 0x73

F3_BEQ    = 0x0
F3_BNE    = 0x1
F3_LW     = 0x2
F3_SW     = 0x2
F3_ADDI   = 0x0
F3_ANDI   = 0x7
F3_ADD    = 0x0
F3_XOR    = 0x4

F7_ZERO    = 0x00
F12_EBREAK = 0x001

PIN_CS_N   = 1 << 0
PIN_SCK    = 1 << 1
PIN_MOSI   = 1 << 2
PIN_EN_RUN = 1 << 3


class Pw32iDriver:
    def __init__(self, clk_hz=10):
        self.tt = DemoBoard.get()
        print("Using enabled design:", self.tt.shuttle.enabled)
        self.tt.mode = RPMode.ASIC_RP_CONTROL
        self.tt.uio_oe_pico.value = 0x00
        self.clk_hz = clk_hz
        self.reset_cpu()

    def _tick(self, n=1):
        for _ in range(n):
            self.tt.clock_project_once()

    def reset_cpu(self):
        self.tt.clock_project_stop()
        self.tt.ui_in.value = PIN_CS_N
        self.tt.reset_project(True)
        self._tick(10)
        self.tt.reset_project(False)
        self._tick(4)

    def _spi_begin(self):
        self.tt.clock_project_stop()
        self.tt.ui_in.value = 0x00
        self._tick(4)

    def _spi_end(self):
        self._tick(4)
        self.tt.ui_in.value = PIN_CS_N
        self._tick(4)

    def _spi_xfer_byte(self, tx_byte):
        for bit in range(7, -1, -1):
            mosi = PIN_MOSI if ((tx_byte >> bit) & 1) else 0
            self.tt.ui_in.value = mosi
            self._tick(3)
            self.tt.ui_in.value = mosi | PIN_SCK
            self._tick(4)
            self.tt.ui_in.value = mosi
            self._tick(3)

    def spi_write(self, data_bytes):
        self._spi_begin()
        for b in data_bytes:
            self._spi_xfer_byte(b & 0xFF)
        self._spi_end()

    def spi_exec(self):
        self.tt.ui_in.value = PIN_CS_N | PIN_EN_RUN


def _le32(w):
    return [(w >> 0) & 0xFF, (w >> 8) & 0xFF, (w >> 16) & 0xFF, (w >> 24) & 0xFF]

def insn_r(op, rd, f3, rs1, rs2, f7):
    return _le32(((f7 & 0x7F) << 25) | ((rs2 & 0x1F) << 20) | ((rs1 & 0x1F) << 15) | ((f3 & 0x7) << 12) | ((rd & 0x1F) << 7) | (op & 0x7F))

def insn_i(op, rd, f3, rs1, imm):
    return _le32(((imm & 0xFFF) << 20) | ((rs1 & 0x1F) << 15) | ((f3 & 0x7) << 12) | ((rd & 0x1F) << 7) | (op & 0x7F))

def insn_s(op, f3, rs1, rs2, imm):
    imm12 = imm & 0xFFF
    return _le32((((imm12 >> 5) & 0x7F) << 25) | ((rs2 & 0x1F) << 20) | ((rs1 & 0x1F) << 15) | ((f3 & 0x7) << 12) | ((imm12 & 0x1F) << 7) | (op & 0x7F))

def insn_b(op, f3, rs1, rs2, imm):
    imm13 = imm & 0x1FFF
    return _le32((((imm13 >> 12) & 0x1) << 31) | (((imm13 >> 5) & 0x3F) << 25) | ((rs2 & 0x1F) << 20) | ((rs1 & 0x1F) << 15) | ((f3 & 0x7) << 12) | (((imm13 >> 1) & 0xF) << 8) | (((imm13 >> 11) & 0x1) << 7) | (op & 0x7F))

def ADDI(rd, rs1, imm):  return insn_i(OP_IMM, rd, F3_ADDI, rs1, imm)
def ANDI(rd, rs1, imm):  return insn_i(OP_IMM, rd, F3_ANDI, rs1, imm)
def ADD(rd, rs1, rs2):   return insn_r(OP_REG, rd, F3_ADD,  rs1, rs2, F7_ZERO)
def XOR(rd, rs1, rs2):   return insn_r(OP_REG, rd, F3_XOR,  rs1, rs2, F7_ZERO)
def BEQ(rs1, rs2, imm):  return insn_b(OP_BRANCH, F3_BEQ, rs1, rs2, imm)
def BNE(rs1, rs2, imm):  return insn_b(OP_BRANCH, F3_BNE, rs1, rs2, imm)
def SW(rs2, rs1, imm):   return insn_s(OP_STORE, F3_SW, rs1, rs2, imm)
def LW(rd, rs1, imm):    return insn_i(OP_LOAD, rd, F3_LW, rs1, imm)
def EBREAK():            return insn_i(OP_SYSTEM, 0, 0, 0, F12_EBREAK)


prog = []
listing = []

def emit(bytes_list, text):
    addr = len(prog)
    prog.extend(bytes_list)
    listing.append((addr, bytes_list, text))

emit(ADDI(2, 0, 0x03), "ADDI x2, x0, 0x03    ; loop counter = 3")
emit(ADDI(3, 0, 0x5A), "ADDI x3, x0, 0x5A    ; mask = 0x5A")

loop_addr = len(prog)
emit(ADD(4, 4, 2),     "ADD  x4, x4, x2      ; acc += counter")
emit(XOR(4, 4, 3),     "XOR  x4, x4, x3      ; acc ^= 0x5A")
emit(SW(4, 0, 0x3C),   "SW   x4, 0x3C(x0)    ; write acc to SRAM")
emit(LW(5, 0, 0x3C),   "LW   x5, 0x3C(x0)    ; show acc on uo_out LEDs")
emit(ADDI(2, 2, -1),   "ADDI x2, x2, -1      ; counter -= 1")
emit(BNE(2, 0, loop_addr - len(prog)), f"BNE  x2, x0, 0x{loop_addr:02X}    ; loop back if counter != 0")

emit(BEQ(2, 0, 8),     f"BEQ  x2, x0, 0x{len(prog) + 8:02X}    ; counter==0, skip trap")
emit(ADDI(4, 0, 0xEE), "ADDI x4, x0, 0xEE    ; TRAP (skipped if BEQ works!)")

emit(ANDI(4, 4, 0x0F), "ANDI x4, x4, 0x0F    ; acc &= 0x0F")
emit(ADD(4, 4, 3),     "ADD  x4, x4, x3      ; acc += 0x5A")
emit(SW(4, 0, 0x3C),   "SW   x4, 0x3C(x0)    ; write final result to SRAM")
emit(LW(5, 0, 0x3C),   "LW   x5, 0x3C(x0)    ; show final result on uo_out LEDs")
emit(EBREAK(),         "EBREAK               ; halt CPU")

print(f"\n=== XOR + BRANCH + ALU PROGRAM IN SRAM ({len(prog)} bytes) ===")
for addr, b, text in listing:
    print(f"  0x{addr:02X}: {b[0]:02X} {b[1]:02X} {b[2]:02X} {b[3]:02X}   {text}")

notes = {
    0x59: "Loop #1: (0x00 + 3) ^ 0x5A = 0x59  -> BNE loops",
    0x01: "Loop #2: (0x59 + 2) ^ 0x5A = 0x01  -> BNE loops",
    0x58: "Loop #3: (0x01 + 1) ^ 0x5A = 0x58  -> x2=0, BEQ skips trap",
    0x62: "Final:   (0x58 & 0x0F) + 0x5A = 0x62 -> EBREAK",
    0x73: "Halt:    EBREAK fetched -> CPU halted",
    0xEE: "ERROR: BEQ failed to skip trap!",
}

# ---- Upload & Execute @ 10 Hz ----
cpu = Pw32iDriver(clk_hz=10)
print("\nUploading over SPI & running CPU at 10 Hz...")
cpu.spi_write(prog)
cpu.spi_exec()

t0 = time.ticks_ms()
cpu.tt.clock_project_PWM(cpu.clk_hz)

print("\n  Time   | LEDs (uo_out) | Hex  | Dec | What the CPU just executed")
print("  -------+---------------+------+-----+------------------------------------------------------------")

seen = []
last_val = -1
saw_final = False
max_ms = int((140 / cpu.clk_hz) * 1000) + 4000
while time.ticks_diff(time.ticks_ms(), t0) < max_ms:
    val = int(cpu.tt.uo_out.value)
    if val != last_val:
        if val in notes:
            elapsed = time.ticks_diff(time.ticks_ms(), t0) / 1000.0
            print(f"  {elapsed:5.1f}s | {val:08b}      | 0x{val:02X} | {val:3d} | {notes[val]}")
            seen.append(val)
            if val == 0x62:
                saw_final = True
            elif val == 0x73 and saw_final:
                time.sleep_ms(500)
                break
        last_val = val
    time.sleep_ms(20)

cpu.tt.clock_project_stop()
final_val = int(cpu.tt.uo_out.value)
print(f"\nDone! Final uo_out = 0x{final_val:02X} ({final_val}), seen outputs = {[hex(x) for x in seen]}")
assert seen == [0x59, 0x01, 0x58, 0x62, 0x73], f"Unexpected sequence: {[hex(x) for x in seen]}"
assert final_val == 0x73