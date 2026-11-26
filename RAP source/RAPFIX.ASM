;*****************************************************************
;
;  RAP - JOLT Resident Assembler Program, 1.75K bytes
;  Super Jolt CP110 ROM version, $C900-$CFFF
;
;  *** BUG FIXED VERSION, NOT THE ORIGINAL ROM ***
;  See 'Fixes' below; the original is RAP.ASM.
;
;  Disassembled and commented from the ROM image (Super Jolt
;  mask ROM $C000-$CFFF: Tiny BASIC ends at $C8FF, RAP starts
;  at $C900). Labels and comments are not original.
;
;  Start: G C900 from DEMON. Page 0 must hold JMP RDT / JMP WRT
;  at $0000/$0003 (Super Jolt manual, section 5); RAP itself
;  calls the DEMON routines directly.
;
;  One-pass assembler. Source is read from the console (keyboard
;  or paper tape reader), the object code goes straight into RAM
;  at the .ORG address, the listing goes to the console.
;
;  Listing trick: before reading a line RAP prints 16 columns
;  (blanks, error flag, blank) and a LF only. The terminal echo
;  prints the source from column 16 on; after the CR RAP prints
;  address and object code in columns 0-15 of the same line.
;  At most three object bytes are printed per line.
;
;  Error flags: M multiply defined, S operand size / syntax,
;  O improper operand (addressing mode), U unknown opcode,
;  R branch out of range.
;
;  Line buffer: the stack page. S is reset to $FF for each line,
;  the characters are pushed with PHA and read back with
;  LDA (LINPTR),Y / DEC LINPTR from $01FF downward.
;
;  Symbol table: from the top of RAM downward, sorted, prefix
;  compressed. Each name byte holds a 6 bit character (ASCII
;  AND $3F) plus two flags:
;    bit 7  branch point, a later entry may back up to here
;    bit 6  first byte of an entry: back up to the last branch
;           point and replace the name from there
;  A name is followed by a type byte with bits 7 and 6 set:
;    $EE hi lo            defined symbol, value
;    $EF hi lo ... 0 0    undefined symbol, list of addresses
;                         that refer to it, ended by 0,0
;  The table ends with $7F ($3F while still empty), $FF,$FF.
;  The mnemonic table OPTAB uses the same format with a type
;  byte $C0+class and a one byte base opcode.
;
;  Forward references: the operand address is added to the list
;  of the undefined symbol, the object gets a placeholder byte
;  (0 = branch, 1 = byte, 2 = word). When the label is defined
;  the list is worked off and the object code is patched.
;
;  Fixes against the Super Jolt ROM (all in this file, marked FIX):
;  1 .RES adds the low bytes first (the carry was lost, a .RES
;    across a page gave a PC $100 too low).
;  2 Memory full test: stops when less than $17 bytes are free
;    (was inverted: stopped 256 bytes early, missed the last $17).
;  3 LABEL = value: forward references to LABEL get the value
;    (were patched with the address of the equate line). An
;    equate without a label or with 'M' is ignored (overwrote
;    the previous label).
;  4 Branches to a number work (target came from the last
;    symbol looked up).
;  5 LDA/STA/... zp,Y with a zero page value use abs,Y (gave 'O'
;    and a zp,X opcode); LDX/STX keep zp,Y.
;  6 #value > 255 gives 'S' (high byte dropped silently).
;  7 .END with an empty symbol table prints nothing (garbage).
;  8 A label alone on a line: no more '00 U' and stray character.
;  Room for this came from dead code and patch space; OPTAB
;  moved to the end of the ROM ($CF07-$CFFF, searched from $D000).
;  Still as in the original: the operand of = must be defined
;  before (an undefined symbol there corrupts the table), forward
;  referenced zero page labels assemble as absolute.
;
;  Build: ptasm -65 RAP.ASM RAP.HEX  (or tasm -65 -b RAP.ASM RAP.BIN)
;
;*****************************************************************
;
; DEMON (TIM 6530-004) entry points and I/O used by RAP.
; Names as in the official TIM source (MP0-MP3 = $7000-$73FF);
; addresses checked against tim.asm assembled at $7000.
;
MPB     .EQU    $6E02        ;6530 port B: serial I/O; bit 2 GOTDAT,
                             ;used by RAP as reader on/off control
ZTMP    .EQU    $70D9        ;clear TMP0,X/TMP0+1,X
CADD    .EQU    $727C        ;add A to TMP4/TMP4+1 (checksum add)
CRLF    .EQU    $728A        ;CR, LF and CR delay
CRLFX   .EQU    CRLF+4       ;no TIM label: the JSR WRTWO in CRLF,
                             ;write X, then A, then CR delay
WROA    .EQU    $729A        ;write TMP0+1/TMP0 as 4 hex digits
WROB    .EQU    $72B1        ;write A as 2 hex digits
WRT     .EQU    $72C6        ;write character in A (also WROC)
RDT     .EQU    $72E9        ;read character into A (also RDOC)
SPAC2   .EQU    $7374        ;write 2 spaces
SPACE   .EQU    $7377        ;write a space
INCTMP  .EQU    $7397        ;increment TMP0/TMP0+1 (sets WRAP $E4
                             ;on wrap around $FFFF, RAP's MARK)
MEMSIZ  .EQU    $C8E2        ;size RAM, in the Tiny BASIC half
;
; TIM page zero cells that RAP shares with the DEMON routines
;
TMP0    .EQU    $EE          ;WROA prints it, INCTMP increments it
TMP4    .EQU    $F2          ;CADD adds to it
;
; RAP page zero. RAP also uses $F0-$FF, where TIM keeps TMP2,
; TMP6 and the saved registers (PCL $F6 ... TMPC2 $FF); a BRK
; back to DEMON saves the registers again.
;
RAMPTR  .EQU    $D0          ;pointer for MEMSIZ (lo)
SYMTOP  .EQU    $D1          ;page above RAM = top of symbols
TEMP    .EQU    $DD          ;scratch
TYPSAV  .EQU    $DE          ;type byte while skipping an entry
LABPTR  .EQU    $DF          ;value of label on this line (DF/E0)
ERRFLG  .EQU    $E1          ;error flag for listing (' ' = none)
BYTCNT  .EQU    $E2          ;object bytes still to list
MARK    .EQU    $E4          ;flag bits for a table insert
CLASS   .EQU    $E5          ;opcode class, JMP (CLASS) vector lo
OPCODE  .EQU    $E6          ;opcode being built, vector hi
FWDREF  .EQU    $ED          ;<>0: operand was a forward ref
PCL     .EQU    TMP0         ;location counter lo
PCH     .EQU    TMP0+1       ;location counter hi
NAMPTR  .EQU    $F0          ;name buffer pointer $01xx (F0/F1)
VALL    .EQU    TMP4         ;operand value lo
VALH    .EQU    TMP4+1       ;operand value hi, base opcode
SAVPTR  .EQU    $F4          ;saved table pointer (F4/F5)
TBLPTR  .EQU    $F6          ;table pointer (F6/F7)
STKSAV  .EQU    $F8          ;saved S during lookup, counter
DEPTH   .EQU    $F9          ;depth of table byte in lookup
FLAGS   .EQU    $FA          ;flags for a new entry
CHR6    .EQU    $FB          ;current name character, 6 bit
XSAV    .EQU    $FC          ;saved X, ref pointer lo (FC/FD)
CHAR    .EQU    $FD          ;last character read from line
LINPTR  .EQU    $FE          ;line pointer $01xx (FE/FF)

        .ORG    $C900

; --------------------------------------------------------------
;  RAP  cold start
;  MEMSIZ ($C8E2, in the Tiny BASIC part of the ROM) writes A to
;  $xx00 of each page from $0200 up until the read back fails,
;  leaves SYMTOP = last RAM page, stores $3F in its last byte and
;  returns Y = $FF. ($C8F9 is a second entry that starts the
;  test at $1000; nothing calls it.)
; --------------------------------------------------------------
RAP     JSR     CRLF
        JSR     ZTMP         ;X = 0 after CRLF: PC = 0
        STX     NAMPTR       ;name buffer lo
        LDA     #$20
        CLD
        STA     ERRFLG       ;no error
        INX                  ;X = 1
        STX     LINPTR+1     ;line pointer hi: page 1
        STX     NAMPTR+1     ;name buffer hi: page 1
        JSR     MEMSIZ       ;size RAM, Y = $FF
        LDA     #$FF         ;empty symbol table:
        DEY                  ;$3F (end), $FF, $FF
        STA     (RAMPTR),Y
        DEY
        STA     (RAMPTR),Y
        INC     SYMTOP       ;SYMTOP = page above RAM

; --------------------------------------------------------------
;  NEWLIN  start a new listing line: 14 blanks, then SPACES
;  SPACES  X blanks, error flag, blank, LF (no CR), then LINEND
; --------------------------------------------------------------
NEWLIN  LDX     #$0E
SPACES  JSR     SPACE
        DEX
        BNE     SPACES
        LDA     ERRFLG       ;error flag
        JSR     WRT
        JSR     SPACE
        LDA     #$0A         ;LF only
        JMP     LINEND       ;check memory, read line

; --------------------------------------------------------------
;  XOFF    send DC3 and toggle the reader control bit
;  RDRCTL  send A (DC1/DC3) and toggle the reader control bit
; --------------------------------------------------------------
XOFF    LDA     #$13         ;DC3
RDRCTL  JSR     WRT
        LDA     MPB
        EOR     #$04         ;toggle bit 2 (GOTDAT)
        STA     MPB
        RTS

; --------------------------------------------------------------
;  SKPSYM  (part of LOOKUP) skip the value of a symbol entry:
;  two value bytes, and the reference list if type bit 0 is set
; --------------------------------------------------------------
SKPSYM  LDA     (TBLPTR),Y   ;type byte
        STA     TYPSAV
        JSR     DECPTR       ;skip value hi
        JSR     DECPTR       ;skip value lo
        LDA     TYPSAV
        JSR     SKPREF       ;skip references
        JMP     LOOKS1       ;fetch next entry

; --------------------------------------------------------------
;  DOLINE  assemble the line in the buffer
;  PSDON2  end of a pseudo op line: blank, pad, next line
; --------------------------------------------------------------
DOLINE  LDA     #$03         ;max 3 object bytes listed
        STA     BYTCNT
        BNE     DOLIN1       ;always
PSDON2  JSR     SPACE
        JMP     PADLIN
DOLIN1  LDA     #$00         ;FIX 3: no label yet
        STA     LABPTR+1
        JSR     GETCH        ;first character
        BEQ     OPFLD        ;blank: no label
        JSR     ISEOL        ;';' or CR?
LABEOL  BEQ     ENDLIN       ;yes: comment/empty line
        JSR     SYMLUK       ;label: find/insert it
        CMP     #$0F         ;new (undefined)?
        BEQ     DEFLAB
        LDA     #$4D         ;no: 'M' multiply defined
        STA     ERRFLG
        BNE     MLAB         ;always, the label is ignored

;  DEFLAB  remember the label entry for '='. FIX 3: unless the
;  opcode is '=', define it now (DEFRES: type $EF -> $EE, patch
;  all forward references, value = PC); for '=' PSEQU does it
;  with the value. Continues in OPFLD after its SKIPSP.
;  MLAB    (also for 'M') FIX 8: a label alone on a line ends
;  with CR, which NXTNAM has already read: do not read on
;  (gave '00 U' and a stray character).
DEFLAB  LDA     TBLPTR       ;LABPTR -> entry
        STA     LABPTR
        LDA     TBLPTR+1
        STA     LABPTR+1
MLAB    LDA     CHAR         ;FIX 8: name ended by CR?
        CMP     #$0D         ;(then Z=1, A=CR: end of
        BEQ     DEFLB0       ;line, do not read on)
        JSR     SKIPSP       ;opcode field
DEFLB0  PHP                  ;keep Z (end of line)
        CMP     #$3D         ;'='
        BEQ     DEFLB1
        LDX     LABPTR+1     ;no label ('M')?
        BEQ     DEFLB1
        JSR     DEFRES       ;define, value = PC
DEFLB1  PLP
        JMP     OPFLD1
ENDLIN  JMP     CRPAD        ;CR and blank listing line

; --------------------------------------------------------------
;  DELREF  remove 2 bytes at TBLPTR from the symbol table
;  DELBYT  remove 1 byte: move the table up until $FF,$FF
;          returns Y = 1
; --------------------------------------------------------------
DELREF  JSR     DELBYT
DELBYT  JSR     SAVTBL
        LDY     #$01
        LDA     (TBLPTR),Y
        TAX
        DEY
        LDA     (TBLPTR),Y
DELB1   CMP     #$FF
        BNE     DELB2
        INX
        BEQ     DELB3
DELB2   INY                  ;move byte up
        STA     (TBLPTR),Y
        TAX
        DEY
        JSR     DECPTR
        JMP     DELB1
DELB3   JSR     RESTBL       ;restore TBLPTR
        LDY     #$01
        RTS

; --------------------------------------------------------------
;  OPFLD   opcode field: print PC, look up the mnemonic in OPTAB
;          ($D000 downward), dispatch on its class
; --------------------------------------------------------------
OPFLD   JSR     SKIPSP       ;skip blanks
OPFLD1  BEQ     LABEOL       ;nothing: label only line
        JSR     WROA         ;print location
        JSR     SPAC2
        STY     TBLPTR       ;TBLPTR = $D000
        LDA     #$D0         ;OPTAB moved to the end
        STA     TBLPTR+1
        JSR     LOOKUP       ;class in A, base in VALH
        CMP     #$0F         ;not found?
        BNE     DISPAT
        LDA     #$55         ;'U' unknown opcode,
        STA     ERRFLG
        LDA     #$1E         ;treat as implied (C=1)
DISPAT  STA     CLASS        ;class
        LDX     VALH
        STX     OPCODE       ;base opcode
        SBC     #$17         ;C=1: class-$17
        BMI     OPERND       ;instruction with operand
        ASL     A            ;pseudo op / branch / implied
        TAX
        LDA     PSVEC,X
        STA     CLASS
        INX
        LDA     PSVEC,X
        STA     OPCODE
        JMP     (CLASS)      ;to PSxxxx handler

; --------------------------------------------------------------
;  OPERND  parse the operand, X = addressing mode:
;    1 A     2 #     3 (abs)  4 (zp),Y  5 (zp,X)
;    6 zp    7 abs   8 zp,X   9 abs,X  10 zp,Y  11 abs,Y
;  zp/abs is decided by the value (VALH = 0: zero page)
; --------------------------------------------------------------
OPERND  LDX     #$01
        JSR     SKIPSP
        CMP     #$41         ;'A'
        BNE     OPND2
        LDA     (LINPTR),Y   ;next character
        JSR     NAMCHR
        BCS     MKOPC        ;not a name: accumulator
        LDA     CHAR         ;name starting with A
OPND2   INX
        CMP     #$23         ;'#'
        BNE     OPND3
        JSR     GETVAL
        LDA     VALH         ;FIX 6: more than 8 bits?
        BEQ     MKOPC
        LDA     FWDREF       ;forward reference is fine
        BNE     MKOPC
ERRS    LDA     #$53         ;'S' operand size/syntax
        STA     ERRFLG
        BNE     MKOPC
OPND3   INX
        CMP     #$28         ;'('
        BNE     OPND6
        JSR     GETVAL
        LDA     CHAR
        CMP     #$29         ;')'
        BNE     OPND5
        JSR     GETCH
        CMP     #$2C         ;',' ?
        BNE     MKOPC        ;no: (abs)
        INX
        JSR     GETCH
        SBC     #$59         ;'Y', high byte 0
        ORA     VALH
        BNE     ERRS
        BEQ     MKOPC
OPND5   INX                  ;mode 5
        INX
        CMP     #$2C         ;',' ?
        BNE     ERRS
        JSR     GETCH
        SBC     #$58         ;'X', high byte 0 (')' not checked)
        ORA     VALH
        BNE     ERRS
        BEQ     MKOPC
OPND6   INX
        INX
        INX
        JSR     VALUE        ;value, first char in A
        LDA     CHAR
        CMP     #$2C         ;',' ?
        BNE     OPNDZA
        INX                  ;zp,X
        INX
        JSR     GETCH
        CMP     #$58         ;'X'
        BEQ     OPNDZA
        INX                  ;zp,Y
        INX
        CMP     #$59         ;'Y'
        BNE     ERRS
OPNDZA  LDA     VALH         ;page zero?
        BNE     OPNDAB
        CPX     #$0A         ;FIX 5: zp,Y exists
        BNE     MKOPC        ;for LDX and STX only,
        LDA     CLASS        ;the others use abs,Y
        SBC     #$09         ;C=1: class 9 LDX,
        CMP     #$02         ;class $0A STX
        BCC     MKOPC
OPNDAB  INX                  ;absolute form

;  MKOPC   opcode = base + MODOFS(mode) (+1 for modes 8-11),
;  check the mode bit in MODOK for this class, else 'O'
MKOPC   LDA     CLASS
        ASL     A            ;Y = 2*class
        TAY
        CPX     #$08         ;indexed modes
        BCC     MKOPC1
        INY                  ;second permission byte
MKOPC1  LDA     MODOFS,X     ;offset for the mode
        ADC     OPCODE       ;C=1 adds 1 for modes 8-11
        STA     OPCODE
        TXA                  ;save mode
        PHA
        AND     #$07         ;mode AND 7
        TAX
        LDA     MODOK-2,Y
MODBIT  ROL     A            ;shift mode bit into C
        DEX
        BPL     MODBIT
        BCS     FIXOPC       ;allowed
        LDA     #$4F         ;'O' improper operand
        STA     ERRFLG

;  FIXOPC  the computed opcode is wrong for CPX/CPY/LDX/LDY #
;  and LDX abs,Y: replace it. Pair 6 ($E0 -> $BD) is only met
;  by an operand that already got 'O'.
FIXOPC  LDA     OPCODE
        LDX     #$06
FIXOP1  CMP     BADOPC-1,X
        BEQ     FIXOP2
        DEX
        BNE     FIXOP1
        BEQ     STOPC        ;not found
BADOPC  .BYTE   $E8          ;$E8 -> $E0 CPX #
        .BYTE   $C8          ;$C8 -> $C0 CPY #
        .BYTE   $AA          ;$AA -> $A2 LDX #
        .BYTE   $BA          ;$BA -> $BE LDX abs,Y
        .BYTE   $A8          ;$A8 -> $A0 LDY #
GOODOP  .BYTE   $E0,$C0,$A2,$BE,$A0 ;new 1-5; $E0 is also bad 6, new 6 = $BD
FIXOP2  LDA     GOODOP-1,X   ;replacement opcode

;  STOPC   store and list the opcode, then 0, 1 or 2 operand
;  bytes
STOPC   JSR     STOBYT
        JSR     SPACE
        PLA                  ;mode
        CMP     #$01         ;accumulator?
        BEQ     PADLIN       ;no operand bytes
        CMP     #$05         ;(zp,X)?
        BNE     STOPC1
        LDA     #$00         ;one byte
STOPC1  LDX     #$01
        AND     #$01         ;odd mode: 2 bytes
        PHA
        JSR     OPBYTS       ;store lo (or placeholder)
        PLA
        BEQ     PADLIN       ;one byte only
        LDA     VALH         ;high byte
STOLST  JSR     STOBYT

;  PADLIN  pad to the error column (2*BYTCNT+1 blanks), next line
PADLIN  LDA     BYTCNT
        BPL     PADLN1
        LDA     #$00
PADLN1  ASL     A
        ADC     #$01
        TAX
        JMP     SPACES

; --------------------------------------------------------------
;  SKIPSP  next non blank character; Z=1 if ';' or CR
;  ISEOL   Z=1 if A is ';' or CR
;  GETCH   next character from the line buffer (read downward)
;          into A and CHAR, Z=1 if blank
; --------------------------------------------------------------
SKIPSP  JSR     GETCH
        BEQ     SKIPSP
ISEOL   CMP     #$3B         ;';'
        BEQ     ISEOL1
        CMP     #$0D         ;CR
ISEOL1  RTS
GETCH   LDY     #$00
        LDA     (LINPTR),Y   ;buffer $01FF downward
        DEC     LINPTR
        STA     CHAR
        CMP     #$20
        RTS

; --------------------------------------------------------------
;  INSBYT  insert A at TBLPTR, move the rest of the table down
;          until $FF,$FF; TBLPTR moves to the next lower byte
; --------------------------------------------------------------
INSBYT  TAX
        JSR     SAVTBL
        TXA
INSB1   TAX
        LDA     (TBLPTR),Y
        PHA
        TXA
        STA     (TBLPTR),Y
        JSR     DECPTR
        PLA
        CPX     #$FF         ;end: $FF,$FF moved?
        BNE     INSB1
        CMP     #$FF
        BNE     INSB1
        STA     (TBLPTR),Y
        JSR     RESTBL

; --------------------------------------------------------------
;  DECPTR  TBLPTR = TBLPTR-1, A = (TBLPTR)   (Y = 0)
; --------------------------------------------------------------
DECPTR  LDA     TBLPTR
        BNE     DECPT1
        DEC     TBLPTR+1
DECPT1  DEC     TBLPTR
        LDA     (TBLPTR),Y
        RTS

;  SKPREF  A = type; bit 0 set: skip address pairs up to 0,0
SKPREF  AND     #$01
        BEQ     SKPRF2
SKPRF1  JSR     DECPTR
        STA     TEMP
        JSR     DECPTR
        ORA     TEMP
        BNE     SKPRF1
SKPRF2  RTS

; --------------------------------------------------------------
;  PSVEC   handlers for class $17-$1E
; --------------------------------------------------------------
PSVEC   .WORD   PSEND,PSWORD,PSBYTE,PSBRAN ;.END .WORD .BYTE branch
        .WORD   PSEQU,PSORG,PSRES,PSIMPL ;= .ORG .RES implied

;  MODOK   allowed addressing modes, 2 bytes per class $01-$0C,
;  bit 7 of the first byte = mode 0 (read as MODOK-2+2*class)
MODOK   .BYTE   $2F,$D0      ;$01 ALU   # (z),Y (z,X) z a z,X a,X a,Y
        .BYTE   $43,$C0      ;$02 shift A z a z,X a,X
        .BYTE   $03,$00      ;$03 BIT   z a
        .BYTE   $23,$C0      ;$04 LDY   # z a z,X a,X
        .BYTE   $23,$00      ;$05 CPX/Y # z a
        .BYTE   $03,$C0      ;$06 DEC   z a z,X a,X
        .BYTE   $11,$00      ;$07 JMP   (a) a
        .BYTE   $01,$00      ;$08 JSR   a
        .BYTE   $23,$30      ;$09 LDX   # z a z,Y a,Y
        .BYTE   $03,$20      ;$0A STX   z a z,Y
        .BYTE   $0F,$D0      ;$0B STA   (z),Y (z,X) z a z,X a,X a,Y
        .BYTE   $03,$80      ;$0C STY   z a z,X

;  MODOFS  offset added to the base opcode per mode
MODOFS  .BYTE   $00          ;mode 0  not used
        .BYTE   $08          ;mode 1  A
        .BYTE   $08          ;mode 2  #
        .BYTE   $2C          ;mode 3  (abs)
        .BYTE   $10          ;mode 4  (zp),Y
        .BYTE   $00          ;mode 5  (zp,X)
        .BYTE   $04          ;mode 6  zp
        .BYTE   $0C          ;mode 7  abs
        .BYTE   $13          ;mode 8  zp,X  +1
        .BYTE   $1B          ;mode 9  abs,X +1
        .BYTE   $13          ;mode 10 zp,Y  +1
        .BYTE   $17          ;mode 11 abs,Y +1

; --------------------------------------------------------------
;  PSEQU   LABEL = value. FIX 3: define the label now, with
;          PC = value, so its forward references get the value.
;          No label (or 'M'): ignored.
; --------------------------------------------------------------
PSEQU   LDA     LABPTR+1     ;label on this line?
        BEQ     PSDONE
        JSR     GETVAL
        LDA     PCL          ;save PC
        PHA
        LDA     PCH
        PHA
        LDA     VALL         ;PC = value
        STA     PCL
        LDA     VALH
        STA     PCH
        LDA     LABPTR       ;TBLPTR -> label entry
        STA     TBLPTR
        LDA     LABPTR+1
        STA     TBLPTR+1
        JSR     DEFRES       ;define and resolve
        PLA                  ;restore PC
        STA     PCH
        PLA
        STA     PCL
        JMP     PSDONE

;  PSRES   .RES n: PC = PC + n  (FIX 1: low byte first)
PSRES   JSR     GETVAL
        CLC
        LDA     PCL
        ADC     VALL
        STA     PCL
        LDA     PCH
        ADC     VALH
        STA     PCH
        JMP     PSDONE

;  PSORG   .ORG value: PC = value
PSORG   JSR     GETVAL
        LDA     VALL
        STA     PCL
        LDA     VALH
        STA     PCH
        JMP     PSDONE

;  PSWORD  .WORD value,value,...  (low byte first)
PSWORD  JSR     GETVAL
        LDA     #$02         ;size 2
        JSR     STOVAL       ;store lo or placeholder
        LDA     VALH
        JSR     STOBYT
        LDA     CHAR
        CMP     #$2C         ;',' : more
        BEQ     PSWORD
PSDONE  JMP     PSDON2

;  PSBYTE  .BYTE value,'string',...
;  PSIMPL  implied: store the base opcode
PSBYTE  JSR     SKIPSP
        CMP     #$27         ;string?
        BEQ     PSSTR1
        JSR     VALUE
        LDA     #$01         ;size 1
        JMP     PSBYT1
PSIMPL  LDA     VALH         ;opcode
        STA     VALL
PSBYT1  JSR     STOVAL       ;store
        LDA     CHAR
PSBYT2  CMP     #$2C         ;','
        BEQ     PSBYTE
        BNE     PSDONE
PSSTR   JSR     STOBYT       ;store string character
PSSTR1  JSR     GETCH        ;next character
        CMP     #$27         ;closing quote?
        BNE     PSSTR
        BEQ     PSBYT2       ;next item

; --------------------------------------------------------------
;  STOBYT  store A at PC, PC = PC+1, list it if still room
; --------------------------------------------------------------
STOBYT  LDX     #$00
        STA     (PCL,X)
        JSR     INCTMP
        DEC     BYTCNT
        BMI     RTS1
        JMP     WROB

; --------------------------------------------------------------
;  PSBRAN  branch: opcode, then the offset to a label
;  A = $A0 after GETVAL means forward reference
;  FIX 4: target from VALL/VALH, so numbers work too
; --------------------------------------------------------------
PSBRAN  LDA     VALH         ;base opcode
        JSR     STOBYT
        JSR     SPACE
        JSR     GETVAL
        SEC
        SBC     #$A0         ;Z=1: forward reference
        JMP     BRANCH

;  ADDREF  forward reference: add PC to the reference list of
;  the symbol just inserted/found, set FWDREF, VALH = PCH
ADDREF  INC     TBLPTR       ;TBLPTR -> byte after the type
        BNE     ADDRF2
        BEQ     ADDRF1

;  STOLOC  store PC (PCH, PCL) at TBLPTR+1/TBLPTR
STOLOC  LDY     #$01
STOLC1  LDA     PCL,Y
        STA     (TBLPTR),Y
        DEY
        BEQ     STOLC1
        INY
        RTS
ADDRF1  INC     TBLPTR+1
ADDRF2  LDA     PCH          ;placeholder high byte
        STA     VALH
        JSR     INSBYT       ;insert PCH
        LDA     PCL
        JSR     INSBYT       ;insert PCL
        JSR     RESTBL

        LDA     #$A0         ;FWDREF = $A0, also returned
        STA     FWDREF       ;in A (PSBRAN tests it)
RTS1    RTS                  ;(was self modifying code)

; --------------------------------------------------------------
;  GETVAL  skip blanks, then VALUE
;  VALUE   A = first character. $hex, 'c, decimal or a symbol.
;          Result in VALL/VALH; X is preserved.
;          Undefined symbol: ADDREF, FWDREF <> 0
; --------------------------------------------------------------
GETVAL  JSR     SKIPSP
VALUE   STX     XSAV
        CMP     #$24         ;'$' hex
        BEQ     HEXVAL
        CMP     #$27         ;''' character
        BEQ     QUOTE
        JSR     ISDIG0       ;clears FWDREF
        BCS     DECVAL       ;decimal
        ADC     #$30         ;back to the character
        JSR     SYMLUK       ;symbol
        CMP     #$0F         ;undefined?
        BNE     VALEND
        JSR     ADDREF
VALEND  LDX     XSAV
        RTS
QUOTE   JSR     GETCH        ;character value
DECVAL  STA     VALL
        STY     VALH
DECLP   JSR     GETCH
        JSR     ISDIG0       ;digit?
        BCC     VALEND
        LDY     #$09         ;value*10 + digit
        JSR     MULADD
        BPL     DECLP
HEXVAL  STY     VALL         ;Y = 0
        STY     VALH
HEXLP   JSR     GETCH
        JSR     ISDIG0
        BCS     HEXDIG       ;0-9
        SBC     #$10         ;'A'-'F' -> 0-5
        BCC     VALEND
        CMP     #$06
        BCS     VALEND
        ADC     #$0A         ;10-15
HEXDIG  LDY     #$0F
        JSR     MULADD       ;value*16 + digit
        BPL     HEXLP

;  ISDIG0  clear FWDREF, then ISDIG
;  ISDIG   A = A-'0', C=1 if it was '0'-'9'
ISDIG0  LDX     #$00
        STX     FWDREF
ISDIG   SEC
        SBC     #$30
        BCC     ISDIG1
        CMP     #$0A
        BCS     ISDIG1
        SEC
        RTS
ISDIG1  CLC
        RTS

;  MULADD  VALL/VALH = VALL/VALH * (Y+1) + A
MULADD  PHA
        STY     STKSAV
        LDX     VALL
        LDY     VALH
MULAD1  CLC
        TXA
        ADC     VALL
        STA     VALL
        TYA
        ADC     VALH
        STA     VALH
        DEC     STKSAV
        BNE     MULAD1
        PLA
        JMP     CADD

; --------------------------------------------------------------
;  TOSYM   TBLPTR = SYMTOP*256 (top of symbol table), A = SYMTOP,
;          Y = 0
;  SYMLUK  look up / insert the name at the line pointer in the
;          symbol table, then LOOKUP
; --------------------------------------------------------------
TOSYM   LDA     #$00
        TAY
        STA     TBLPTR
        LDA     SYMTOP
        STA     TBLPTR+1
        RTS
SYMLUK  JSR     TOSYM

; --------------------------------------------------------------
;  LOOKUP  search the name at CHAR/the line pointer in the table
;          that ends below TBLPTR (symbols or OPTAB). Not found:
;          insert it as undefined ($EF,0,0) at its sorted place.
;  out:    A = type AND $1F ($0E defined, $0F new/undefined,
;          class for OPTAB), VALH/VALL = value, TBLPTR -> value.
;          Not a name: A = $1E.
;  The stack holds the depths of the branch points passed;
;  X = characters matched, DEPTH = depth of the table byte.
; --------------------------------------------------------------
LOOKUP  LDA     CHAR
        JSR     NAMCHR
        BCC     LOOK1
        LDA     #$1E         ;not a name character
        RTS
LOOK1   TSX                  ;save S
        STX     STKSAV
        LDA     #$00
        PHA                  ;depth 0 marker
        STA     DEPTH
        STA     FLAGS
        STA     MARK
        LDX     #$01         ;X = matched + 1
        JSR     DECPTR
LOOKLP  INC     DEPTH
        LDA     (TBLPTR),Y
        ROL     A            ;bit 7 -> C, bit 6 -> N
        BPL     LOOK2
        PLA                  ;bit 6: back to the depth
        STA     DEPTH        ;of the last branch point
LOOK2   BCC     LOOK3
        LDA     DEPTH        ;bit 7: push this depth
        PHA
LOOK3   CPX     DEPTH        ;compare with characters matched
        BCC     LOOKNX       ;table deeper: skip
        BNE     INSAFT       ;table above the match: insert
        JSR     SAVTBL
        LDA     (TBLPTR),Y
        AND     #$3F
        CMP     CHR6         ;compare 6 bit characters
        BCC     LOOKNX       ;table smaller: go on
        BNE     INSBEF       ;table greater: insert before
        JSR     NXTNAM       ;next name character
        BCS     LOOKEN       ;name ends
        LDA     #$00
        STA     SAVPTR
        STA     SAVPTR+1
LOOKNX  JSR     DECPTR
        ASL     A
        ASL     A            ;bit 6 -> C, bit 5 -> N
        BCC     LOOKLP       ;name character: go on
        BPL     LOOKSK       ;OPTAB type: skip 1 byte
        JMP     SKPSYM       ;symbol type: skip value
LOOKSK  JSR     DECPTR
LOOKS1  JSR     DECPTR
        BNE     LOOKLP
LOOKEN  JSR     DECPTR
        ASL     A            ;type byte follows?
        BPL     INSTYP       ;no: name is a prefix, insert
        BMI     FOUND        ;yes: found
INSBEF  JSR     SAVTBL       ;insert before this character
        LDA     #$40
        STA     MARK
        ASL     A
        BNE     INSFLG
INSAFT  LDA     SAVPTR       ;insert after the subtree
        ORA     SAVPTR+1
        BEQ     INSNAM
        LDA     #$80
        STA     MARK
        LSR     A
INSFLG  ORA     (SAVPTR),Y
        AND     #$C0
        STA     FLAGS
        LDA     (SAVPTR),Y
        ORA     MARK         ;mark the old character
        STA     (SAVPTR),Y
INSNAM  LDA     CHR6         ;flags on the first new character
        ORA     FLAGS
        STA     CHR6
INSNM1  JSR     INSBYT       ;insert the rest of the name
        JSR     NXTNAM
        BCC     INSNM1
INSTYP  LDA     #$EF         ;type: undefined
        JSR     INSBYT
        LDA     #$00         ;empty reference list
        JSR     INSBYT
        LDA     #$00
        JSR     INSBYT
        JSR     RESTBL       ;TBLPTR -> new entry
        LDA     #$00
        STA     VALH
        LDX     #$0F         ;A = $0F
        BNE     LOOKRT
FOUND   LDA     (TBLPTR),Y   ;type
        TAX
        JSR     DECPTR
        STA     VALH         ;value hi (OPTAB: base)
        JSR     DECPTR
LOOKRT  STA     VALL         ;value lo
        TXA
        AND     #$1F         ;A = type AND $1F
        LDX     STKSAV
        TXS                  ;restore S
        RTS

;  NXTNAM  X+1, next character, then NAMCHR
;  NAMCHR  C=0 if A is a name character (@, A-Z, . / 0-9 : ; < = >),
;          CHR6 = A AND $3F
NXTNAM  INX
        JSR     GETCH
NAMCHR  CMP     #$20
        BCC     NAMCH2
        AND     #$3F
        STA     CHR6
        CMP     #$1B
        BCC     NAMCH1
        CMP     #$2E
        BCC     NAMCH2
        CMP     #$3F
NAMCH1  RTS
NAMCH2  SEC
        RTS

;  SAVTBL  SAVPTR = TBLPTR
;  RESTBL  TBLPTR = SAVPTR
SAVTBL  LDA     TBLPTR
        STA     SAVPTR
        LDA     TBLPTR+1
        STA     SAVPTR+1
        RTS
RESTBL  LDA     SAVPTR
        STA     TBLPTR
        LDA     SAVPTR+1
        STA     TBLPTR+1
        RTS

; --------------------------------------------------------------
;  PREND   (PRSYM) end of the table: CRLF and return
;  PRSYM   print the symbol table: value and name. Undefined
;          symbols are not indented and show the address of the
;          last reference. The name is rebuilt at $0100 (NAMPTR)
;          and ended with $FF. PC is overwritten.
; --------------------------------------------------------------
PREND   JMP     CRLF         ;end of the table
PRSYM   JSR     TOSYM
        STY     NAMPTR
PRSYM1  JSR     CRLF
        LDY     #$00
        JSR     DECPTR
PRSYM2  LDA     (TBLPTR),Y
        CMP     #$7F         ;end of table?
        BEQ     PREND
        CMP     #$3F         ;FIX 7: empty table?
        BEQ     PREND
PRSYM3  AND     #$40         ;bit 6: back up to the last
        BEQ     PRSYM5
PRSYM4  DEC     NAMPTR       ;branch point (bit 7)
        LDA     (NAMPTR),Y
        ASL     A
        BCC     PRSYM4
PRSYM5  LDA     (TBLPTR),Y
        STA     (NAMPTR),Y
        INC     NAMPTR
        LDA     #$FF
        STA     (NAMPTR),Y   ;end of name
        JSR     DECPTR
        ASL     A            ;more name characters?
        BPL     PRSYM2
        LDA     (TBLPTR),Y
        CMP     #$EF         ;undefined: no indent
        BEQ     PRSYM6
        JSR     SPAC2
PRSYM6  JSR     DECPTR
        STA     PCH
        JSR     DECPTR
        STA     PCL
        JSR     WROA         ;value
PRSYM7  LDY     #$02
        LDA     (TBLPTR),Y
        LDY     #$00
        JSR     SKPREF
        JSR     SPAC2

;  PRNAME  print the name at $0100 (6 bit -> ASCII)
PRNAME  STY     NAMPTR
PRNAM1  LDA     (NAMPTR),Y
        CMP     #$FF
        BEQ     PRSYM1
        AND     #$3F
        CMP     #$1B
        BCS     PRNAM2
        ADC     #$40         ;letters
PRNAM2  JSR     WRT
        INC     NAMPTR
        BNE     PRNAM1
        BRK

;  PSEND   .END: print the symbol table, BRK back to DEMON
PSEND   JSR     PRSYM
        BRK

; --------------------------------------------------------------
;  BRAOFS  A/X = target lo/hi; A = target - (PC+1), 'R' when the
;          offset does not fit in a signed byte
; --------------------------------------------------------------
BRAOFS  CLC
        SBC     PCL
        STA     CLASS
        TXA
        SBC     PCH
BRAOF1  TAX
        BIT     CLASS
        BPL     BRAOF2
        INX
BRAOF2  TXA
        BEQ     BRAOF3
        LDX     #$52
        STX     ERRFLG
BRAOF3  LDA     CLASS
        LDY     #$00
        RTS

;  BRANCH  defined: offset to the target, forward: placeholder 0
BRANCH  BEQ     BRANC1
        LDX     VALH         ;FIX 4: target
        LDA     VALL
        JSR     BRAOFS
BRANC1  JMP     STOLST

; --------------------------------------------------------------
;  OPBYTS  A = size (1, or 2 if Z=0)
;  STOVAL  store VALL, or for a forward reference store PC in
;          the reference list and a placeholder byte = size
;          (after an implied opcode FWDREF can still be set from
;          the line before; TBLPTR then points into OPTAB and
;          the store does nothing in ROM)
; --------------------------------------------------------------
OPBYTS  BEQ     OPBYT1
        INX
OPBYT1  TXA
STOVAL  PHA
        LDA     FWDREF
        BNE     STOVL1
        LDA     VALL
        JSR     STOBYT
        PLA
        RTS
STOVL1  JSR     STOLOC       ;reference address = here
        PLA
        JMP     STOBYT       ;placeholder

; --------------------------------------------------------------
;  DEFRES  define the label at TBLPTR: type $EE, then RESOLV
;  RESOLV  label defined: patch every address in its list.
;          The placeholder byte there gives the kind:
;          0 branch offset, 1 byte, 2 word. The list ends with
;          0,0; then PC becomes the value of the label.
;          (FIX 3: a subroutine now, was JMP OPFLD; it uses
;          LABPTR as patch pointer, was XSAV/CHAR)
; --------------------------------------------------------------
DEFRES  LDY     #$02
        LDA     #$EE         ;type = defined
        STA     (TBLPTR),Y
RESOLV  DEY
RESLP   LDA     (TBLPTR),Y   ;reference address hi
        STA     LABPTR+1
        DEY
        LDA     (TBLPTR),Y   ;reference address lo
        STA     LABPTR
        ORA     LABPTR+1
        BEQ     RESEND       ;end of list
        LDA     (LABPTR),Y   ;placeholder
        CMP     #$01
        BEQ     RESBYT       ;byte
        BCS     RESWRD       ;word
        LDA     PCL          ;branch: PC-(ref+1)
        SBC     (TBLPTR),Y
        STA     CLASS
        LDA     PCH
        INY
        SBC     (TBLPTR),Y
        JSR     BRAOF1       ;range check
        BEQ     RESSTO       ;always (Y = 0)
RESWRD  INY
        LDA     PCH
        STA     (LABPTR),Y
        DEY
RESBYT  LDA     PCL
RESSTO  STA     (LABPTR),Y
        JSR     DELREF       ;drop this reference
        BNE     RESLP        ;always (Y = 1)
RESEND  JMP     STOLOC       ;value = PC

; --------------------------------------------------------------
;  LINEND  end of listing line, then check the free memory
;          (bottom of symbol table - PC): stop when less than
;          $17 bytes are free (FIX 2, was BCC: inverted)
; --------------------------------------------------------------
LINEND  JSR     WRT
        LDX     #$20         ;clear error flag
        STX     ERRFLG
        JSR     TOSYM        ;from the top of RAM
FNDEND  TAX                  ;find $FF,$FF
        JSR     DECPTR
        CMP     #$FF
        BNE     FNDEND
        CPX     #$FF
        BNE     FNDEND
        LDA     TBLPTR       ;free = bottom - PC
        SBC     PCL
        TAY
        LDA     TBLPTR+1
        SBC     PCH
        BCC     MEMFUL       ;PC above table: full
        BNE     RDLINE       ;$100 or more free
        CPY     #$17         ;less than $100 free:
        BCS     RDLINE       ;FIX 2: $17 or more: go on
MEMFUL  JMP     PSEND        ;symbols, BRK

; --------------------------------------------------------------
;  RDLINE  read a source line into the stack page.
;          DC1 starts the reader, DC3 stops it after the line.
;          DEL is ignored, a backslash cancels the line, control
;          characters other than CR are not stored.
; --------------------------------------------------------------
RDLINE  LDX     #$FF         ;clear stack = line buffer
        TXS
        STX     LINPTR       ;line pointer $01FF
        LDA     #$11         ;DC1
        JSR     RDRCTL
RDCHR   JSR     RDT
        CMP     #$7F         ;DEL
        BEQ     RDCHR
        CMP     #$20
        BCC     CTLCH
        CMP     #$5C         ;backslash: cancel line
        BNE     PUTCH
        JSR     XOFF
CRPAD   LDX     #$7F         ;FIX 8: CRLFX prints X first: DEL
        LDA     #$0D         ;CR, then NEWLIN
        JSR     CRLFX
        JMP     NEWLIN
PUTCH   PHA                  ;store character
CTLCH   CMP     #$0D         ;CR?
        BNE     RDCHR
        PHA                  ;store CR
        JSR     XOFF
        JMP     DOLINE       ;assemble it

        .FILL   $CF07-$,$FF  ;free space

; --------------------------------------------------------------
;  OPTAB   mnemonic table, same format as the symbol table,
;          searched from $D000 downward. Entry: name (shared
;          prefix left out), $C0+class, base opcode; the bytes
;          of an entry are read from right to left. (LOOKUP
;          inserts unknown mnemonics into it; in ROM that does
;          nothing.)
; --------------------------------------------------------------
OPTEND  .BYTE   $FF,$FF      ;end of table (searched downward)
        .BYTE   $00,$DB,$7D  ;=     $1B pseudo op
        .BYTE   $00,$D8,$04,$12,$0F,$57 ;.WORD $18 pseudo op
        .BYTE   $00,$DD,$13,$05,$D2 ;.RES  $1D pseudo op
        .BYTE   $00,$DC,$07,$12,$CF ;.ORG  $1C pseudo op
        .BYTE   $00,$D7,$04,$0E,$C5 ;.END  $17 pseudo op
        .BYTE   $00,$D9,$05,$14,$19,$82,$EE ;.BYTE $19 pseudo op
        .BYTE   $98,$DE,$01,$59 ;TYA   $1E implied, $98
        .BYTE   $9A,$DE,$53  ;TXS   $1E implied, $9A
        .BYTE   $8A,$DE,$81,$D8 ;TXA   $1E implied, $8A
        .BYTE   $BA,$DE,$18,$D3 ;TSX   $1E implied, $BA
        .BYTE   $A8,$DE,$59  ;TAY   $1E implied, $A8
        .BYTE   $AA,$DE,$98,$81,$D4 ;TAX   $1E implied, $AA
        .BYTE   $80,$CC,$59  ;STY   $0C STY, $80
        .BYTE   $82,$CA,$D8  ;STX   $0A STX, $82
        .BYTE   $81,$CB,$81,$54 ;STA   $0B STA, $81
        .BYTE   $78,$DE,$49  ;SEI   $1E implied, $78
        .BYTE   $F8,$DE,$C4  ;SED   $1E implied, $F8
        .BYTE   $38,$DE,$83,$C5 ;SEC   $1E implied, $38
        .BYTE   $E1,$C1,$03,$82,$D3 ;SBC   $01 ALU group, $E1
        .BYTE   $60,$DE,$53  ;RTS   $1E implied, $60
        .BYTE   $40,$DE,$89,$54 ;RTI   $1E implied, $40
        .BYTE   $62,$C2,$52  ;ROR   $02 shift group, $62
        .BYTE   $22,$C2,$8C,$8F,$D2 ;ROL   $02 shift group, $22
        .BYTE   $28,$DE,$50  ;PLP   $1E implied, $28
        .BYTE   $68,$DE,$81,$4C ;PLA   $1E implied, $68
        .BYTE   $08,$DE,$50  ;PHP   $1E implied, $08
        .BYTE   $48,$DE,$81,$88,$D0 ;PHA   $1E implied, $48
        .BYTE   $01,$C1,$01,$12,$CF ;ORA   $01 ALU group, $01
        .BYTE   $EA,$DE,$10,$0F,$CE ;NOP   $1E implied, $EA
        .BYTE   $42,$C2,$12,$53 ;LSR   $02 shift group, $42
        .BYTE   $A0,$C4,$59  ;LDY   $04 LDY, $A0
        .BYTE   $A2,$C9,$D8  ;LDX   $09 LDX, $A2
        .BYTE   $A1,$C1,$81,$84,$CC ;LDA   $01 ALU group, $A1
        .BYTE   $14,$C8,$12,$53 ;JSR   $08 JSR, $14
        .BYTE   $40,$C7,$10,$8D,$CA ;JMP   $07 JMP, $40
        .BYTE   $C8,$DE,$59  ;INY   $1E implied, $C8
        .BYTE   $E8,$DE,$D8  ;INX   $1E implied, $E8
        .BYTE   $E2,$C6,$83,$0E,$C9 ;INC   $06 DEC/INC, $E2
        .BYTE   $41,$C1,$12,$0F,$C5 ;EOR   $01 ALU group, $41
        .BYTE   $88,$DE,$59  ;DEY   $1E implied, $88
        .BYTE   $CA,$DE,$D8  ;DEX   $1E implied, $CA
        .BYTE   $C2,$C6,$83,$05,$C4 ;DEC   $06 DEC/INC, $C2
        .BYTE   $C0,$C5,$59  ;CPY   $05 CPX/CPY, $C0
        .BYTE   $E0,$C5,$98,$50 ;CPX   $05 CPX/CPY, $E0
        .BYTE   $C1,$C1,$10,$CD ;CMP   $01 ALU group, $C1
        .BYTE   $B8,$DE,$56  ;CLV   $1E implied, $B8
        .BYTE   $58,$DE,$C9  ;CLI   $1E implied, $58
        .BYTE   $D8,$DE,$C4  ;CLD   $1E implied, $D8
        .BYTE   $18,$DE,$83,$8C,$C3 ;CLC   $1E implied, $18
        .BYTE   $70,$DA,$53  ;BVS   $1A branch, $70
        .BYTE   $50,$DA,$83,$56 ;BVC   $1A branch, $50
        .BYTE   $00,$DE,$0B,$D2 ;BRK   $1E implied, $00
        .BYTE   $10,$DA,$0C,$D0 ;BPL   $1A branch, $10
        .BYTE   $D0,$DA,$05,$CE ;BNE   $1A branch, $D0
        .BYTE   $30,$DA,$09,$CD ;BMI   $1A branch, $30
        .BYTE   $20,$C3,$14,$C9 ;BIT   $03 BIT, $20
        .BYTE   $F0,$DA,$11,$C5 ;BEQ   $1A branch, $F0
        .BYTE   $B0,$DA,$53  ;BCS   $1A branch, $B0
        .BYTE   $90,$DA,$83,$83,$C2 ;BCC   $1A branch, $90
        .BYTE   $02,$C2,$0C,$53 ;ASL   $02 shift group, $02
        .BYTE   $21,$C1,$04,$CE ;AND   $01 ALU group, $21
        .BYTE   $61,$C1,$03,$84,$81 ;ADC   $01 ALU group, $61
        .END
