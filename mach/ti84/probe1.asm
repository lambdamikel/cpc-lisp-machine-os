; probe1.asm -- page 1 of the TI-84 Plus probe (probe.asm is page 0).

        include "tios.asm"

        org #4000
entry:
        ld hl,msg1
        call puts1
        in a,(6)
        call hexa1
        bcall _NewLine
        ret

puts1:  ld a,(hl)
        or a
        ret z
        bcall _PutC
        inc hl
        jr puts1

hexa1:  push af
        rrca
        rrca
        rrca
        rrca
        call .n
        pop af
.n:     and #0F
        add a,"0"
        cp "9"+1
        jr c,.out
        add a,"A"-"9"-1
.out:   bcall _PutC
        ret

msg1:   db "PAGE 1 P=",0

        ds #8000-$,#FF
