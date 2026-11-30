;; CPC Lisp -- the TI-84 Plus app's first page: the app header, the loader
;; and the way back to TI-OS. TI-OS starts an app on its first page at
;; &4000 (memory mode 0), right after the header's 80 7F field. The app's
;; other pages lie below this one: the six images, then machine pages A
;; and B (firmware.asm: AP_*). Lisp's RAM is TI-OS's own &80 and &81 (only
;; &81 may run code), so the loader
;;   - notes TI-OS's stack, IY, CPU speed and USB masks, and where the app
;;     is, in registers (the alternate set and IX: LDIR leaves them);
;;   - copies TI-OS's &81 into &84 (seen at &C000, port 5) and its &80
;;     into &82 (&80 at &C000, &82 at &8000 for the copy);
;;   - puts the resident part (RESIDENT.BIN, below) into &81, fills in its
;;     notes and its table of pages, and jumps to RS_BOOT.
;; (quit) comes back to ld_exit, which copies TI-OS's RAM back: RS_QUIT
;; maps this page at &4000 again.

    include "firmware.asm"
    include "jumps.asm"
    include "memmap.asm"
    include "tios.asm"

;; SUM32K: HL = the bytes of &8000-&FFFF added up. AF, BC, DE lost; no
;; stack used.
macro SUM32K
    ld hl,0
    ld de,#8000
    ld bc,#8000
@l:
    ld a,(de)
    add a,l
    ld l,a
    jr nc,@n
    inc h
@n:
    inc de
    dec bc
    ld a,b
    or c
    jr nz,@l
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
    call ld_sum                     ; TI-OS's RAM added up (no stack used
    ld a,h                          ;   until it is put back: the sum is
    ld i,a                          ;   kept in I and A')
    ld a,l
    ex af,af'
    ld a,SAVE_HI and 7              ; TI-OS's &81 into &84 (at &C000)
    out (P_RAMC),a
    ld hl,#8000
    ld de,#C000
    ld bc,#4000
    ldir
    xor a                           ; its &80 (at &C000) into &82 (at
    out (P_RAMC),a                  ;   &8000)
    ld a,SAVE_LO
    out (P_MAPC),a
    ld hl,#C000
    ld de,#8000
    ld bc,#4000
    ldir
    ld a,RAM_HI
    out (P_MAPC),a                  ; &81 at &8000 again: Lisp's now
    ld hl,res_img
    ld de,RESIDENT
    ld bc,res_len
    ldir
    ld a,i
    ld (RS_SUM+1),a
    ex af,af'
    ld (RS_SUM),a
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
    in a,(P_MAPA)
    ld (RS_APP),a                   ; this page: the app's first
    ld c,a
    ld a,c                          ; the pages below this one: the six
    ld hl,RS_SEGS                   ;   images (banks 0-5), page A, page B
    ld b,8
.p:
    dec a
    ld (hl),a
    inc hl
    djnz .p
    ld hl,RS_RDN                    ; the RAM disc: &85-&87
    ld (hl),RD_BLOCKS
    inc hl
    ld a,RD_PAGE0
    ld b,RD_BLOCKS
.r:
    ld (hl),a
    inc a
    inc hl
    djnz .r
    jp RS_BOOT

;; ld_exit: from RS_QUIT, interrupts off, in mode 0: this page at &4000,
;; Lisp's &81 at &8000 and &80 at &C000. TI-OS's notes into registers,
;; its RAM copied back (&84 into &81, &82 into &80) and checked against
;; the sum taken at the start, then its stack, IY, speed, USB masks,
;; interrupt; the LCD as TI-OS drives it; the home screen.
ld_exit:
    ld ix,(RS_OSSP)
    ld iy,(RS_OSIY)
    ld a,(RS_SPEED)
    ld b,a
    ld a,(RS_USB)
    ld c,a
    ld a,(RS_USB+1)
    ld d,a
    ld hl,(RS_SUM)
    exx                             ; (kept there through the copies)
    ld a,SAVE_HI and 7              ; &84 (at &C000) into &81
    out (P_RAMC),a
    ld hl,#C000
    ld de,#8000
    ld bc,#4000
    ldir
    xor a                           ; &82 (at &8000) into &80 (at &C000)
    out (P_RAMC),a
    ld a,SAVE_LO
    out (P_MAPC),a
    ld hl,#8000
    ld de,#C000
    ld bc,#4000
    ldir
    ld a,RAM_HI
    out (P_MAPC),a                  ; TI-OS's &81 at &8000
    SUM32K                          ; is it what it was? (no call: the
    ld sp,ix                        ;   stack is in the RAM just put back)
    exx
    push hl                         ; (the sum at the start)
    exx
    pop de
    or a
    sbc hl,de
    exx
    jr nz,ld_bad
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

;; ld_sum: -> HL = TI-OS's RAM added up, the bytes of &8000-&FFFF (mode 0:
;; &81 and &80). AF, BC, DE lost. (At the start its call pushes onto
;; TI-OS's stack before the sum: the copy keeps that, and the sum after
;; the copy back -- inline, nothing pushed -- sees the same bytes.)
ld_sum:
    SUM32K
    ret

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
