; tios.asm -- the TI-OS entry points and RAM areas the TI-84 Plus port
; uses, with their addresses (TI-83 Plus family, OS 1.x/2.x).
;
; A system call is RST 28h followed by the routine's address in the
; OS's branch table (bcall); a jump with no return is CALL 50h and the
; address (bjump).  A bcall maps the routine's own flash page at &4000
; for the call and puts ours back after.

macro bcall addr
        rst #28
        dw {addr}
mend

macro bjump addr
        call #50
        dw {addr}
mend

_PutC           equ #4504       ; A to the home screen at curRow/curCol
_PutS           equ #450A       ; string at HL (not from an app page)
_DispHL         equ #4507
_NewLine        equ #452E
_ClrLCDFull     equ #4540
_HomeUp         equ #4558
_RunIndicOff    equ #4570
_GetCSC         equ #4018       ; a scan code, 0 if none
_GetKey         equ #4972       ; waits for a key
_JForceCmdNoChar equ #4027      ; back to the home screen (bjump)

curRow          equ #844B
curCol          equ #844C
textShadow      equ #8508
saveSScreen     equ #86EC       ; 768 bytes
plotSScreen     equ #9340       ; 768 bytes
appBackUpScreen equ #9872       ; 768 bytes an app may use
flags           equ #89F0       ; IY points here in TI-OS
