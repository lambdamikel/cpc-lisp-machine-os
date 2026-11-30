; probe.asm -- the TI-84 Plus port's first step: a two-page Flash app.
;
; Page 0 prints a line, copies a page switcher into RAM and calls a
; routine on page 1 through it, which prints its own line.  Each line
; shows the flash page port 6 maps at &4000 (the app's pages run
; downward from the first: page 1 is the first page minus one).  Then
; it maps RAM pages &82-&87 at &4000 one by one, writes a byte and
; reads it back, and shows which answered.  A key ends it.
;
; Page 1 is probe1.asm. tools/ti84/mkapp.py builds the app from the
; two 16 KB pages.

        include "tios.asm"

TRAMP   equ appBackUpScreen     ; 768 bytes an app may use

; ---------------------------------------------------------------- page 0
        org #4000
        db #80,#0F, 0,0,0,0             ; app length (mkapp.py fills it)
        db #80,#12, #01,#04             ; key 0104: freeware
        db #80,#21, 1                   ; app id
        db #80,#31, 1                   ; build
        db #80,#48, "CPCLISP "          ; the name, 8 characters
        db #80,#81, 2                   ; pages
        db #80,#90                      ; no splash screen
        db #03,#26,#09,#04,#04,#6F,#1B,#80  ; date stamp
        db #02,#0D,#40                  ; date stamp signature, 64 bytes
        ds 64,0
        db #80,#7F, 0,0,0,0             ; program image: the code follows
        ds 16,0                         ; (the OS starts right after the
                                        ; 80 7F field: these are NOPs)
start:
        bcall _ClrLCDFull
        bcall _HomeUp
        ld hl,msg0
        call puts
        call showpage
        bcall _NewLine

        ld hl,tramp_src                 ; the page switcher into RAM
        ld de,TRAMP
        ld bc,tramp_len
        ldir
        ld hl,#4000                     ; probe1.asm's entry
        call TRAMP                      ; call HL on the next page

        ld hl,msgback
        call puts
        call showpage
        bcall _NewLine

        call rampages
        bcall _NewLine

        call mode1
        bcall _NewLine

        ld hl,msgkey
        call puts
        bcall _GetKey
        bjump _JForceCmdNoChar

; puts: the string at HL, through _PutC (a bcall maps the OS's own
; page at &4000, so _PutS cannot read text on an app page)
puts:   ld a,(hl)
        or a
        ret z
        bcall _PutC
        inc hl
        jr puts

; showpage: " P=" and port 6 in hex
showpage:
        ld hl,msgp
        call puts
        in a,(6)
hexa:   push af
        rrca
        rrca
        rrca
        rrca
        call hexn
        pop af
hexn:   and #0F
        add a,"0"
        cp "9"+1
        jr c,.out
        add a,"A"-"9"-1
.out:   bcall _PutC
        ret

; rampages: RAM pages &82-&87 into bank A (&4000) one at a time --
; the code runs from RAM in bank B, so bank A may go: write a pattern
; at &4000, read it back, restore.  Prints each page that held its
; byte.  Interrupts off meanwhile.
rampages:
        ld hl,msgram
        call puts
        ld hl,ramtest_src
        ld de,TRAMP
        ld bc,ramtest_len
        ldir
        ld b,#82
.loop:  push bc
        call TRAMP
        pop bc
        jr nz,.next
        ld a,b
        call hexa
.next:  inc b
        ld a,b
        cp #88
        jr nz,.loop
        ret

; Runs in RAM: map RAM page B at &4000, try it, put our page back.
; Z if the byte held.
ramtest_src:
        di
        in a,(6)
        ld c,a                          ; our page
        ld a,b
        out (6),a
        ld hl,#4000
        ld d,(hl)
        ld (hl),#A5
        ld a,(hl)
        ld (hl),d
        ld e,a
        ld a,c
        out (6),a
        ei
        ld a,e
        cp #A5
        ret
ramtest_len equ $-ramtest_src

; mode1: the CPC's layout by the 84+'s memory mode 1 (port 4 bit 0):
; &4000 shows port 6's page with bit 0 clear, &8000 with bit 0 set,
; &C000 port 7's page.  Calls a routine at &F000 on page 1 (flash at
; &C000), then runs from RAM page &83 at &8000 with &82 at &4000 and
; tests a byte there.  Prints "MODE1 5A A5" when all went well.
mode1:
        ld hl,msgm1
        call puts
        ld hl,m1_src
        ld de,TRAMP
        ld bc,m1_len
        ldir
        call TRAMP
        ld a,(RT_FLASH)
        call hexa
        ld a," "
        bcall _PutC
        ld a,(RT_RAM)
        jp hexa

; Runs in RAM page &81 at TRAMP (bank B), interrupts off throughout.
m1_src:
        di
        ld (RT_SP),sp
        ld sp,TRAMP+766                 ; a stack in &81: bank C goes
        in a,(6)
        ld (RT_PAGE),a                  ; our page 0
        ld a,#80
        out (6),a                       ; mode 0: &4000 = RAM &80
        ld a,7                          ; TI-OS writes 6 (its timer
        out (4),a                       ; speed): mode 1, &8000 is &81
        ld a,#83                        ; still. &C000 = RAM &83: copy
        out (7),a                       ; this code there, at the same
        ld hl,TRAMP                     ; place in the page
        ld de,TRAMP+#4000
        ld bc,m1_len
        ldir
        ld a,(RT_PAGE)
        dec a
        out (7),a                       ; &C000 = flash: our page 1
        call #F000                      ; probe1's m1fn: A = &5A
        ld (RT_FLASH),a
        ld a,#82
        out (6),a                       ; &4000 = &82, &8000 = &83: we
        ld hl,#4000                     ; go on in the copy (no stack)
        ld c,(hl)
        ld (hl),#A5
        ld b,(hl)
        ld (hl),c
        ld a,#80
        out (6),a                       ; back in &81
        ld a,b
        ld (RT_RAM),a
        ld a,#81
        out (7),a                       ; &C000 = &81, so mode 0's
        ld a,6                          ; bank B (port 7) is &81 too
        out (4),a                       ; mode 0: &C000 = port 5's &80
        ld a,(RT_PAGE)
        out (6),a
        ld sp,(RT_SP)
        ei
        ret
m1_sp:    dw 0
m1_page:  db 0
m1_flash: db 0
m1_ram:   db 0
m1_len equ $-m1_src

RT equ TRAMP-m1_src                     ; m1_src's labels, as it runs
RT_SP    equ m1_sp+RT
RT_PAGE  equ m1_page+RT
RT_FLASH equ m1_flash+RT
RT_RAM   equ m1_ram+RT

; Runs in RAM: call HL on the page below this one, come back.
tramp_src:
        in a,(6)
        push af
        dec a
        out (6),a
        call .jp - tramp_src + TRAMP
        pop af
        out (6),a
        ret
.jp:    jp (hl)
tramp_len equ $-tramp_src

msg0:   db "LISP P0",0
msgp:   db " P=",0
msgback: db "BACK",0
msgram: db "RAM",0
msgm1:  db "MODE1 ",0
msgkey: db "ANY KEY",0

        ds #8000-$,#FF
