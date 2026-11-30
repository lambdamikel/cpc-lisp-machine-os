;; CPC Lisp -- the TI-84 Plus app's first page: the app header, the loader
;; and the way back to TI-OS. TI-OS starts an app on its first page at
;; &4000 (memory mode 0), right after the header's 80 7F field. The app's
;; other pages lie below this one: the six images, then machine pages A
;; and B (firmware.asm: AP_*). Lisp's RAM is TI-OS's own &80 and &81 (only
;; &81 may run code), and a TI-84 Plus may have no more than one page
;; besides (48 KB), so the loader keeps only what TI-OS uses of them:
;;   - &8000 to (FPS): its system area and the user's variables, in &81;
;;     (OPS) to &FFFF: the variable table and the stack, in &80. More than
;;     16 KB in all: it says what to archive and goes back to TI-OS;
;;   - &84 written after &82: does &82 show it? Then the calculator has 48
;;     KB (Mike's) and no RAM disc; else 128 KB and the RAM disc &84-&87;
;;   - the used RAM is added up, and kept in &82 (SAVE_PG): a header of
;;     FPS, OPS and the sum, then the two parts -- the first seen through
;;     &C000 (port 5), the second through &8000 (port 7). No stack is used
;;     from the sum to the end of the copies (the stack is in &80);
;;   - the resident part (RESIDENT.BIN, below) goes into &81, its notes and
;;     its table of pages filled in, and it starts: RS_BOOT.
;; (quit) comes back to ld_exit, which copies it all back, adds it up again
;; and compares: RS_QUIT maps this page at &4000 again.

    include "firmware.asm"
    include "jumps.asm"
    include "memmap.asm"
    include "tios.asm"

HDR         equ 8               ; the save page's header: FPS, OPS, the sum

;; SUMR: HL plus the BC bytes from DE. AF, BC, DE lost; no stack used.
macro SUMR
@l:
    ld a,b
    or c
    jr z,@x
    ld a,(de)
    add a,l
    ld l,a
    jr nc,@n
    inc h
@n:
    inc de
    dec bc
    jr @l
@x:
mend

;; SUMTIOS: HL = TI-OS's used RAM added up, &8000-(FPS) and (OPS)-&FFFF
;; (read where TI-OS keeps them). AF, BC, DE lost; no stack used.
macro SUMTIOS
    ld hl,(TIOS_FPS)
    ld a,h
    sub #80
    ld b,a
    ld c,l                      ; BC = FPS - &8000
    ld de,#8000
    ld hl,0
    SUMR
    ld de,(TIOS_OPS)
    xor a
    sub e
    ld c,a
    ld a,0
    sbc a,d
    ld b,a                      ; BC = &10000 - OPS
    SUMR
mend

    org #4000
    db #80,#0F, 0,0,0,0             ; the app's length (mkapp.py's)
    db #80,#12, #01,#04             ; key 0104: freeware
    db #80,#21, 1                   ; app id
    db #80,#31, 1                   ; build
    db #80,#48, "CPCLISP "          ; the name, 8 characters
    db #80,#81, AP_PAGES            ; pages
    db #80,#90                      ; no splash screen
    db #03,#26,#09,#04,#04,#6F,#1B,#80  ; date stamp
    db #02,#0D,#40                  ; date stamp signature, 64 bytes
    defs 64,0
    db #80,#7F, 0,0,0,0             ; program image: the code follows
    defs 16,0                       ; (the OS starts right after the 80 7F
                                    ; field: these are NOPs)
    assert $ == #4080
ld_start:
    di
    ; how much? the two parts and the header: 16 KB at most
    ld hl,(TIOS_FPS)
    ld a,h
    sub #80
    ld d,a
    ld e,l                          ; DE = FPS - &8000
    ld hl,0
    ld bc,(TIOS_OPS)
    or a
    sbc hl,bc                       ; HL = &10000 - OPS
    add hl,de
    ld de,HDR
    add hl,de
    ld de,#4000
    or a
    sbc hl,de
    jp nc,ld_full                   ; HL = how much too much
    ; 48 KB or 128 KB? (a byte of the header's: written over below)
    ld a,SAVE_PG
    out (P_MAPC),a
    ld a,#55
    ld (#8000+HDR-1),a
    ld a,RD_PAGE0
    out (P_MAPC),a
    ld a,#AA
    ld (#8000+HDR-1),a
    ld a,SAVE_PG
    out (P_MAPC),a
    ld a,(#8000+HDR-1)
    ex af,af'                       ; A' = &55: 128 KB, &AA: 48 KB
    ld a,RAM_HI
    out (P_MAPC),a
    ; added up, then into &82: the header and &8000-(FPS) through &C000
    SUMTIOS
    ld a,SAVE_PG and 7
    out (P_RAMC),a                  ; &82 at &C000 (TI-OS's stack's page
    ld (#C004),hl                   ;   gone for now: nothing pushed)
    ld hl,(TIOS_FPS)
    ld (#C000),hl
    ld de,(TIOS_OPS)
    ld (#C002),de
    ld a,h
    sub #80
    ld b,a
    ld c,l
    ld hl,#8000
    ld de,#C000+HDR
    ldir
    ld a,d                          ; DE: where the second part goes, as
    sub #40                         ;   &8000 will show it
    ld d,a
    xor a
    out (P_RAMC),a                  ; &80 at &C000 again
    ld a,SAVE_PG
    out (P_MAPC),a                  ; &82 at &8000: (OPS)-&FFFF into it
    ld hl,(#8002)                   ; (OPS, from the header)
    xor a
    sub l
    ld c,a
    ld a,0
    sbc a,h
    ld b,a                          ; BC = &10000 - OPS
    ldir
    ld a,RAM_HI
    out (P_MAPC),a                  ; &81 at &8000 again: Lisp's now
    ld hl,res_img
    ld de,RESIDENT
    ld bc,res_len
    ldir
    ld hl,0                         ; TI-OS's state, read after the copies
    add hl,sp                       ;   (nothing in them changed it)
    ld (RS_OSSP),hl
    ld (RS_OSIY),iy
    in a,(P_SPEED)
    and 3
    ld (RS_SPEED),a
    in a,(P_USBLMASK)
    ld (RS_USB),a
    in a,(P_USBPIE)
    ld (RS_USB+1),a
    ld hl,ld_exit
    ld (RS_EXIT),hl
    ex af,af'
    ld b,0                          ; the RAM disc: &84-&87 with 128 KB,
    cp #55                          ;   none with 48 KB
    jr nz,.nord
    ld b,RD_BLOCKS
.nord:
    ld hl,RS_RDN
    ld (hl),b
    inc hl
    ld a,b
    or a
    jr z,.rdx
    ld a,RD_PAGE0
.r:
    ld (hl),a
    inc a
    inc hl
    djnz .r
.rdx:
    in a,(P_MAPA)
    ld (RS_APP),a                   ; this page: the app's first
    ld hl,RS_SEGS                   ; the pages below it: the six images
    ld b,8                          ;   (banks 0-5), page A, page B
.p:
    dec a
    ld (hl),a
    inc hl
    djnz .p
    jp RS_BOOT

;; ld_full: TI-OS uses more than Lisp can keep; HL = how much more. Said,
;; and back to TI-OS, which is untouched.
ld_full:
    push hl
    ei
    bcall _ClrLCDFull
    bcall _HomeUp
    ld hl,ld_m_full
    call ld_puts
    pop hl
    inc hl                          ; (at least one byte)
    bcall _DispHL
    ld hl,ld_m_full2
    call ld_puts
    bcall _GetKey
    bjump _JForceCmdNoChar
ld_m_full:  db "CPC Lisp needs  more RAM free:  archive/delete",0
ld_m_full2: db " bytes; then    try again.",0

ld_puts:
    ld a,(hl)
    or a
    ret z
    bcall _PutC
    inc hl
    jr ld_puts

;; ld_exit: from RS_QUIT, interrupts off, in mode 0: this page at &4000,
;; Lisp's &81 at &8000 and &80 at &C000. TI-OS's notes into registers, its
;; RAM copied back from &82 (the second part through &8000, then the first
;; through &C000) and added up against the sum the header kept; then its
;; stack, IY, speed, USB masks, interrupt; the LCD as TI-OS drives it; the
;; home screen.
ld_exit:
    ld ix,(RS_OSSP)
    ld iy,(RS_OSIY)
    ld a,(RS_SPEED)
    ld b,a
    ld a,(RS_USB)
    ld c,a
    ld a,(RS_USB+1)
    ld d,a
    exx                             ; (kept there through the copies)
    ld a,SAVE_PG
    out (P_MAPC),a                  ; &82 at &8000: the second part back
    ld hl,(#8000)                   ; FPS: the second part follows the
    ld a,h                          ;   first
    sub #80
    ld h,a
    ld de,#8000+HDR
    add hl,de
    ld de,(#8002)                   ; OPS
    xor a
    sub e
    ld c,a
    ld a,0
    sbc a,d
    ld b,a                          ; BC = &10000 - OPS
    ldir
    ld a,RAM_HI
    out (P_MAPC),a                  ; &81 at &8000 again
    ld a,SAVE_PG and 7
    out (P_RAMC),a                  ; &82 at &C000: the first part back
    ld hl,(#C000)                   ; FPS
    ld a,h
    sub #80
    ld b,a
    ld c,l
    ld hl,#C000+HDR
    ld de,#8000
    ldir
    ld hl,(#C004)                   ; the sum at the start: in I and A'
    ld a,h
    ld i,a
    ld a,l
    ex af,af'
    xor a
    out (P_RAMC),a                  ; &80 at &C000 again
    SUMTIOS                         ; is it what it was? (in TI-OS's RAM
    ld sp,ix                        ;   now: FPS, OPS where TI-OS keeps
    ld a,i                          ;   them)
    cp h
    jr nz,ld_bad
    ex af,af'
    cp l
    jr nz,ld_bad
    exx                             ; TI-OS's speed, USB masks
    ld a,b
    out (P_SPEED),a
    ld a,c
    out (P_USBLMASK),a
    ld a,d
    out (P_USBPIE),a
    im 1
    ld a,PM_TIOS
    out (P_INTST),a
    call lcd_wait
    ld a,LCD_8BIT
    out (P_LCDCMD),a
    call lcd_wait
    ld a,LCD_XINC
    out (P_LCDCMD),a
    ld a,#0B                        ; TI-OS's interrupts: ON, timer 1
    out (P_INTMASK),a
    ei
    bcall _ClrLCDFull
    bjump _JForceCmdNoChar

;; ld_bad: TI-OS's RAM did not come back as it was: rather than hand it
;; to TI-OS, a black bar across the top of the screen, and a halt (a
;; battery out and in starts the calculator afresh)
ld_bad:
    call lcd_wait
    ld a,LCD_8BIT
    out (P_LCDCMD),a
    call lcd_wait
    ld a,LCD_YINC
    out (P_LCDCMD),a
    ld c,0
.r:
    call lcd_wait
    ld a,LCD_ROW
    add a,c
    out (P_LCDCMD),a
    call lcd_wait
    ld a,LCD_COL
    out (P_LCDCMD),a
    ld b,12
.b:
    call lcd_wait
    ld a,#FF
    out (P_LCDDAT),a
    djnz .b
    inc c
    ld a,c
    cp 8
    jr c,.r
    di
    ld a,#08                        ; no interrupts, but bit 3: a halt
    out (P_INTMASK),a               ;   keeps the screen on
    halt

lcd_wait:
    in a,(P_LCDCMD)
    rla
    jr c,lcd_wait
    ret

res_img:
    incbin "RESIDENT.BIN"
res_len equ $-res_img
    print "loader page: ",$-#4000," bytes"
    defs #8000-$,#FF
