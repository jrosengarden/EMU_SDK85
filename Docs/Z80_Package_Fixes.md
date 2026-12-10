# Z80 Package: Bugs Found and Fixed

The emulator's CPU core is the `z80` Swift package by Jürgen Schuck
(github.com/otabuzzman/z80, MIT licence), a port of Marco Cecconi's C#
Z80 emulator (MIT licence). The original SDK85 app runs the SDK-85's 8085
code on this Z80 core, with the monitor ROM patched where the two CPUs
differ.

Testing found bugs in version 0.1.16. Some are plain Z80 errors; others
are places where the core follows the Z80 but the program being run is
8085 code and expects the 8085.

## Why there is a local copy

A package fetched from GitHub cannot be changed in place, so the project
now uses a **local copy**:

- `Packages/z80/` in this repository, added to the Xcode project as a
  local package (Package Dependencies shows it as Local) in place of the
  remote GitHub package.
- Copied from version 0.1.16. Only the `z80` library target is kept (no
  sample program or tests). Both MIT licence files are kept.
- `Packages/z80/README.md` lists every change made to it.
- `Package.swift` builds the library with `-O` in Debug as well. A local
  package is otherwise built without optimisation in Debug, which would
  slow the emulated CPU.

All fixes are in `Packages/z80/Sources/z80/Z80.swift`.

## How the bugs were found

1. Using the TTY monitor's I command to store 11 22 33 at 2010, a dump
   with D showed 01 02 03. The monitor code was correct (it builds the
   upper half of each byte with four RRC instructions), which pointed to
   the CPU core.
2. A new sample program, `EMU_SDK85/Resources/cputest.asm`, checks 44
   8085 instructions on the emulated board and shows PASS or the number
   of the first failing test. It was run headless against the real
   monitor ROM: the original package fails, the fixed copy passes all 44.

## The bugs and the fixes

### 1. RLC and RRC did not rotate (Z80 RLCA, RRCA; opcodes 07, 0F)

- **Bug:** the core shifted A left or right and set CY from the bit moved
  out, but never copied that bit into the other end. RLC of 81 gave 02
  instead of 03; four RRCs of 01 gave 00 instead of 10.
- **Effect:** any program using RLC or RRC got wrong results. The TTY
  monitor's I command stored only the low digit of each byte.
- **Fix:** RLC: `a = (a << 1) | c`. RRC: `a = (a >> 1) | (c << 7)`.
- This is a Z80 bug as well: RLCA and RRCA must rotate on a Z80 too.

### 2. INR changed the carry and missed zero (INC r, INC M)

- **Bug:** INR cleared CY, or set it when incrementing FF. It also tested
  the 16-bit sum for zero, so INR of FF gave 00 with Z clear.
- **Effect:** loops counting up through FF, and any code relying on CY
  across an INR, misbehaved.
- **Fix:** CY is left unchanged; Z, S, AC and P come from the 8-bit
  result.
- Also a Z80 bug: INC must not change C on a Z80 either.

### 3. DCR cleared the carry (DEC r, DEC M)

- **Bug:** DCR cleared CY.
- **Fix:** CY is left unchanged.
- Also a Z80 bug.

### 4. The P flag after arithmetic was overflow, not parity

- **Bug:** after ADD, ADC, SUB, SBB, CMP (and their immediate forms),
  INR and DCR, the core set the P/V flag to signed overflow, as a Z80
  does. On an 8085 that flag is always parity: set when the result has
  an even number of 1 bits.
- **Effect:** JPE, JPO, CPE, CPO, RPE and RPO went the wrong way after
  arithmetic. The logic instructions (ANA, ORA, XRA) already used parity.
- **Fix:** P is the parity of the result for all of these.
- An 8085 difference, not a Z80 bug.

### 5. DAA lost a carry that was already set

- **Bug:** DAA added 06 and 60 with the ordinary add routine, which
  recomputed CY. When CY was already set and the adjustment itself did not
  carry, CY was cleared. Example: 90 + 90 = 20 with CY; DAA must give 80
  with CY still set. Also, when no adjustment was needed, S, Z and P were
  not updated.
- **Fix:** a carry set before DAA stays set; S, Z and P always describe
  the adjusted result.
- The core's DAA ignores the Z80's subtract flag, so it always adjusts as
  after an addition. That is correct for the 8085 and was kept.

### 6. DAD changed the AC flag

- **Bug:** DAD (Z80 ADD HL) also set or cleared the half-carry (AC) flag.
- **Fix:** DAD changes CY only, as on the 8085.
- An 8085 difference (a Z80 changes H here).

## What was not changed

- **AC after subtraction** (SUB, SBB, CMP, DCR) still follows the Z80's
  half-borrow rule. The 8085's exact AC behaviour here is not clearly
  documented, so cputest.asm does not check it.
- **CMC and STC** may change AC as a Z80 does; the 8085 leaves AC alone.
  Rarely matters: AC is only used by DAA.
- **8085-only instructions** (RIM, SIM and the undocumented opcodes) are
  still executed as the Z80 instructions with the same codes. The monitor
  ROM was patched to avoid RIM and SIM.
- **RST 6.5** still does not exist.

## Checking after any change to the core

Build and run cputest headless (swiftc, no Xcode), or on the board:
assemble `cputest.asm` in the Project Navigator, Send to Emulator, then
GO 3000 EXEC. The display must show **PASS 2C**.
