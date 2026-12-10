; ------------------------------------------------------------
; CPUTEST - 8085 instruction execution test
;
; Runs a series of small tests, each checking that an instruction
; gives the result (and the flags) a real 8085 gives.
;
; To run: assemble, Send to Emulator, then on the keypad press
;         GO, 3000, EXEC
;
; Result on the display:
;   PASS  nn   every test passed (nn = number of tests, in hex)
;   Err   nn   test nn failed. ACTUAL holds the value it found:
;              look up the address of ACTUAL in the listing and
;              examine it with SUBST MEM.
; Press RESET to return to the monitor.
;
; How each test works: CALL TEST, followed by the test number in a
; DB, records which test is running. The test then does its work
; and compares the result with CPI; any mismatch jumps to FAIL.
;
; Flags: FLAGS returns the flag byte (S Z - AC - P - CY) in A,
; with the unused bits masked off. Tests that check flags compare
; that byte. Where an 8085 detail is not well defined (the AC flag
; after a subtraction), the test masks AC off as well.
; ------------------------------------------------------------

        ORG 3000H

HXDSP   EQU 0297H       ; monitor: DE -> 4 display digits, HL = buffer
OUTPT   EQU 02E2H       ; monitor: A=0 address field, A=1 data field

; Flag bits in the 8085 flag byte
FS      EQU 80H         ; sign
FZ      EQU 40H         ; zero
FAC     EQU 10H         ; auxiliary carry
FP      EQU 04H         ; parity (1 = even number of 1 bits)
FCY     EQU 01H         ; carry
NOAC    EQU 0C5H        ; mask: S Z P CY (AC ignored)

START:  LXI  SP,STACK   ; our own stack
        LXI  H,0
        DAD  SP
        SHLD SAVSP      ; to check at the end that SP is back here
        XRA  A
        STA  STATUS     ; 00 = running

; ---------- data transfer ----------

        CALL TEST       ; MVI and MOV through every register
        DB   01H
        MVI  B,5AH
        MOV  C,B
        MOV  D,C
        MOV  E,D
        MOV  H,E
        MOV  L,H
        MOV  A,L
        CPI  5AH
        JNZ  FAIL

        CALL TEST       ; LXI loads a register pair, high byte first
        DB   02H
        LXI  B,1234H
        MOV  A,B
        CPI  12H
        JNZ  FAIL
        MOV  A,C
        CPI  34H
        JNZ  FAIL

        CALL TEST       ; STA then LDA
        DB   03H
        MVI  A,0A5H
        STA  SCR
        XRA  A
        LDA  SCR
        CPI  0A5H
        JNZ  FAIL

        CALL TEST       ; SHLD stores L first (low byte at the lower address)
        DB   04H
        LXI  H,0BEEFH
        SHLD SCR
        LDA  SCR
        CPI  0EFH
        JNZ  FAIL
        LXI  H,0
        LHLD SCR
        MOV  A,H
        CPI  0BEH
        JNZ  FAIL

        CALL TEST       ; STAX and LDAX through BC and DE
        DB   05H
        LXI  B,SCR
        LXI  D,SCR+1
        MVI  A,11H
        STAX B
        MVI  A,22H
        STAX D
        LDAX B
        CPI  11H
        JNZ  FAIL
        LDAX D
        CPI  22H
        JNZ  FAIL

        CALL TEST       ; MVI M and MOV r,M through HL
        DB   06H
        LXI  H,SCR
        MVI  M,3CH
        MOV  A,M
        CPI  3CH
        JNZ  FAIL

        CALL TEST       ; XCHG swaps DE and HL
        DB   07H
        LXI  D,1111H
        LXI  H,2222H
        XCHG
        MOV  A,D
        CPI  22H
        JNZ  FAIL
        MOV  A,H
        CPI  11H
        JNZ  FAIL

        CALL TEST       ; PUSH B then POP D copies BC into DE
        DB   08H
        LXI  B,1234H
        PUSH B
        POP  D
        MOV  A,E
        CPI  34H
        JNZ  FAIL

        CALL TEST       ; XTHL swaps HL with the top of the stack
        DB   09H
        LXI  H,5555H
        LXI  B,0AAAAH
        PUSH B
        XTHL
        POP  B
        MOV  A,H
        CPI  0AAH
        JNZ  FAIL
        MOV  A,B
        CPI  55H
        JNZ  FAIL

        CALL TEST       ; SPHL moves HL into SP
        DB   0AH
        LXI  H,STACK2
        SPHL
        LXI  H,0
        DAD  SP         ; HL = SP
        LXI  SP,STACK   ; back to the main stack (empty here)
        MOV  A,L
        CPI  STACK2 AND 0FFH
        JNZ  FAIL

; ---------- arithmetic and flags ----------
; On an 8085 the P flag after arithmetic is PARITY of the result.
; (A Z80 sets the same bit to signed overflow instead.)

        CALL TEST       ; ADD: 11+22 = 33, even parity
        DB   0BH
        MVI  A,11H
        MVI  B,22H
        ADD  B
        MOV  C,A
        CALL FLAGS
        CPI  FP
        JNZ  FAIL
        MOV  A,C
        CPI  33H
        JNZ  FAIL

        CALL TEST       ; ADI: FF+01 = 00 with carry, zero, AC
        DB   0CH
        MVI  A,0FFH
        ADI  01H
        CALL FLAGS
        CPI  FZ+FAC+FP+FCY
        JNZ  FAIL

        CALL TEST       ; ADI: 08+78 = 80, sign set, odd parity
        DB   0DH
        MVI  A,08H
        ADI  78H
        CALL FLAGS
        CPI  FS+FAC
        JNZ  FAIL

        CALL TEST       ; ACI adds the carry too: 10+20+1 = 31
        DB   0EH
        STC
        MVI  A,10H
        ACI  20H
        MOV  C,A
        CALL FLAGS
        CPI  0
        JNZ  FAIL
        MOV  A,C
        CPI  31H
        JNZ  FAIL

        CALL TEST       ; SUI: 50-20 = 30, no borrow
        DB   0FH
        MVI  A,50H
        SUI  20H
        MOV  C,A
        CALL FLAGS
        ANI  NOAC
        CPI  FP
        JNZ  FAIL
        MOV  A,C
        CPI  30H
        JNZ  FAIL

        CALL TEST       ; SUI: 10-20 = F0 with borrow (CY set)
        DB   10H
        MVI  A,10H
        SUI  20H
        CALL FLAGS
        ANI  NOAC
        CPI  FS+FP+FCY
        JNZ  FAIL

        CALL TEST       ; SBI subtracts the carry too: 10-05-1 = 0A
        DB   11H
        STC
        MVI  A,10H
        SBI  05H
        MOV  C,A
        CALL FLAGS
        ANI  NOAC
        CPI  FP
        JNZ  FAIL
        MOV  A,C
        CPI  0AH
        JNZ  FAIL

        CALL TEST       ; CPI equal: Z set, A unchanged
        DB   12H
        MVI  A,42H
        CPI  42H
        MOV  C,A
        CALL FLAGS
        ANI  NOAC
        CPI  FZ+FP
        JNZ  FAIL
        MOV  A,C
        CPI  42H
        JNZ  FAIL

        CALL TEST       ; CMP less: 10 compared with 20 sets CY
        DB   13H
        MVI  A,10H
        MVI  B,20H
        CMP  B
        CALL FLAGS
        ANI  NOAC
        CPI  FS+FP+FCY
        JNZ  FAIL

        CALL TEST       ; INR: FF+1 = 00, and CY is left alone
        DB   14H
        STC
        MVI  B,0FFH
        INR  B
        CALL FLAGS
        CPI  FZ+FAC+FP+FCY
        JNZ  FAIL

        CALL TEST       ; DCR: CY left alone (set)
        DB   15H
        STC
        MVI  C,05H
        DCR  C
        JNC  FAIL

        CALL TEST       ; DCR: 01-1 = 00, CY left alone (clear)
        DB   16H
        STC
        CMC
        MVI  C,01H
        DCR  C
        CALL FLAGS
        ANI  NOAC
        CPI  FZ+FP
        JNZ  FAIL

        CALL TEST       ; INR M: 7F+1 = 80 in memory
        DB   17H
        XRA  A          ; clears CY
        LXI  H,SCR
        MVI  M,7FH
        INR  M
        CALL FLAGS
        ANI  NOAC
        CPI  FS
        JNZ  FAIL
        MOV  A,M
        CPI  80H
        JNZ  FAIL

        CALL TEST       ; INX and DCX carry across the byte, flags untouched
        DB   18H
        XRA  A          ; Z set
        LXI  B,00FFH
        INX  B
        JNZ  FAIL       ; INX must not change Z
        MOV  A,B
        CPI  01H
        JNZ  FAIL
        LXI  D,0
        DCX  D
        MOV  A,D
        CPI  0FFH
        JNZ  FAIL

        CALL TEST       ; DAD: FFFF+0002 = 0001 with carry
        DB   19H
        LXI  H,0FFFFH
        LXI  B,0002H
        DAD  B
        JNC  FAIL
        MOV  A,L
        CPI  01H
        JNZ  FAIL

; ---------- logic ----------
; ANA clears CY and sets AC on an 8085. ORA and XRA clear both.

        CALL TEST       ; ANI: F0 AND 3C = 30
        DB   1AH
        STC
        MVI  A,0F0H
        ANI  3CH
        MOV  C,A
        CALL FLAGS
        CPI  FAC+FP
        JNZ  FAIL
        MOV  A,C
        CPI  30H
        JNZ  FAIL

        CALL TEST       ; ORI: F0 OR 0F = FF
        DB   1BH
        STC
        MVI  A,0F0H
        ORI  0FH
        CALL FLAGS
        CPI  FS+FP
        JNZ  FAIL

        CALL TEST       ; XRI: AA XOR AA = 00
        DB   1CH
        MVI  A,0AAH
        XRI  0AAH
        CALL FLAGS
        CPI  FZ+FP
        JNZ  FAIL

        CALL TEST       ; CMA inverts A and changes no flags
        DB   1DH
        STC
        MVI  A,55H
        CMA
        JNC  FAIL
        CPI  0AAH
        JNZ  FAIL

        CALL TEST       ; STC sets CY, CMC inverts it
        DB   1EH
        STC
        JNC  FAIL
        CMC
        JC   FAIL

; ---------- rotates ----------
; RLC and RRC rotate the bit that falls out into the other end
; and into CY. RAL and RAR rotate through CY.

        CALL TEST       ; RLC: 81 -> 03, CY set
        DB   1FH
        MVI  A,81H
        RLC
        JNC  FAIL
        CPI  03H
        JNZ  FAIL

        CALL TEST       ; RRC four times swaps the halves: 01 -> 10
        DB   20H
        MVI  A,01H
        RRC
        RRC
        RRC
        RRC
        CPI  10H
        JNZ  FAIL

        CALL TEST       ; RAL: 80 with CY clear -> 00, CY set
        DB   21H
        XRA  A
        MVI  A,80H
        RAL
        JNC  FAIL
        CPI  00H
        JNZ  FAIL

        CALL TEST       ; RAR: 02 with CY set -> 81, CY clear
        DB   22H
        STC
        MVI  A,02H
        RAR
        JC   FAIL
        CPI  81H
        JNZ  FAIL

; ---------- decimal adjust ----------
; DAA corrects a sum of two BCD numbers. On an 8085 it always
; adjusts as if after an addition.

        CALL TEST       ; 15+27 = 3C, DAA -> 42
        DB   23H
        MVI  A,15H
        ADI  27H
        DAA
        JC   FAIL
        CPI  42H
        JNZ  FAIL

        CALL TEST       ; 99+01 = 9A, DAA -> 00 with carry
        DB   24H
        MVI  A,99H
        ADI  01H
        DAA
        JNC  FAIL
        CPI  00H
        JNZ  FAIL

        CALL TEST       ; 90+90 = 20 with carry, DAA -> 80, carry kept
        DB   25H
        MVI  A,90H
        ADI  90H
        DAA
        JNC  FAIL
        CPI  80H
        JNZ  FAIL

        CALL TEST       ; after a subtraction DAA still adds: 0F -> 15
        DB   26H
        MVI  A,10H
        SUI  01H
        DAA
        CPI  15H
        JNZ  FAIL

; ---------- jumps, calls and returns ----------

        CALL TEST       ; JPE and JPO follow parity after logic
        DB   27H
        MVI  A,03H
        ORA  A          ; two 1 bits: even
        JPO  FAIL
        MVI  A,01H
        ORA  A          ; one 1 bit: odd
        JPE  FAIL

        CALL TEST       ; JPE and JPO follow parity after arithmetic too
        DB   28H
        MVI  A,11H
        ADI  22H        ; 33: four 1 bits, even
        JPO  FAIL

        CALL TEST       ; JM and JP follow the sign
        DB   29H
        MVI  A,80H
        ORA  A
        JP   FAIL
        MVI  A,7FH
        ORA  A
        JM   FAIL

        CALL TEST       ; CALL and RET, conditional calls and returns
        DB   2AH
        MVI  B,0
        CALL SETB       ; B = 1
        MOV  A,B
        CPI  01H
        JNZ  FAIL
        XRA  A          ; Z set
        CNZ  FAIL       ; must not call
        CZ   SETB       ; must call: B = 2
        MOV  A,B
        CPI  02H
        JNZ  FAIL
        MVI  A,01H
        ORA  A          ; Z clear: RZ must not return
        CALL RETZ
        CPI  77H
        JNZ  FAIL
        XRA  A          ; Z set: RZ returns at once, A stays 00
        CALL RETZ
        CPI  00H
        JNZ  FAIL

        CALL TEST       ; PCHL jumps to the address in HL
        DB   2BH
        LXI  H,PCOK
        PCHL
        JMP  FAIL
PCOK:

        CALL TEST       ; every PUSH and CALL was matched: SP is back
        DB   2CH
        LXI  H,0
        DAD  SP
        XCHG
        LHLD SAVSP
        MOV  A,L
        CMP  E
        JNZ  FAIL
        MOV  A,H
        CMP  D
        JNZ  FAIL

; ---------- all tests passed ----------

PASS:   MVI  A,01H
        STA  STATUS     ; 01 = passed
        LXI  H,PASSTX   ; "PASS" in the address field
        JMP  SHOW

; ---------- a test failed ----------

FAIL:   STA  ACTUAL     ; the value the failing check found
        MVI  A,0FFH
        STA  STATUS     ; FF = failed
        LXI  SP,STACK   ; the stack may be anywhere after a failure
        LXI  H,ERRTX    ; "Err" in the address field

SHOW:   XRA  A          ; address field
        MVI  B,0        ; no dot
        CALL OUTPT
        LDA  TNUM       ; test number in the data field
        MOV  D,A
        CALL HXDSP
        MVI  A,01H      ; data field
        MVI  B,0
        CALL OUTPT
DONE:   JMP  DONE       ; stop here; press RESET

; ---------- subroutines ----------

; TEST: called with the test number in the DB that follows the
; CALL. Stores it in TNUM and returns past it. XTHL swaps HL with
; the return address on the stack, so HL is preserved.
TEST:   XTHL            ; HL = return address = address of the DB
        MOV  A,M
        STA  TNUM
        INX  H          ; return just after the DB
        XTHL            ; restore HL, put back the new return address
        RET

; FLAGS: returns the flag byte in A (S Z AC P CY only). Keeps BC,
; DE and HL. PUSH PSW puts A and the flags on the stack; XTHL then
; brings them into H (A) and L (flags).
FLAGS:  PUSH PSW
        XTHL
        MOV  A,L
        POP  H
        ANI  FS+FZ+FAC+FP+FCY
        RET

SETB:   INR  B
        RET

RETZ:   RZ              ; return at once if Z is set
        MVI  A,77H
        RET

; ---------- display text (monitor display codes) ----------

PASSTX: DB   12H,0AH,05H,05H    ; P A S S
ERRTX:  DB   0EH,14H,14H,15H    ; E r r blank

; ---------- variables ----------

STATUS: DB   0          ; 00 running, 01 passed, FF failed
TNUM:   DB   0          ; number of the test running (or failed)
ACTUAL: DB   0          ; value found by the failing check
SAVSP:  DB   0,0
SCR:    DB   0,0,0,0    ; scratch memory for the tests

        ORG  3400H
STACK2:                 ; SPHL test target (nothing is pushed here)
        ORG  3800H
STACK:                  ; main stack grows down from here

        END  START
