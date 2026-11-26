;LUNAR LANDER for the 6502
;by Mark Garetz, Dr. Dobb's Journal, August 1976
;
;                  ZERO PAGE LOCATIONS
;
;00      BYTE THAT CONTAINS TIME
;01      BYTE THAT CONTAINS HEIGHT LO VALUE
;02      BYTE THAT CONTAINS HEIGHT HI VALUE
;03      NOT USED
;04      BYTE CONTAINS VELOCITY
;05      OUT OF FUEL PRINTED FLAG - TELLS PROGRAM O.O.F. HAS BEEN PRINTED
;06      FUEL REMAINING LO BYTE
;07      FUEL REMAINING HI BYTE
;08      OUT OF FUEL FLAG, IF=00, MEANS FUEL LEFT, =FF=OUT
;09      SIGN FLAG, =00 IF VELOCITY IS NEGATIVE, FF IF POSITIVE
;0A      CONTAINS AMOUNT OF BURN, SET TO 00 WHEN FUEL OUT
;0B      SCRATCH 1
;0C      SCRATCH 2

START   .EQU    $7086
CRLF    .EQU    $728A
WROB    .EQU    $72B1
WRT     .EQU    $72C6
RDT     .EQU    $72E9
SPACE   .EQU    $7377
HEXIT   .EQU    $73EB

        .ORG    $0300
;                  LUNAR LANDER

        JSR     CRLF         ;CRLF SUBROUTINE IN TIM
        JSR     CRLF         ;AGAIN
        JSR     PR_INSTRUCTIONS ;PRINT INSTRUCTIONS
RESTART JSR     CRLF         ;CRLF
        LDA     #$00         ;LDA W/00
        STA     $00          ;INITIALIZE TIME BYTE
        STA     $01          ;INITIALIZE HEIGHT LO BYTE
        STA     $05          ;INITIALIZE O.O.F. PRINTED FLAG
        STA     $08          ;INITIALIZE OUT OF FUEL FLAG
        STA     $09          ;INITIALIZE SIGN FLAG
        LDA     #$05         ;LDA W/05
        STA     $02          ;INITIALIZE HEIGHT HI BYTE
        LDA     #$50         ;LDA W/50
        STA     $04          ;INITIALIZE VELOCITY
        LDA     #$20         ;LDA W/20
        STA     $06          ;INITIALIZE FUEL LO BYTE
        LDA     #$01         ;LDA W/01
        STA     $07          ;INITIALIZE FUEL HI BYTE
        JSR     CRLF         ;CRLF
        JSR     PR_HEADINGS  ;PRINT HEADINGS
PRINT_NEXT
        JSR     CRLF         ;CRLF
        JSR     PRINT_DATA   ;PRINT DATA LINE
        BIT     $08          ;CHECK OUT OF FUEL FLAG
        BPL     INPUT_BURN   ;IF NOT OUT OF FUEL THEN INPUT BURN
        BIT     $05          ;CHECK IF O.O.F. HAS BEEN PRINTED
        BMI     FUEL_SUB     ;YES BRANCH TO FUEL SUB
        JSR     CRLF         ;CRLF
        JSR     PR_OUT_OF_FUEL ;PRINT OUT OF FUEL
        LDA     #$00         ;LDA W/00
        STA     $0A          ;SET BURN BYTE TO 00
        BEQ     FUEL_SUB     ;BRANCH TO FUEL SUB, SKIP INPUT BURN
INPUT_BURN
        JSR     INPUT        ;INPUT AMOUNT TO BURN
FUEL_SUB
        JSR     FUEL_SUBTRACT ;FIGURE FUEL REMAINING
        JSR     VELOCITY     ;FIGURE NEW VELOCITY
        LDA     $04          ;GET NEW VELOCITY
        BNE     HEIGHT       ;VELOCITY=00? NO, BRANCH TO HEIGHT
        LDA     #$00         ;YES,
        STA     $09          ;CLEAR SIGN FLAG
HEIGHT  JSR     HEIGHT_SUB   ;FIGURE NEW HEIGHT
        JSR     INC_TIME     ;INCREMENT TIME BYTE
        LDA     $02          ;GET HEIGHT HI BYTE
        BEQ     CHECKLO      ;IF=00 GO TO CHECKLO
        JMP     PRINT_NEXT   ;IF NOT THEN GO TO PRINT NEXT
CHECKLO LDA     $01          ;GET HEIGHT LO BYTE
        BEQ     DOWN         ;IF=00 GO TO DOWN
        JMP     PRINT_NEXT   ;IF NOT THEN GO TO PRINT NEXT
DOWN    JSR     CRLF         ;CRLF
        JSR     PR_ON_THE_MOON ;PRINT ON THE MOON
        JSR     CRLF         ;CRLF
        JSR     PRINT_DATA   ;PRINT FINAL DATA
        JSR     CRLF         ;CRLF
        JSR     CRLF         ;CRLF
        LDA     $04          ;GET VELOCITY BYTE
        BEQ     PERFECT      ;IF=00 BRANCH TO PERFECT
        CMP     #$03         ;IF NOT, COMPARE TO 3
        BCC     PERFECT      ;IF VLO < 3, BRANCH TO PERFECT
        CMP     #$07         ;IF VLO >=3, COMPARE TO 7
        BCC     STRANDED     ;IF VLO < 7, BRANCH TO STRANDED
        JSR     PR_CREAMED   ;IF VLO >=7, PRINT "CREAMED"
        JMP     TRY_AGAIN    ;JMP TO TRY AGAIN
STRANDED
        JSR     PR_STRANDED  ;PRINT "STRANDED"
        JMP     TRY_AGAIN    ;JUMP TO TRY AGAIN
PERFECT JSR     PR_PERFECT   ;PRINT "PERFECT"
TRY_AGAIN
        JSR     CRLF         ;CRLF
        JSR     CRLF         ;CRLF
        JSR     PR_TRY_AGAIN ;PRINT TRY AGAIN
        JSR     RDT          ;INPUT CHARACTER
        CMP     #$59         ;CHECK FOR "Y"
        BEQ     JMPBACK      ;IF "Y" GO TO JMPBACK
        JSR     CRLF         ;CRLF
        JSR     CRLF         ;CRLF
        JSR     PR_CONTROL_OUT ;IF NOT THEN PRINT CONTROL OUT
        JMP     START        ;RETURN CONTROL TO TIM
JMPBACK JMP     RESTART      ;JUMP TO RESTART

        .ORG    $0500

;                  LUNAR LANDER - SUBROUTINES

;                  INPUT BURN

INPUT   JSR     RDT          ;INPUT CHARACTER
        JSR     HEXIT        ;CONVERT TO HEX
        STA     $0B          ;STORE AT "0B"
        JSR     RDT          ;GET NEXT CHAR.
        CMP     #$0D         ;CARRIAGE RETURN?
        BEQ     OUT          ;IF CR BRANCH OUT
        JSR     HEXIT        ;CONVERT 2ND DIGIT TO HEX
        STA     $0C          ;STORE AT "0C"
        LDA     $0B          ;LOAD 1ST DIGIT INTO A
        ASL     A            ;SHIFT DIGIT TO
        ASL     A            ;LEFT HALF OF
        ASL     A            ;BYTE LEAVING RIGHT
        ASL     A            ;HALF=00
        ORA     $0C          ;PUT RIGHT BYTE IN W/LEFT
        CMP     #$31         ;CHECK IF BURN IS OUT OF RANGE
        BCS     BURN_OR      ;IF SO, BRANCH TO BURN O.R.
        STA     $0A          ;STORE COMPLETED BURN AT "0A"
        RTS                  ;RETURN
BURN_OR JSR     PR_BURN_OR   ;PRINT "BURN OUT OF RANGE"
        JMP     INPUT        ;GO TO INPUT
OUT     LDA     $0B          ;LDA W/1ST DIGIT
        STA     $0A          ;STORE AT BURN LOC. (0A)
        RTS                  ;RETURN

;                  FUEL SUBTRACT

FUEL_SUBTRACT
        SED                  ;SET DECIMAL MODE
        SEC                  ;SET CARRY FLAG
        LDA     $06          ;GET FUEL LO BYTE
        SBC     $0A          ;SUBTRACT BURN
        STA     $0B          ;STORE TEMP. RESULT AT 0B
        LDA     $07          ;GET FUEL HI BYTE
        SBC     #$00         ;SUBTRACT 00
        STA     $0C          ;STORE TEMP. RESULT AT 0C
        .BYTE   $AD,$07,$00  ;GET OLD FUEL HI BYTE
        CMP     #$01         ;COMPARE TO 01
        BEQ     STORE        ;IF=BRANCH TO STORE
        LDA     $06          ;GET OLD FUEL LO BYTE
        CMP     $0A          ;CHECK IF > =BURN
        BEQ     FLAGSET      ;IF=BRANCH TO FLAGSET
        BCS     STORE        ;IF FUEL LO > BURN BRANCH TO STORE
FLAGSET LDA     #$FF         ;LDA W/FF
        STA     $08          ;SET OUT OF FUEL FLAG
STORE   LDA     $0B          ;LOAD A W/NEW FUEL LO BYTE
        STA     $06          ;STORE AT FUEL LO
        LDA     $0C          ;LOAD A W/NEW FUEL HI BYTE
        STA     $07          ;STORE AT FUEL HI
        RTS

;                  VELOCITY

VELOCITY
        SED                  ;SET DECIMAL MODE
        SEC                  ;SET CARRY FLAG
        BIT     $09          ;CHECK SIGN FLAG
        BPL     GRAVITY_ADD  ;IF NOT SET BRANCH TO GRAVITY ADD
        LDA     $04          ;LOAD A W/VELOCITY (VLO)
        SBC     #$05         ;SUBT. 5  COMPENSATE FOR GRAVITY
        STA     $0B          ;STORE RESULT AT SCRATCH 1 (NEW VLO)
        CMP     $04          ;COMPARE TO OLD VLO
        BCC     STORE_1      ;IF NEW VLO < OLD VLO BRANCH TO STORE 1
        SEC                  ;SET CARRY FLAG
        LDA     #$00         ;LOAD A W/00
        SBC     $0B          ;SUBTRACT NEW VLO (CONVERT TO NEG. #)
        STA     $04          ;STORE NEW VLO
        LDA     #$00         ;LOAD A W/00
        STA     $09          ;CLEAR SIGN FLAG BYTE
        JMP     CHECK_1      ;JMP TO CHECK 1
GRAVITY_ADD
        SED                  ;SET DECIMAL MODE
        CLC                  ;CLEAR CARRY
        LDA     $04          ;LOAD A W/VLO
        ADC     #$05         ;ADD 5 TO VLO  COMPENSATE FOR GRAVITY
STORE_1 STA     $04          ;STORE NEW VLO
CHECK_1 BIT     $09          ;CHECK SIGN FLAG BYTE
        BPL     BURNSUBT     ;IF CLEAR BRANCH TO BURNSUBT.
        CLC                  ;CLEAR CARRY FLAG
        LDA     $04          ;LOAD A W/VLO
        ADC     $0A          ;ADD BURN TO VLO
        STA     $04          ;STORE NEW VLO
        CLD                  ;CLEAR DECIMAL MODE
        RTS
BURNSUBT
        SEC                  ;SET CARRY FLAG
        LDA     $04          ;LOAD A W/VLO
        SBC     $0A          ;SUBTRACT BURN FROM VLO
        STA     $0B          ;STORE NEW VLO AT SCRATCH 1
        LDA     $0A          ;LOAD A W/BURN
        CMP     #$00         ;CHECK FOR 00
        BEQ     OUT_2        ;IF BURN=00 BRANCH TO OUT 2
        LDA     $0B          ;LDA W/NEW VLO
        CMP     $04          ;COMPARE TO OLD VLO
        BEQ     VELSUB       ;IF = BRANCH TO VELSUBT.
        BCC     OUT_1        ;IF NEW VLO < OLD VLO TO OUT 1
VELSUB  SEC                  ;SET CARRY FLAG
        LDA     #$00         ;LDA W/00
        SBC     $0B          ;SUBTRACT NEW VLO LEAVING NEG. #
        STA     $04          ;STORE NEW VLO
        LDA     #$FF         ;LDA W/FF
        STA     $09          ;SET SIGN FLAG BYTE
        CLD                  ;CLEAR DECIMAL MODE
        RTS
OUT_1   STA     $04          ;STORE NEW VLO
        CLD                  ;CLEAR DECIMAL MODE
        RTS
OUT_2   LDA     $0B          ;LDA W/NEW VLO
        STA     $04          ;STORE NEW VLO
        CLD                  ;CLEAR DECIMAL MODE
        RTS

;                  HEIGHT

HEIGHT_SUB
        SED                  ;SET DECIMAL MODE
        SEC                  ;SET CARRY FLAG
        BIT     $09          ;CHECK SIGN FLAG
        BMI     HTADD        ;IF SET BRANCH TO HTADD
        LDA     $01          ;LOAD A W/HEIGHT LO BYTE (HLO)
        SBC     $04          ;SUBTRACT VELOCITY (VLO)
        STA     $0B          ;STORE NEW HLO AT SCRATCH 1
        LDA     $02          ;LDA W/HEIGHT HI BYTE (HHI)
        BEQ     CMP1         ;IF HHI=00 BRANCH TO CMP1
        SBC     #$00         ;SUBTRACT IMAGINARY VHI FROM HHI
        STA     $02          ;STORE NEW HHI
        JMP     OUT_2H       ;JUMP TO OUT 2
        LDA     $0B          ;LDA W/NEW HLO
        BEQ     ZERO_HHI     ;IF NEW HLO=00 BRANCH TO ZERO HHI
CMP1    LDA     $01          ;LDA W/OLD HLO
        CMP     $0B          ;COMPARE TO NEW HLO
        BCS     RELOAD       ;IF OLD HLO >= NEW HLO, GO TO RELOAD
ZERO_HHI
        LDA     #$00         ;LDA W/00
        BEQ     OUT_1H       ;BRANCH TO OUT 1
RELOAD  LDA     $0B          ;LDA W/NEW HLO
OUT_1H  STA     $01          ;STORE NEW HLO
        CLD                  ;CLEAR DECIMAL MODE
        RTS
HTADD   CLC                  ;CLEAR CARRY FLAG
        LDA     $01          ;LDA W/HLO
        ADC     $04          ;ADD VLO TO HLO
        STA     $01          ;STORE NEW HLO
        LDA     $02          ;LDA W/HHI
        ADC     #$00         ;ADD IMAGINARY VHI TO HHI
        STA     $02          ;STORE NEW HHI
        CLD                  ;CLEAR DECIMAL MODE
        RTS
OUT_2H  LDA     $0B          ;LOAD A W/NEW HLO
        STA     $01          ;STORE NEW HLO
        CLD                  ;CLEAR DECIMAL MODE
        RTS

;                  INC TIME

INC_TIME
        SED                  ;SET DECIMAL MODE
        CLC                  ;CLEAR CARRY FLAG
        LDA     $00          ;LDA W/TIME
        ADC     #$01         ;ADD 1 TO TIME
        STA     $00          ;STORE NEW TIME
        CLD                  ;CLEAR DECIMAL MODE
        RTS

;                  PRINT STRING

PRINT_STRING
        LDY     #$00         ;ZERO Y REG
LOOP    LDA     $0785,Y      ;VALUES IN BOXES GET PLUGGED IN
                             ; BY STRING ROUTINES/GET CHARACTER
        JSR     WRT          ;PRINT CHARACTER
        CPY     #$AB         ;VALUE IN BOX GETS PLUGGED IN BY
                             ; STRING ROUTINES/CHECK FOR END
        BEQ     OUT_PS       ;ON END GO TO OUT
        INY                  ;INCREMENT Y TO NEXT CHARACTER
        JMP     LOOP         ;JUMP TO LOOP
OUT_PS  RTS

;                  PRINT DATA

PRINT_DATA
        JSR     SPACE        ;PRINT A SPACE
        JSR     SPACE        ;SPACE
        LDA     $00          ;LOAD A W/TIME
        JSR     WROB         ;PRINT TIME BYTE
        LDY     #$0D         ;LOAD Y REG. W/13 SPACES
LOOP_1  JSR     SPACE        ;SPACE
        DEY                  ;Y REG NOW HAS 1 LESS SPACE
        BNE     LOOP_1       ;IF Y IS NOT 00 THEN LOOP 1
        LDA     $02          ;LDA W/HEIGHT HI BYTE
        JSR     WROB         ;PRINT HEIGHT HI
        LDA     $01          ;LDA W/HEIGHT LO BYTE
        JSR     WROB         ;TYPE HEIGHT LO
        LDY     #$0A         ;LOAD Y REG W/10 SPACES
LOOP_2  JSR     SPACE        ;SPACE
        DEY                  ;DECREMENT Y REG.
        BNE     LOOP_2       ;LOOP UNTIL DONE
        BIT     $09          ;CHECK SIGN FLAG
        BMI     PRINT_PLUS   ;IF SET BRANCH TO PRINT PLUS
        LDA     #$2D         ;LDA W/ASCII (-) MINUS
        JSR     WRT          ;PRINT IT
        BEQ     LOAD_V       ;GO TO LOADV (A CAN'T=00)
PRINT_PLUS
        LDA     #$2B         ;LDA W/ASCII + (PLUS)
        JSR     WRT          ;PRINT IT
LOAD_V  LDA     $04          ;LDA W/VELOCITY BYTE
        JSR     WROB         ;PRINT VELOCITY
        BIT     $08          ;CHECK OUT OF FUEL FLAG
        BPL     $+3          ;IF CLEAR BRANCH TO PRINT FUEL
        RTS                  ;GET OUT HERE IF OUT OF FUEL
        LDY     #$0C         ;LOAD Y W/12 SPACES
LOOP_3  JSR     SPACE        ;SPACE
        DEY                  ;DEC. Y REG.
        BNE     LOOP_3       ;LOOP UNTIL DONE
        LDA     $07          ;LDA W/FUEL HI BYTE
        JSR     WROB         ;PRINT FUEL HI BYTE
        LDA     $06          ;LDA W/FUEL LO BYTE
        JSR     WROB         ;PRINT FUEL LO BYTE
        LDY     #$0B         ;LOAD Y W/11 SPACES
LOOP_4  JSR     SPACE        ;SPACE
        DEY                  ;DEC. Y REG.
        BNE     LOOP_4       ;LOOP UNTIL DONE
        LDA     #$3F         ;LDA W/ASCII ? (QUESTION MARK)
        JSR     WRT          ;PRINT IT
        RTS

;                  CHARACTER STRING ROUTINES

PR_INSTRUCTIONS
        LDA     #$84
        STA     $0604
        LDA     #$06
        STA     $0605
        LDA     #$ED
        STA     $060A
        JSR     PRINT_STRING
        RTS
        .TEXT   "LUNAR LANDER"
        .BYTE   $0D,$0A,$0A
        .TEXT   "MINUS VELOCITY (-) MEANS DOWNWARD MOVEMENT"
        .BYTE   $0D,$0A
        .TEXT   "PLUS  VELOCITY (+) MEANS UPWARD MOVEMENT"
        .BYTE   $0D,$0A,$0A
        .TEXT   "MAXIMUM BURN IS 30 UNITS/SEC.  (BURN MAY BE ANY INTEGER FROM 0 TO 30)"
        .BYTE   $0D,$0A
        .TEXT   "A BURN OF 5 UNITS/SEC IS REQUIRED TO CANCEL GRAVITY."
        .BYTE   $0D,$0A,$0A
        .TEXT   "GOOD LUCK!"

PR_HEADINGS
        LDA     #$85
        STA     $0604
        LDA     #$07
        STA     $0605
        LDA     #$AB
        STA     $060A
        JSR     PRINT_STRING
        RTS
        .TEXT   "CONTROL TO LUNAR MODULE:"
        .BYTE   $0D,$0A
        .TEXT   "BEGIN LANDING PROCEDURE"
        .BYTE   $0D,$0A,$0A,$0A
        .TEXT   " TIME           HEIGHT      VELOCITY       FUEL UNITS       BURN"
        .BYTE   $0D,$0A
        .TEXT   "(SECS)          (FEET)      (FT/SEC)        REMAINING"

PR_OUT_OF_FUEL
        LDA     #$48         ;LOAD A W/START LO BYTE OF THE
                             ; CHAR. STRING
        STA     $0604        ;STORE IT IN "PRINT STRING" 0604
        LDA     #$08         ;LDA W/START HI BYTE OF THE STRING
        STA     $0605        ;STORE IT IN "PRINT STRING" 0605
        LDA     #$0A         ;LDA W/# OF CHAR. IN STRING
        STA     $060A        ;STORE IT IN "PRINT STRING" 060A
        JSR     PRINT_STRING ;PRINT THE STRING
        LDA     #$FF         ;SET THE "OUT OF FUEL PRINTED"
        STA     $05          ;FLAG - THIS ROUTINE ONLY, NOT TYPICAL
        RTS                  ;RETURN
        .BYTE   $4F          ;START OF ASCII DATA "O"
        .BYTE   $55          ;"U"
        .BYTE   $54          ;"T"
        .BYTE   $20          ;SPACE
        .BYTE   $4F          ;"O"
        .BYTE   $46          ;"F"
        .BYTE   $20          ;SPACE
        .BYTE   $46          ;"F"
        .BYTE   $55          ;"U"
        .BYTE   $45          ;"E"
        .BYTE   $4C          ;"L"

PR_ON_THE_MOON
        LDA     #$66
        STA     $0604
        LDA     #$08
        STA     $0605
        LDA     #$0A
        STA     $060A
        JSR     PRINT_STRING
        RTS
        .TEXT   "ON THE MOON"

PR_PERFECT
        LDA     #$84
        STA     $0604
        LDA     #$08
        STA     $0605
        LDA     #$24
        STA     $060A
        JSR     PRINT_STRING
        RTS
        .TEXT   "PERFECT LANDING!"
        .BYTE   $07,$07,$07,$07,$0D,$0A
        .TEXT   "CONGRATULATIONS"

PR_STRANDED
        LDA     #$BC
        STA     $0604
        LDA     #$08
        STA     $0605
        LDA     #$49
        STA     $060A
        JSR     PRINT_STRING
        RTS
        .TEXT   "WELL, YOU GOT DOWN ALIVE, BUT DAMAGE TO YOUR CRAFT"
        .BYTE   $0D,$0A
        .TEXT   "HAS STRANDED YOU HERE!"

PR_CREAMED
        LDA     #$19
        STA     $0604
        LDA     #$09
        STA     $0605
        LDA     #$28
        STA     $060A
        JSR     PRINT_STRING
        RTS
        .TEXT   "YOU JUST CREAMED A 29 MEGABUCK LANDER!"
        .BYTE   $07,$07,$07,$07

PR_TRY_AGAIN
        LDA     #$56
        STA     $0604
        LDA     #$09
        STA     $0605
        LDA     #$10
        STA     $060A
        JSR     PRINT_STRING
        RTS
        .TEXT   "TRY AGAIN?  (Y/N)"

PR_BURN_OR
        JSR     CRLF
        LDA     #$7D
        STA     $0604
        LDA     #$09
        STA     $0605
        LDA     #$1C
        STA     $060A
        JSR     PRINT_STRING
        RTS
        .TEXT   "BURN OUT OF RANGE.     BURN ?"

PR_CONTROL_OUT
        LDA     #$AD
        STA     $0604
        LDA     #$09
        STA     $0605
        LDA     #$0A
        STA     $060A
        JSR     PRINT_STRING
        RTS
        .TEXT   "CONTROL OUT"

        .END
