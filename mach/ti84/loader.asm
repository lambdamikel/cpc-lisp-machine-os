;; CPC Lisp -- the TI-84 Plus app's first page: the app header, the loader
;; and the way back to TI-OS. TI-OS starts an app on its first page at
;; &4000 (memory mode 0), right after the header's 80 7F field. The app's
;; other pages lie below this one: the six images, then machine pages A
;; and B (firmware.asm: AP_*). The loader
;;   - notes TI-OS's stack, IY and CPU speed, and where the app is, on
;;     TI-OS's own stack (in RAM &80, seen at &C000 throughout);
;;   - copies the resident part (RESIDENT.BIN, below) into RAM page &83,
;;     seen at &C000 (port 5) for the copy;
;;   - maps &83 at &8000 (port 7: TI-OS's &81 goes, kept as it was), fills
;;     in the resident part's table of pages and its notes, and jumps to
;;     RS_BOOT.
;; (quit) comes back to ld_exit: RS_QUIT maps this page at &4000 again.

    include "firmware.asm"
    include "jumps.asm"
    include "memmap.asm"
    include "tios.asm"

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
    ld hl,0
    add hl,sp                       ; TI-OS's stack pointer
    in a,(P_SPEED)
    and 3
    ld b,a                          ; its speed
    in a,(P_MAPA)
    ld c,a                          ; this page: the app's first
    push iy
    push hl
    push bc
    ld a,RAM_HI and 7               ; &83 at &C000 for the copy (the stack
    out (P_RAMC),a                  ;   just pushed is &80's: untouched)
    ld hl,res_img
    ld de,#C000+(RESIDENT-#8000)
    ld bc,res_len
    ldir
    xor a
    out (P_RAMC),a                  ; &80 at &C000 again
    ld a,RAM_HI
    out (P_MAPC),a                  ; &83 at &8000: TI-OS's &81 goes
    pop bc
    ld a,c
    ld (RS_APP),a
    ld a,b
    ld (RS_SPEED),a
    pop hl
    ld (RS_OSSP),hl
    pop hl
    ld (RS_OSIY),hl
    ld hl,ld_exit
    ld (RS_EXIT),hl
    ld a,c                          ; the pages below this one: the six
    ld hl,RS_SEGS                   ;   images (banks 0-5), page A, page B
    ld b,8
.p:
    dec a
    ld (hl),a
    inc hl
    djnz .p
    ld hl,RS_RDN                    ; the RAM disc: &84-&87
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
;; &83 at &8000, TI-OS's &80 at &C000. TI-OS's &81 back at &8000 (its
;; variables), then its stack, IY, speed, interrupt; the LCD as TI-OS
;; drives it; the home screen.
ld_exit:
    ld a,(RS_SPEED)
    ld c,a
    ld hl,(RS_OSIY)
    push hl
    pop iy
    ld hl,(RS_OSSP)                 ; (all read before &83 goes)
    ld a,RAM_TIOS1
    out (P_MAPC),a                  ; &81 at &8000 again
    ld sp,hl
    ld a,c
    out (P_SPEED),a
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
