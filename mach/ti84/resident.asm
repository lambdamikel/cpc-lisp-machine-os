;; CPC Lisp -- the TI-84 Plus's resident part: what must be seen whatever
;; image or machine page is at &C000. In RAM page &81 at &8000 (the only
;; RAM page where code may run), there for good; the loader (loader.asm,
;; the app's first page) puts it there.
;;
;;   SYS_BANK    C = a bank (0-5) -> C = the one before (AF, B lost)
;;   SYS_CURBANK -> A = the bank at &C000
;;   RS_XFER     A = a RAM page; carry set: BC bytes from Lisp's RAM at HL
;;               to the page at DE (WINDOW's addresses, &C000-), clear: from
;;               the page at HL to RAM at DE (the RAM disc's way to its
;;               pages, far arrays')
;;   RS_QUIT     back to TI-OS
;;   RS_BOOT     the start, once the loader has put everything in place
;;   JB          the jumpblock: entry k is "call mfar : db 2k" (jumps.asm)
;;
;; Port 7 cannot be read back reliably here: RS_P3 says what &C000 shows,
;; and anything that changes it writes RS_P3 first, so an interrupt between
;; the two puts back the new one.
;;
;; THE INTERRUPT (IM 2, 512 a second: hardware timer 1, port 4): every
;; vector of the table at &B900 points at &B8B8, a jump to r_int. It is
;; answered by writing port 3 (0, then INT_LISP again). The clock: 300/512
;; of 1/300 s a tick, by a 16-bit fraction (RS_FRAC). Every tenth tick the
;; keys: machine page A's tick, the page mapped at &C000 for it, then what
;; was there again.
;;
;; A call to entry k lands on "call mfar": mfar takes the byte after it
;; (and drops that return), maps machine page A at &C000, finds the routine
;; in its table (MTAB; bit 14 clear: in page B, which it maps instead),
;; calls it with every register as the caller left it, maps back what was
;; there and returns to the caller, every register as the routine left it.
;; Machine routines may call the jumpblock too: that is how one page
;; reaches the other.

    include "firmware.asm"
    include "jumps.asm"
    include "memmap.asm"

IM2_TAB     equ #B900           ; the interrupt's table, 257 bytes,
IM2_JP      equ #B8B8           ;   each &B8: the vector's jump

    org RESIDENT
    jp r_bank                   ; SYS_BANK
    jp r_curbank                ; SYS_CURBANK
    jp r_xfer                   ; RS_XFER
    jp r_quit                   ; RS_QUIT
    jp r_boot                   ; RS_BOOT
    assert $ == RS_P3
    db 0                        ; RS_P3
    db 0                        ; RS_BANK
    dw 0,0                      ; RS_FRAMES
    db 0                        ; RS_HOOK
    db 100                      ; RS_HZ
    db 0                        ; RS_QUITF
    db 10                       ; RS_TK
    dw 0                        ; RS_FRAC
    assert $ == RS_SEGS
    defs 8,0                    ; RS_SEGS (the loader's)
    assert $ == RS_RDN
    db 0                        ; RS_RDN (the loader's)
    defs RD_MAX,0               ; RS_RD
    assert $ == RS_HARN
    db 0                        ; RS_HARN (the harness's)
    dw 0                        ; RS_OSSP (the loader's)
    dw 0                        ; RS_OSIY
    db 0                        ; RS_APP
    db 0                        ; RS_SPEED
    dw 0                        ; RS_EXIT
    dw 0                        ; RS_USB
    dw 0                        ; RS_SUM
    db 0                        ; RS_TONEON
mf_hl:      dw 0                ; mfar's, while it finds the routine
mf_prev:    db 0
mf_tgt:     dw 0
rx_page:    db 0                ; r_xfer's
rx_prev:    db 0
    assert $ <= RS_TONE

    defs RS_TONE-$,0
    jp r_tone                   ; RS_TONE
    assert $ == JB
    include "jumptab.inc"

;; mfar: the jumpblock's way into a machine page (above)
mfar:
    ld (mf_hl),hl
    pop hl                      ; HL -> the entry's byte
    push af
    ld a,(RS_P3)
    ld (mf_prev),a
    ld a,(SEG_A)
    ld (RS_P3),a
    out (P_MAPC),a
    ld a,(hl)
    ld l,a
    ld h,MTAB >> 8              ; HL -> the table's word for the entry
    ld a,(hl)
    inc hl
    ld h,(hl)
    ld l,a
    bit 6,h
    jr nz,.a
    set 6,h                     ; a routine of page B's
    ld a,(SEG_B)
    ld (RS_P3),a
    out (P_MAPC),a
.a:
    ld (mf_tgt),hl
    ld a,(mf_prev)
    ld h,a
    pop af                      ; the caller's AF; its return next
    push hl                     ; under it, what was mapped
    ld hl,(mf_hl)
    call .go
    ex (sp),hl                  ; H = what was mapped
    push af
    ld a,h
    ld (RS_P3),a
    out (P_MAPC),a
    pop af
    pop hl
    ret
.go:
    push hl
    ld hl,(mf_tgt)
    ex (sp),hl
    ret

;; SYS_CURBANK: -> A = the bank at &C000
r_curbank:
    ld a,(RS_BANK)
    ret

;; SYS_BANK: C = a bank, 0-5 (the core 0) -> it at &C000, C = the one
;; before. (Called from RAM: the trampoline.)
r_bank:
    ld a,(RS_BANK)
    ld b,a
    ld a,c
    ld (RS_BANK),a
    push hl
    ld hl,RS_SEGS
    add a,l
    ld l,a
    ld a,(hl)
    pop hl
    ld (RS_P3),a
    out (P_MAPC),a
    ld c,b
    ret
    assert (RS_SEGS and #FF) <= #F8     ; (one page: r_bank adds to L)

;; RS_XFER: (above) straight between Lisp's RAM (&4000-&BFFF, always
;; seen) and the page at &C000. AF, BC lost; HL, DE past what was copied.
r_xfer:
    ld (rx_page),a
    push af                     ; (the carry: the direction)
    ld a,(RS_P3)
    ld (rx_prev),a
    ld a,(rx_page)
    ld (RS_P3),a
    out (P_MAPC),a
    pop af
    ld a,b
    or c
    jr z,.back
    ldir
.back:
    ld a,(rx_prev)
    ld (RS_P3),a
    out (P_MAPC),a
    ret

;; the interrupt (above). IY and the alternate registers are not touched.
r_int:
    push af
    in a,(P_USBINT)
    and #1F
    cp #1F
    call nz,r_usb               ; USB's: answered, switched off again
    in a,(P_INTST)
    and 2                       ; timer 1?
    jr z,.ack
    push hl
    ld hl,(RS_FRAC)             ; the clock: 300/512 of a unit a tick
    ld a,l
    add a,#00
    ld l,a
    ld a,h
    adc a,#96                   ; 38400 = &9600
    ld h,a
    ld (RS_FRAC),hl
    jr nc,.k
    ld hl,(RS_FRAMES)
    inc hl
    ld (RS_FRAMES),hl
    ld a,h
    or l
    jr nz,.k
    ld hl,(RS_FRAMES+2)
    inc hl
    ld (RS_FRAMES+2),hl
.k:
    ld a,(RS_TONEON)            ; a tone playing: no key scan (it would
    or a                        ;   hold a half wave up 2000 T-states:
    jr nz,.done                 ;   a buzz); RS_TONE reads ON itself
    ld hl,RS_TK
    dec (hl)
    jr nz,.done
    ld (hl),10
    ld a,(RS_P3)
    push af
    push bc
    push de
    push ix
    ld a,(SEG_A)
    ld (RS_P3),a
    out (P_MAPC),a
    call P_TICK                 ; page A: the keys
    pop ix
    pop de
    pop bc
    pop af
    ld (RS_P3),a
    out (P_MAPC),a
.done:
    pop hl
.ack:
    xor a                       ; answered: every source off, then on
    out (P_INTMASK),a
    ld a,INT_LISP
    out (P_INTMASK),a
    pop af
    ei
    ret

;; r_usb: any USB event answered, USB's interrupts off. AF lost.
r_usb:
    in a,(#82)
    in a,(#84)
    in a,(#86)
    in a,(P_USBLINE)
    xor a
    out (P_USBLMASK),a
    out (P_USBPIE),a
    ret

;; rb_mark: A = a byte column (0-11) -> 8 pixels at the bottom of the
;; screen, the start's progress (so a start that hangs on the calculator
;; says how far it came). All but AF kept.
rb_mark:
    push bc
    ld b,a
    ld c,LCD_8BIT
    call .cmd
    ld c,LCD_XINC
    call .cmd
    ld c,LCD_ROW+63
    call .cmd
    ld a,b
    add a,LCD_COL
    ld c,a
    call .cmd
.w2:
    in a,(P_LCDCMD)
    rla
    jr c,.w2
    ld a,#FF
    out (P_LCDDAT),a
    pop bc
    ret
.cmd:
    in a,(P_LCDCMD)
    rla
    jr c,.cmd
    ld a,c
    out (P_LCDCMD),a
    ret

;; RS_TONE: BC = a tone period (the AY's, as the CPC's sound gives it: a
;; 1 MHz AY's, 62500/BC Hz), DE = the frame (RS_FRAMES' low word) the note
;; ends at, IX -> any byte in RAM (the loop reads it to pass time) -> the
;; link port's two lines toggled every half period till then, or till ON
;; is pressed (port 4), then let go: a square wave for an earphone at the
;; 2.5 mm jack. Half a period is BC * 120 T-states at 15 MHz -- the loop
;; below is 120 exactly -- so it runs here, in RAM: flash's wait states
;; would make every note flat. The interrupt counts the time meanwhile but
;; scans no keys (RS_TONEON). AF, BC, HL lost.
r_tone:
    ld a,1
    ld (RS_TONEON),a
    ld h,3                      ; the lines' next state
.half:
    ld a,h
    out (P_LINK),a
    xor 3
    ld h,a
    push bc
.w:
    ld a,(ix+0)                 ; 19 x 4: time, nothing else
    ld a,(ix+0)
    ld a,(ix+0)
    ld a,(ix+0)
    nop                         ; 4 x 5
    nop
    nop
    nop
    nop
    dec bc                      ; 6
    ld a,b                      ; 4
    or c                        ; 4
    jp nz,.w                    ; 10: 120 in all
    pop bc
    in a,(P_INTST)
    and 8
    jr z,.end                   ; ON down
    ld a,(RS_FRAMES)            ; the time up? (frames - end, its sign)
    sub e
    ld a,(RS_FRAMES+1)
    sbc a,d
    jp m,.half
.end:
    xor a
    out (P_LINK),a
    ld (RS_TONEON),a
    ret

;; RS_QUIT: back to TI-OS. From mode 1 to mode 0 without losing the code
;; under us: &C000 shows &81 too (the mirror), so mode 0's &8000 (port 7)
;; is still this page; then &80 at &C000 (port 5) and the app's first page
;; at &4000, whose code (RS_EXIT) copies TI-OS's RAM back and puts the
;; rest of its state back.
r_quit:
    di
    xor a
    out (P_INTMASK),a
    ld a,RAM_HI
    ld (RS_P3),a
    out (P_MAPC),a
    ld a,PM_TIOS
    out (P_INTST),a             ; mode 0: &4000 &80, &8000 &81, &C000 port 5
    xor a
    out (P_RAMC),a              ; &C000: &80
    ld a,(RS_APP)
    out (P_MAPA),a              ; &4000: the app's first page
    ld hl,(RS_EXIT)
    jp (hl)

res_end:
    print "resident part: ",res_end-RESIDENT," bytes, to ",{hex}res_end

;; RS_BOOT: from the loader, interrupts off, in mode 0 with this page at
;; &8000 (port 7), TI-OS's RAM put aside and its state noted (RS_OSSP...):
;; the interrupt's
;; table, mode 1 with Lisp's RAM, 15 MHz, the machine pages set up, the
;; interrupt on, the core started.
r_boot:
    di
    ld sp,HEAP_END
    xor a
    call rb_mark                ; 1: here
    call r_usb                  ; USB's interrupts off (TI-OS's masks:
                                ;   the loader noted them)
    ld a,1
    call rb_mark                ; 2: USB quiet
    ld hl,IM2_TAB
    ld (hl),IM2_JP >> 8
    ld de,IM2_TAB+1
    ld bc,256
    ldir
    ld a,#C3
    ld (IM2_JP),a
    ld hl,r_int
    ld (IM2_JP+1),hl
    ld a,IM2_TAB >> 8
    ld i,a
    im 2
    ld a,RAM_LO
    out (P_MAPA),a              ; mode 0 still: &4000 = &80
    ld a,RAM_HI
    ld (RS_P3),a
    out (P_MAPC),a              ; &8000 = &81, as it is
    ld a,PM_LISP
    out (P_INTST),a             ; mode 1: &80, &81, &C000 = port 7 (&81)
    ld a,1
    out (P_SPEED),a             ; 15 MHz
    ld a,2
    call rb_mark                ; 3: mode 1, 15 MHz
    ld hl,0
    ld (RS_FRAMES),hl
    ld (RS_FRAMES+2),hl
    ld (RS_FRAC),hl
    xor a
    ld (RS_QUITF),a
    ld (RS_HOOK),a
    ld (RS_BANK),a
    ld a,10
    ld (RS_TK),a
    ld a,(SEG_B)                ; page B sets itself up,
    ld (RS_P3),a
    out (P_MAPC),a
    call P_INIT
    ld a,3
    call rb_mark                ; 4: page B ready
    ld a,(SEG_A)                ;   then page A
    ld (RS_P3),a
    out (P_MAPC),a
    call P_INIT                 ; (the screen cleared: the marks gone)
    di
    ld a,(RS_SEGS)              ; bank 0: the core
    ld (RS_P3),a
    out (P_MAPC),a
    xor a
    out (P_INTMASK),a
    ld a,INT_LISP
    out (P_INTMASK),a
    ei
    jp #C006                    ; the core's start
boot_end:
    print "resident part with its start: ",boot_end-RESIDENT," bytes, to ",{hex}boot_end
    assert boot_end <= IM2_JP
