# z80 (local copy)

The Z80 CPU core used by the emulator. A copy of
[otabuzzman/z80](https://github.com/otabuzzman/z80) version 0.1.16, a Swift
port by Jürgen Schuck of Marco Cecconi's C# Z80 emulator. Both are under
the MIT licence; see `LICENSE-swift.txt` and `LICENSE.txt`.

Only the `z80` library target is kept (no sample program or tests).

## Changes from 0.1.16

- **RLCA (07) and RRCA (0F) now rotate.** They shifted A and dropped the
  bit moved out, instead of copying it into the other end (bit 0 for
  RLCA, bit 7 for RRCA). The carry flag was already correct. On the
  SDK-85 this broke the 8085 RLC and RRC instructions: the TTY monitor's
  I command stored 11 22 33 as 01 02 03.
- **8085 flags.** This core runs 8085 code, so the flags follow the 8085
  where it differs from a Z80:
  - P is the parity of the result after ADD, ADC, SUB, SBB, CMP, INR
    and DCR (a Z80 sets signed overflow there).
  - INR and DCR leave CY unchanged. INR also set Z wrongly on FF+1 and
    changed CY.
  - DAA keeps a carry that was already set, and always sets S, Z and P
    from its result.
  - DAD changes CY only.
- `Package.swift`: the library only, built with `-O` in Debug as well, so
  the emulated CPU runs at full speed from Xcode.
