; ramtest.asm -- which of the TI-84 Plus's RAM pages &80-&87 are real?
;
; Some TI-84 Plus have 128 KB of RAM, later ones 48 KB, where some page
; numbers show another page. Each page is mapped at &8000 (port 7, mode
; 0) in turn: the byte at &A000 noted, then the page's own number written
; there in each, then all read back -- a real page gives its own number,
; a mirror the number written last to the page it shows -- and at last
; the bytes noted put back, last page first. Interrupts off throughout;
; the notes on TI-OS's stack (&80 at &C000, never mapped at &8000 except
; for its own turn, whose byte at &A000 is &E000 in its stack's page --
; noted and put back like the others). Shows what pages &80-&83 and
; &84-&87 read back, four to a row: "80 81 82 83" and "84 85 86 87" if
; all eight are real.
;
; A one-page app, RAMTEST: tools/ti84/mkapp.py --key ... build/ti84/ramtest
; build/ti84/ramtest.bin

        include "tios.asm"

TEST    equ #A000               ; the byte tested, at &8000-&BFFF

        org #4000
        db #80,#0F, 0,0,0,0
        db #80,#12, #01,#04
        db #80,#21, 2
        db #80,#31, 1
        db #80,#48, "RAMTEST "
        db #80,#81, 1
        db #80,#90
        db #03,#26,#09,#04,#04,#6F,#1B,#80
        db #02,#0D,#40
        ds 64,0
        db #80,#7F, 0,0,0,0
        ds 16,0
start:
        di
        ld b,8                  ; the bytes there, pushed: &80 first
        ld c,#80
.note:  ld a,c
        out (7),a
        ld a,(TEST)
        push af
        inc c
        djnz .note
        ld b,8                  ; each page's own number
        ld c,#80
.wr:    ld a,c
        out (7),a
        ld (TEST),a
        inc c
        djnz .wr
        ld b,8                  ; read back, into the result (on the stack
        ld c,#80                ;   too: &81's turn is TI-OS's bank B)
        ld hl,result_tmp
.rd:    ld a,c
        out (7),a
        ld a,(TEST)
        ld e,a
        ld a,#81                ; (the result goes into &81: map it back
        out (7),a               ;   to write it -- &81's own &A000 is
        ld (hl),e               ;   restored last of all)
        inc hl
        inc c
        djnz .rd
        ld b,8                  ; the noted bytes back, &87 first
        ld c,#87
.back:  ld a,c
        out (7),a
        pop af
        ld (TEST),a
        dec c
        djnz .back
        ld a,#81
        out (7),a
        ei
        bcall _ClrLCDFull
        bcall _HomeUp
        ld hl,msg
        call puts
        bcall _NewLine
        ld hl,result_tmp
        call four
        bcall _NewLine
        ld hl,result_tmp+4
        call four
        bcall _NewLine
        bcall _GetKey
        bjump _JForceCmdNoChar

result_tmp equ appBackUpScreen  ; 8 bytes of TI-OS's RAM an app may use

; four: four results from HL, "xx xx xx xx"
four:   ld b,4
.l:     ld a,(hl)
        push hl
        push bc
        call hexa
        ld a,' '
        bcall _PutC
        pop bc
        pop hl
        inc hl
        djnz .l
        ret

puts:   ld a,(hl)
        or a
        ret z
        bcall _PutC
        inc hl
        jr puts

hexa:   push af
        rrca
        rrca
        rrca
        rrca
        call .n
        pop af
.n:     and #0F
        add a,"0"
        cp "9"+1
        jr c,.o
        add a,"A"-"9"-1
.o:     bcall _PutC
        ret

msg:    db "PAGES 80-87:",0

        ds #8000-$,#FF
