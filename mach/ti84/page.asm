;; CPC Lisp -- the TI-84 Plus's machine pages: the routines behind the
;; machine interface (mach/README.md has their contracts). Two flash pages
;; of the app, seen at &C000 while one of their routines runs -- in place
;; of the image that called (the resident part, resident.asm, maps them for
;; each call through the jumpblock, and the image back after): page A
;; (SEG_A) the screen, the keys, graphics and the interrupt's keys; page B
;; (SEG_B, pageb.asm) files, floats, sound and the RAM disc. They are
;; flash: their variables are in Lisp's RAM (PVARS, firmware.asm; page A's
;; from PV_A, B's from PV_B). One image of 32 KB, LISPM.ROM: page A, then
;; page B. (A routine here never reads the caller's image: whatever it is
;; handed is in Lisp's RAM.)
;;
;; THE SCREEN is the T6A04 LCD, 96 by 64, in 24 columns and 10 rows of four
;; by six (font.inc, tools/ti84/mkfont.py: glyphs of three by five), the
;; bottom four pixel rows spare. A copy of it is kept in RAM (SCRBUF: 12 bytes a
;; pixel row), so a character or a pixel is changed there and the changed
;; bytes written to the LCD; a scroll moves SCRBUF up a character row and
;; writes it all. The console works as the CPC's text VDU does, as far as
;; the Lisp asks (the PCW's page is the pattern): a cursor that may stand
;; one past the last column until the next character wraps, a roll count
;; that goes down by one each scroll, the CPC's controls 7-13, 30 and 31. A
;; copy of the characters (the shadow) is what CON_RDCH reads. Under the
;; test harness everything printed also passes t_out, where ti84run takes
;; it (an execution breakpoint: C is the character).
;;
;; GRAPHICS are the screen's pixels, from the CPC's logical 640 by 400: a
;; pixel is 20/3 units across and 25/4 high. One colour: a pen darkens a
;; pixel, pen 0 clears it.

    include "firmware.asm"
    include "jumps.asm"
    include "memmap.asm"

VCOLS       equ 24
VROWS       equ 10
CELLH       equ 6               ; a character's pixel rows
FBW         equ 12              ; bytes a pixel row
SCRW        equ 96
SCRH        equ 64

PV_PTR = PV_A
    PVARS
PA_BUF:     defs 256            ; the harness's paste (256-aligned: PV_A)
SCRBUF:         defs FBW*SCRH       ; the screen's copy
SHADOW:     defs VCOLS*VROWS    ; the characters on it
FILL_STK:   defs 512            ; flood-fill's stack, 128 entries of 4
FILL_END:
PA_LEN:     db 0                ; the harness's paste: its length,
PA_POS:     db 0                ;   the next one's index,
PA_REC:     db 0                ;   n+1: from byte n into the transcript
c_col:      db 0                ; 0-23, or 24: past the end
c_row:      db 0                ; 0-9
c_roll:     db 0                ; down by one a scroll
c_sys:      db 0                ; the cursor on (CON_CURON)
c_usr:      db 0                ;   and enabled (CON_CURENA)
c_drawn:    db 0                ; it is on the screen (the cell inverted)
c_esc:      db 0                ; 31 (locate): bytes still to come
c_parm:     db 0                ;   the column, when the row comes
c_echo:     db 0                ; 1: the harness gets it all too (t_out)
c_scrl:     db 0                ; scrolls since a key was read (the pager)
c_pen:      db 0                ; the text pen, 0 or 1 (pixels dark)
c_paper:    db 0                ;   and paper
c_inks:     defs 16             ; (VID_INK's)
d_pm:       db 0                ; the pen's pixels (0 or &FF),
d_qm:       db 0                ;   the paper's,
d_px:       db 0                ;   and the two XORed (d_cell)
k_back:     db 0                ; KEY_UNREAD's character, 0 if none
k_raw:      defs 7              ; the keyboard as last read, 1 = down
k_on:       db 0                ; ON down
k_last:     db 0                ; the key held, or &FF
k_cnt:      db 0                ;   ticks until it repeats
k_mod:      db 0                ; 0, 1 2ND, 2 ALPHA, 3 ALPHA twice (small)
k_lock:     db 0                ; 1: ALPHA locked (2ND ALPHA)
k_ind:      db 0                ; the mark that says so: 0 none, 1 2ND,
k_shown:    db 0                ;   2 ALPHA, 3 small, 4 locked; and drawn
k_in:       db 0                ; the queue: where the next goes in,
k_out:      db 0                ;   where the next comes out
k_q:        defs 16
g_x:        dw 0                ; graphics: where the last one ended,
g_y:        dw 0
g_ox:       dw 0                ;   the origin,
g_oy:       dw 0
g_pen:      db 0                ;   1 draws, 0 erases,
g_ink:      db 0                ;   ink-mode: 0 plain, 1 XOR, 2 AND, 3 OR
g_row:      db 0                ; g_cell's pixel row,
g_bcol:     db 0                ;   and byte column
l_x0:       dw 0                ; a line: from,
l_y0:       dw 0
l_x1:       dw 0                ;   to (pixels),
l_y1:       dw 0
l_dx:       dw 0
l_dy:       dw 0
l_sx:       dw 0
l_sy:       dw 0
l_err:      dw 0
ff_t:       db 0                ; the area's colour
ff_up:      db 0                ; a run above noted, and not ended yet
ff_dn:      db 0                ;   below
pva_top:
    PCODE
    assert pva_top <= PV_A_END
    assert (PA_BUF and #FF) == 0

    org #C000,#4000             ; (LISPM.ROM: page A, then page B)
    assert $ == P_INIT
    jp m_init                   ; rs_boot calls this once
    assert $ == P_TICK
    jp m_tick                   ; the interrupt
    ;; t_out: under the harness, every character printed passes here, C
    ;; the character (ti84run's breakpoint)
t_out:
    ret
    db "TI-84 PLUS MACHINE PAGE A",0
    defs MTAB-$,0
    include "mtab.inc"

;; ---------------------------------------------------------------------------
;; STATE

;; m_init: from rs_boot, once (the interrupts off)
m_init:
    ld hl,PV_A                  ; the variables zero
    ld de,PV_A+1
    ld bc,pva_top-PV_A-1
    ld (hl),0
    ldir
    ld a,(RS_HARN)              ; the harness, if it said so
    ld (c_echo),a
    ld a,1
    ld (c_usr),a
    ld (g_pen),a
    ld (c_pen),a
    ld hl,c_inks                ; the CPC's: ink 0 blue, 1 bright yellow...
    ld (hl),1
    inc hl
    ld (hl),24
    call c_colours
    call k_init
    call v_init
    di
    ret

;; m_tick: the interrupt's work, some 51 times a second, from the resident
;; part (AF, BC, DE, HL, IX saved there): the keys. (The clock is the
;; resident part's.) IY and the alternate registers are not touched.
m_tick:
    jp k_tick

;; ---------------------------------------------------------------------------
;; THE LCD

;; lcd_wait: until the LCD is not busy. All kept but AF.
lcd_wait:
    in a,(P_LCDCMD)
    rla
    jr c,lcd_wait
    ret
;; lcd_cmd: A = a command. lcd_dat: A = a byte of data. All kept but F.
lcd_cmd:
    push af
    call lcd_wait
    pop af
    out (P_LCDCMD),a
    ret
lcd_dat:
    push af
    call lcd_wait
    pop af
    out (P_LCDDAT),a
    ret
;; lcd_at: B = a byte column (0-11), C = a pixel row -> the LCD's pointer
;; there. All kept but AF.
lcd_at:
    ld a,c
    add a,LCD_ROW
    call lcd_cmd
    ld a,b
    add a,LCD_COL
    jp lcd_cmd

;; lcd_rows: C = the first pixel row, B = how many -> those rows of SCRBUF to
;; the LCD, a row at a time, the column going right. AF, BC, DE, HL lost.
lcd_rows:
    ld a,LCD_YINC
    call lcd_cmd
.r:
    push bc
    ld l,c
    ld h,0
    call fb_row                 ; HL = the row's first byte
    ld b,0
    call lcd_at
    ld b,FBW
.b:
    ld a,(hl)
    call lcd_dat
    inc hl
    djnz .b
    pop bc
    inc c
    djnz .r
    ld a,LCD_XINC
    jp lcd_cmd

;; fb_row: HL = a pixel row -> HL = its first byte in SCRBUF. DE lost.
fb_row:
    add hl,hl                   ; 2
    add hl,hl                   ; 4
    ld d,h
    ld e,l
    add hl,hl                   ; 8
    add hl,de                   ; 12
    ld de,SCRBUF
    add hl,de
    ret
    assert FBW == 12

;; v_init: the LCD as Lisp drives it, SCRBUF and the screen clear
v_init:
    ld a,LCD_8BIT
    call lcd_cmd
    ld a,LCD_XINC
    call lcd_cmd
    ld a,LCD_ZADDR
    call lcd_cmd
    ld a,LCD_ON
    call lcd_cmd
    jp c_clear

;; ---------------------------------------------------------------------------
;; DRAWING A CHARACTER

;; c_colours: d_pm, d_qm, d_px from the pen and paper
c_colours:
    ld a,(c_pen)
    call .m
    ld (d_pm),a
    ld b,a
    ld a,(c_paper)
    call .m
    ld (d_qm),a
    xor b
    ld (d_px),a
    ret
.m:
    or a
    ret z
    ld a,#FF
    ret

;; d_cell: A = a character, B = column, C = row -> drawn there, as the pen
;; and paper say, into SCRBUF and on the LCD: a pixel is the pen's where the
;; glyph has one, the paper's elsewhere -- (glyph AND d_px) XOR d_qm, d_px
;; being d_pm XOR d_qm. BC kept; AF, DE, HL, IX lost.
d_cell:
    sub 32
    jr c,.q
    cp 96
    jr c,.ok
.q:
    ld a,'?'-32
.ok:
    ld l,a
    ld h,0
    add hl,hl
    ld d,h
    ld e,l
    add hl,hl
    add hl,de                   ; * 6
    ld de,font
    add hl,de
    push hl
    pop ix                      ; IX = the glyph
    push bc
    call d_addr                 ; HL = the first byte in SCRBUF, E = the mask
    ld c,CELLH
.row:
    ld a,(ix+0)
    bit 0,b
    jr z,.even
    rrca
    rrca
    rrca
    rrca
.even:
    ld d,a
    ld a,(d_px)
    and d
    ld d,a
    ld a,(d_qm)
    xor d
    and e                       ; the cell's new pixels
    ld d,a
    ld a,e
    cpl
    and (hl)
    or d
    ld (hl),a
    inc ix
    ld a,l
    add a,FBW
    ld l,a
    jr nc,.n
    inc h
.n:
    dec c
    jr nz,.row
    pop bc
    ; and to the LCD
;; d_show: B = column, C = row -> the cell's six bytes from SCRBUF to the LCD.
;; BC kept; AF, DE, HL lost.
d_show:
    push bc
    call d_addr                 ; HL, A = the top pixel row
    ld c,a
    srl b                       ; the byte column
    push hl
    call lcd_at
    pop hl
    ld b,CELLH
.l:
    ld a,(hl)
    call lcd_dat
    ld a,l
    add a,FBW
    ld l,a
    jr nc,.m
    inc h
.m:
    djnz .l
    pop bc
    ret

;; d_addr: B = column, C = row -> HL = the cell's first byte in SCRBUF, E = its
;; mask (&F0 or &0F), A = its top pixel row. BC kept; D lost.
d_addr:
    ld a,c
    add a,a
    add a,c
    add a,a                     ; row * 6
    push af
    ld l,a
    ld h,0
    call fb_row
    ld a,b
    srl a
    add a,l
    ld l,a
    jr nc,.n
    inc h
.n:
    ld e,#F0
    bit 0,b
    jr z,.e
    ld e,#0F
.e:
    pop af
    ret

;; d_inv: B = column, C = row -> the cell inverted (the cursor). All kept
;; but AF.
d_inv:
    push bc
    push de
    push hl
    call d_addr
    ld d,CELLH
.l:
    ld a,(hl)
    xor e
    ld (hl),a
    ld a,l
    add a,FBW
    ld l,a
    jr nc,.n
    inc h
.n:
    dec d
    jr nz,.l
    call d_show
    pop hl
    pop de
    pop bc
    ret

;; ---------------------------------------------------------------------------
;; CONSOLE

;; c_shadow: B = column, C = row -> HL = their place in the shadow. BC, DE
;; kept.
c_shadow:
    push de
    ld a,c
    add a,a
    add a,c                     ; 3r
    add a,a
    add a,a
    add a,a                     ; 24r
    add a,b
    ld l,a
    ld h,0
    ld de,SHADOW
    add hl,de
    pop de
    ret
    assert VCOLS == 24 && VCOLS*VROWS < 256

;; c_at: -> B = the cursor's column, C = its row
c_at:
    ld a,(c_col)
    ld b,a
    ld a,(c_row)
    ld c,a
    ret

;; c_hide: the cursor off the screen, if it is on it. All kept but AF.
c_hide:
    ld a,(c_drawn)
    or a
    ret z
    xor a
    ld (c_drawn),a
c_xcur:
    push bc
    call c_at
    call d_inv
    pop bc
    ret

;; c_show: the cursor drawn, if it is on and enabled. All kept but AF.
c_show:
    ld a,(c_drawn)
    or a
    ret nz
    ld a,(c_sys)
    or a
    ret z
    ld a,(c_usr)
    or a
    ret z
    ld a,(c_col)
    cp VCOLS
    ret nc
    ld a,1
    ld (c_drawn),a
    jr c_xcur

;; c_echoc: C to the transcript, under the harness. All kept but AF.
c_echoc:
    ld a,(c_echo)
    or a
    ret z
    jp t_out

;; c_put: C = a character, at the cursor; the cursor on. BC, DE, HL, IX
;; corrupt.
c_put:
    ld a,(c_col)
    cp VCOLS
    call nc,c_wrap
    push bc
    call c_at
    call c_shadow
    pop de
    ld (hl),e
    ld a,e
    call d_cell
    ld hl,c_col
    inc (hl)
    ret
c_wrap:
    xor a
    ld (c_col),a
    ; fall through
;; c_lf: down a row, scrolling at the bottom
c_lf:
    ld a,(c_row)
    cp VROWS-1
    jr nc,c_scroll
    inc a
    ld (c_row),a
    ret

;; c_scroll: the screen up a character row: SCRBUF's rows moved up, the bottom
;; row the paper's, all written to the LCD; the shadow likewise. With only
;; ten rows, a scroll that would take off a row printed since a key was
;; last read waits first (c_more), unless the harness is reading
c_scroll:
    push bc
    push de
    push hl
    ld a,(c_echo)
    or a
    jr nz,.go
    ld hl,c_scrl
    inc (hl)
    ld a,(hl)
    cp VROWS
    call nc,c_more
.go:
    ld hl,SCRBUF+FBW*CELLH
    ld de,SCRBUF
    ld bc,FBW*CELLH*(VROWS-1)
    ldir
    ld a,(d_qm)
    ld h,d
    ld l,e
    ld (hl),a
    inc de
    ld bc,FBW*CELLH-1
    ldir
    ld c,0
    ld b,CELLH*VROWS
    call lcd_rows
    ld hl,SHADOW+VCOLS
    ld de,SHADOW
    ld bc,VCOLS*(VROWS-1)
    ldir
    ld h,d
    ld l,e
    inc de
    ld (hl),' '
    ld bc,VCOLS-1
    ldir
    ld hl,c_roll
    dec (hl)
    pop hl
    pop de
    pop bc
    ret

;; c_more: a screen of output has gone by since a key was read: a mark at
;; the bottom right, then any key goes on (it is taken; ON is left for the
;; break: the Lisp sees it next). All kept but AF.
c_more:
    push bc
    push de
    push hl
    ld hl,more_mark
    ld b,FBW-1
    call d_strip
.w:
    call k_indshow
    call m_key_read
    jr c,.key
    halt
    jr .w
.key:
    cp #FC
    call z,m_key_unread
    ld hl,no_mark
    ld b,FBW-1
    call d_strip
    ld a,1
    ld (c_scrl),a
    pop hl
    pop de
    pop bc
    ret
more_mark:  db #1F,#0E,#04,#00  ; a triangle, pointing down
no_mark:    db 0,0,0,0

;; d_strip: HL = four bytes, B = a byte column -> the screen's spare rows
;; (60-63, under the text) there. AF, BC, DE, HL lost.
d_strip:
    push hl
    ld l,SCRH-4
    ld h,0
    push bc
    call fb_row
    pop bc
    ld a,b
    add a,l
    ld l,a
    jr nc,.n
    inc h
.n:
    ex de,hl                    ; DE = the first byte in SCRBUF
    pop hl
    push hl
    ld c,4
.c:
    ld a,(hl)
    ld (de),a
    inc hl
    ld a,e
    add a,FBW
    ld e,a
    jr nc,.m
    inc d
.m:
    dec c
    jr nz,.c
    ld c,SCRH-4
    call lcd_at
    pop hl
    ld b,4
.l:
    ld a,(hl)
    call lcd_dat
    inc hl
    djnz .l
    ret

;; k_indshow: the mark for 2ND and ALPHA, at the bottom left, if it is not
;; the one drawn (the interrupt's keys say which: drawing is left to the
;; reading of keys, never the interrupt). All kept but AF.
k_indshow:
    ld a,(k_ind)
    push hl
    ld hl,k_shown
    cp (hl)
    pop hl
    ret z
    ld (k_shown),a
    push bc
    push de
    push hl
    add a,a
    add a,a
    ld hl,ind_marks
    add a,l
    ld l,a
    jr nc,.n
    inc h
.n:
    ld b,0
    call d_strip
    pop hl
    pop de
    pop bc
    ret
ind_marks:
    db 0,0,0,0                  ; none
    db #40,#E0,#40,#40          ; 2ND: an arrow up
    db #40,#A0,#E0,#A0          ; ALPHA: A
    db #00,#60,#A0,#60          ; small: a
    db #48,#A8,#E8,#A8          ; locked: A and a bar

;; c_clrrow: A = a row -> its pixels the paper's, its shadow blank
c_clrrow:
    push bc
    push de
    push hl
    ld c,a
    push bc
    ld a,c
    add a,a
    add a,c
    add a,a                     ; its first pixel row
    push af
    ld l,a
    ld h,0
    call fb_row
    ld a,(d_qm)
    ld d,h
    ld e,l
    inc de
    ld (hl),a
    ld bc,FBW*CELLH-1
    ldir
    pop af
    ld c,a
    ld b,CELLH
    call lcd_rows
    pop bc
    ld b,0
    call c_shadow
    ld b,VCOLS
.b:
    ld (hl),' '
    inc hl
    djnz .b
    pop hl
    pop de
    pop bc
    ret

;; c_clear: the screen blank (and the spare rows under the text), the
;; cursor home
c_clear:
    ld hl,SCRBUF
    ld de,SCRBUF+1
    ld bc,FBW*SCRH-1
    ld a,(d_qm)
    ld (hl),a
    ldir
    ld c,0
    ld b,SCRH
    call lcd_rows
    ld hl,SHADOW
    ld de,SHADOW+1
    ld bc,VCOLS*VROWS-1
    ld (hl),' '
    ldir
    xor a
    ld (c_col),a
    ld (c_row),a
    ld (c_drawn),a
    ld (c_scrl),a
    ld (k_shown),a              ; (the mark is gone with the rest)
    ret

;; c_setcur: H = column, L = row, from 1 -> the cursor there, kept on the
;; screen (a column one past the last is allowed)
c_setcur:
    ld a,h
    or a
    jr nz,.c1
    inc a
.c1:
    dec a
    cp VCOLS+1
    jr c,.c2
    ld a,VCOLS
.c2:
    ld (c_col),a
    ld a,l
    or a
    jr nz,.r1
    inc a
.r1:
    dec a
    cp VROWS
    jr c,.r2
    ld a,VROWS-1
.r2:
    ld (c_row),a
    ret

;; c_beep: the bell -- there is no sound to make it: the screen flashes
;; (the cursor's cell inverted for a moment)
c_beep:
    push bc
    call c_at
    ld a,b
    cp VCOLS
    jr nc,.x
    call d_inv
    ld bc,#3000
.w:
    dec bc
    ld a,b
    or c
    jr nz,.w
    call c_at
    call d_inv
.x:
    pop bc
    ret

;; CON_PUTC: A = a character, or a control. Every register kept.
m_con_putc:
    push af
    push bc
    push de
    push hl
    push ix
    ld c,a
    call c_echoc
    call c_hide
    ld a,(c_esc)
    or a
    jr nz,.parm
    ld a,c
    cp 32
    jr nc,.char
    cp 13
    jr z,.cr
    cp 10
    jr z,.lf
    cp 8
    jr z,.bs
    cp 9
    jr z,.right
    cp 11
    jr z,.up
    cp 12
    jr z,.cls
    cp 7
    jr z,.bell
    cp 30
    jr z,.home
    cp 31
    jr z,.locate
    jr .done                    ; the rest: nothing
.char:
    call c_put
    jr .done
.cr:
    xor a
    ld (c_col),a
    jr .done
.lf:
    call c_lf
    jr .done
.bs:
    ld a,(c_col)
    or a
    jr z,.done
    dec a
    ld (c_col),a
    jr .done
.right:
    ld a,(c_col)
    cp VCOLS-1
    jr nc,.done
    inc a
    ld (c_col),a
    jr .done
.up:
    ld a,(c_row)
    or a
    jr z,.done
    dec a
    ld (c_row),a
    jr .done
.cls:
    call c_clear
    jr .done
.bell:
    call c_beep
    jr .done
.home:
    xor a
    ld (c_col),a
    ld (c_row),a
    jr .done
.locate:
    ld a,2
    ld (c_esc),a
    jr .done
.parm:
    dec a
    ld (c_esc),a
    jr z,.row
    ld a,c
    ld (c_parm),a               ; the column
    jr .done
.row:
    ld a,(c_parm)
    ld h,a
    ld l,c
    call c_setcur
.done:
    call c_show
    pop ix
    pop hl
    pop de
    pop bc
    pop af
    ret

;; CON_WRCH: A = a character, drawn as it is. Every register kept.
m_con_wrch:
    push af
    push bc
    push de
    push hl
    push ix
    ld c,a
    call c_hide
    call c_put
    call c_show
    pop ix
    pop hl
    pop de
    pop bc
    pop af
    ret

;; CON_RDCH: -> carry and A = the character at the cursor
m_con_rdch:
    ld a,(c_col)
    cp VCOLS
    jr nc,.no
    push bc
    push hl
    call c_at
    call c_shadow
    ld a,(hl)
    pop hl
    pop bc
    scf
    ret
.no:
    or a
    ret

;; CON_GETCUR: -> H = column, L = row, from 1; A = the roll count
m_con_getcur:
    ld a,(c_col)
    inc a
    ld h,a
    ld a,(c_row)
    inc a
    ld l,a
    ld a,(c_roll)
    ret

;; CON_SETCUR: H = column, L = row, from 1
m_con_setcur:
    call c_hide
    call c_setcur
    jp c_show

;; the cursor's two switches. Every register but AF kept.
m_con_curon:
    ld a,1
    ld (c_sys),a
    jp c_show
m_con_curoff:
    call c_hide
    xor a
    ld (c_sys),a
    ret
m_con_curena:
    ld a,1
    ld (c_usr),a
    jp c_show
m_con_curdis:
    call c_hide
    xor a
    ld (c_usr),a
    ret

;; CON_GETWIN: the whole screen -> H, D = columns 0, 23; L, E = rows 0, 9
m_con_getwin:
    ld hl,0
    ld de,(VCOLS-1)*256+VROWS-1
    or a
    ret

;; CON_CLS
m_con_cls:
    push bc
    push de
    push hl
    call c_clear
    call c_show
    pop hl
    pop de
    pop bc
    ret

;; CON_INVERSE: the pen and paper swapped
m_con_inverse:
    push af
    ld a,(c_pen)
    push af
    ld a,(c_paper)
    ld (c_pen),a
    pop af
    ld (c_paper),a
    call c_colours
    pop af
    ret
;; CON_PEN, CON_PAPER: A = a pen: 0 is the paper's ink, any other the pen's
m_con_pen:
    call c_01
    ld (c_pen),a
    jp c_colours
m_con_paper:
    call c_01
    ld (c_paper),a
    jp c_colours
c_01:
    or a
    ret z
    ld a,1
    ret

;; ---------------------------------------------------------------------------
;; VIDEO

;; VID_MODE: one mode only; the screen is cleared, as the CPC's is
m_vid_mode:
    jp m_con_cls

;; VID_INK: A = an ink, B = a colour: one colour here, kept only
m_vid_ink:
    push bc
    push hl
    and 15
    ld c,a
    ld a,b
    ld b,0
    ld hl,c_inks
    add hl,bc
    ld (hl),a
    pop hl
    pop bc
    ret

;; VID_BORDER: B = a colour: there is no border to colour
m_vid_border:
    ret

;; VID_FRAME: until the next frame (1/50 s: six ticks of the clock)
m_vid_frame:
    push bc
    push hl
    ld a,(RS_FRAMES)
    add a,6
    ld b,a
    ld hl,RS_FRAMES
.w:
    ld a,(hl)
    sub b
    jp m,.w
    pop hl
    pop bc
    ret

;; VID_FILLBOX: A = the paper (VID_PAPER), H, D = columns, L, E = rows, from
;; 0 -> those cells blank. Whole rows a row at a time.
m_vid_fillbox:
    push bc
    push de
    push hl
    push ix
    call c_hide
    ld a,h
    or a
    jr nz,.cells
    ld a,d
    cp VCOLS-1
    jr c,.cells
.rows:
    ld a,l
    call c_clrrow
    ld a,l
    inc l
    cp e
    jr c,.rows
    jr .done
.cells:
    ld c,l                      ; row
.crow:
    ld b,h                      ; column, from the left
.ccol:
    push bc
    push de
    push hl
    call c_shadow
    ld (hl),' '
    ld a,' '
    call d_cell
    pop hl
    pop de
    pop bc
    ld a,b
    inc b
    cp d
    jr c,.ccol
    ld a,c
    inc c
    cp e
    jr c,.crow
.done:
    pop ix
    pop hl
    pop de
    pop bc
    ret

;; M_VIDCHAR: A = a character, B = column, C = row, from 0; D = 1 to draw
;; it inverse -> drawn (the function editor's renderer, fr.asm). BC, DE,
;; HL kept.
m_m_vidchar:
    push bc
    push de
    push hl
    push ix
    push af
    call c_shadow
    pop af
    ld (hl),a
    ld e,a
    ld hl,(d_qm)                ; (d_qm, d_px)
    push hl
    ld a,d
    or a
    ld hl,#FF00                 ; as it is: dark on light
    jr z,.n
    ld hl,#FFFF                 ; inverse
.n:
    ld (d_qm),hl
    ld a,e
    call d_cell
    pop hl
    ld (d_qm),hl
    pop ix
    pop hl
    pop de
    pop bc
    ret

;; ---------------------------------------------------------------------------
;; KEYS: our own scan, from the interrupt, into a queue of codes -- the
;; CPC's codes for the editing keys. TI-OS's way with 2ND and ALPHA: each
;; is pressed before the key it changes (2ND ALPHA locks ALPHA, ALPHA
;; again unlocks; ALPHA twice gives a small letter). ON breaks (ESC). The
;; keys' numbers are TI-OS's scan codes: 8 * group + bit + 1 (ON 41).
;;
;;   plain   digits . , ( ) + - * / ^; (-) is ' (quote), STO " and
;;           X,T,0,n the space; ENTER; DEL deletes, CLEAR is CLR; MODE is
;;           COPY (the function editor's done), Y= TAB; the arrows
;;   ALPHA   the letters as printed above the keys, 0 the space, . :,
;;           (-) ?, + "; the arrows go to a line's ends (the CPC's CTRL)
;;   2ND     2ND x [  2ND - ]  2ND ( {  2ND ) }  2ND / \  2ND ^ |
;;           2ND , `  2ND . ;  2ND (-) "  2ND + &  2ND 0 ~  2ND STO ;
;;           2ND MATH =  2ND x^2 <  2ND x^-1 >  2ND 1-9: ! @ # $ % ^ & * ?
;;           2ND DEL CLR; the arrows move the copy cursor (the CPC's
;;           SHIFT)
;;   2ND MODE   QUIT, as printed above it: back to TI-OS, as (quit) --
;;           wherever Lisp reads a key: at the prompt, in the pager or the
;;           editors, and in the core's look for ESC while it evaluates
;;           (KEY_READ: its code, &FD, never reaches the Lisp)

KQ          equ 16              ; the queue's size
REPDEL      equ 25              ; ticks before a held key repeats,
REPPER      equ 3               ;   and between its repeats
KN_ON       equ 41
KN_ALPHA    equ 48
KN_2ND      equ 54

;; the keys, by number less one: plain, 2ND, ALPHA. 0 is none.
k_plain:
    db #F1,#F2,#F3,#F0,0,0,0,0          ; down left right up
    db 13,'+','-','*','/','^',#10,0     ; ENTER + - x / ^ CLEAR
    db #27,'3','6','9',')',0,0,0        ; (-) 3 6 9 ) TAN VARS
    db '.','2','5','8','(',0,0,0        ; . 2 5 8 ( COS PRGM STAT
    db '0','1','4','7',',',0,0,' '      ; 0 1 4 7 , SIN APPS XT0n
    db 0,#22,0,0,0,0,0,0                ; ON STO LN LOG x2 x-1 MATH ALPHA
    db 0,0,0,0,9,0,#E0,#7F              ; GRAPH TRACE ZOOM WINDOW Y= 2ND MODE DEL
k_2nd:
    db #F5,#F6,#F7,#F4,0,0,0,0
    db 13,'&',']','[',#5C,'|',#10,0
    db #22,'#','^','?','}',0,0,0
    db ';','@','%','*','{',0,0,0
    db '~','!','$','&','`',0,0,' '
    db 0,';',0,0,'<','>','=',0
    db 0,0,0,0,9,0,#FD,#10              ;   2ND MODE: QUIT
k_alpha:
    db #F9,#FA,#FB,#F8,0,0,0,0
    db 13,#22,'W','R','M','H',#10,0
    db '?','_','V','Q','L','G',0,0
    db ':','Z','U','P','K','F','C',0
    db ' ','Y','T','O','J','E','B',' '
    db 0,'X','S','N','I','D','A',0
    db 0,0,0,0,9,0,#E0,#7F

;; k_init: the queue empty, nothing held, no lock
k_init:
    xor a
    ld (k_in),a
    ld (k_out),a
    ld (k_lock),a
    ld (k_mod),a
    dec a
    ld (k_last),a
    ret

;; k_tick: the keyboard read, a key newly down (or held long enough) queued
k_tick:
    ld hl,k_raw
    ld b,7
    ld c,#FE                    ; the group: its bit clear
.g:
    ld a,#FF
    out (P_KEYS),a
    ld a,c
    out (P_KEYS),a
    ex (sp),hl                  ; (the keys need a moment)
    ex (sp),hl
    in a,(P_KEYS)
    cpl
    ld (hl),a
    inc hl
    rlc c
    djnz .g
    ld a,#FF
    out (P_KEYS),a
    in a,(P_INTST)
    cpl
    and 8                       ; ON (clear while down)
    ld (k_on),a
    ; the key: ON first, then the first down
    ld e,KN_ON
    jr nz,.key
    ld hl,k_raw
    ld e,1
    ld c,7
.row:
    ld a,(hl)
    ld b,8
.bit:
    rra
    jr c,.key
    inc e
    djnz .bit
    inc hl
    dec c
    jr nz,.row
    ld a,#FF                    ; none
    ld (k_last),a
    ret
.key:
    ld a,(k_last)
    cp e
    jr z,.held
    ld a,e
    ld (k_last),a
    ld a,REPDEL
    ld (k_cnt),a
    jr k_emit
.held:
    ld hl,k_cnt
    dec (hl)
    ret nz
    ld (hl),REPPER
    ld a,e
    cp KN_2ND
    ret z                       ; 2ND, ALPHA, ON do not repeat
    cp KN_ALPHA
    ret z
    cp KN_ON
    ret z
    jr k_emit

;; k_emit: E = a key's number -> its code queued, as 2ND and ALPHA say
k_emit:
    ld a,e
    cp KN_ON
    ld a,#FC                    ; ESC
    jp z,k_queue
    ld a,e
    cp KN_2ND
    jr z,.second
    cp KN_ALPHA
    jr z,.alpha
    ld a,(k_mod)
    ld hl,k_2nd
    dec a
    jr z,.look                  ; 2ND
    ld hl,k_alpha
    dec a
    jr z,.look                  ; ALPHA
    dec a
    jr z,.look                  ; ALPHA twice: small (below)
    ld a,(k_lock)
    or a
    jr nz,.look
    ld hl,k_plain
.look:
    ld d,0
    dec e
    add hl,de
    ld c,(hl)
    ld a,(k_mod)
    cp 3
    ld a,c
    jr nz,.q
    cp 'A'
    jr c,.q
    cp 'Z'+1
    jr nc,.q
    or #20                      ; a small letter
.q:
    ld c,a
    xor a
    ld (k_mod),a
    call k_setind
    ld a,c
    or a
    ret z
    jr k_queue
.second:
    ld a,(k_mod)
    cp 1
    ld a,1
    jr nz,.s
    xor a                       ; 2ND twice: neither
.s:
    ld (k_mod),a
    jr k_setind
.alpha:
    ld a,(k_mod)
    cp 1
    jr z,.lock                  ; 2ND ALPHA: locked
    ld a,(k_lock)
    or a
    jr nz,.unlock
    ld a,(k_mod)
    cp 2
    ld a,3                      ; ALPHA twice: a small letter
    jr z,.m
    ld a,2
.m:
    ld (k_mod),a
    jr k_setind
.lock:
    ld a,1
    ld (k_lock),a
    xor a
    ld (k_mod),a
    jr k_setind
.unlock:
    xor a
    ld (k_lock),a
    ld (k_mod),a
;; k_setind: k_ind from k_mod and k_lock (the mark to show). BC, DE, HL
;; kept.
k_setind:
    ld a,(k_mod)
    or a
    jr nz,.set
    ld a,(k_lock)
    or a
    jr z,.set
    ld a,4
.set:
    ld (k_ind),a
    ret

;; k_queue: A = a code -> into the queue, unless it is full. ESC makes the
;; core look at the keys in its very next body: it looks only every 32nd
;; (V_BRK counts them down: src/eval.asm), and a body full of floats takes
;; a while (V_BRK's address: the core's, from post-build.sh)
k_queue:
    ld c,a
    cp #FC
    jr nz,.q
    ld a,1
    ld (V_BRK),a
.q:
    ld a,(k_in)
    ld b,a
    inc a
    and KQ-1
    ld hl,k_out
    cp (hl)
    ret z                       ; full
    ld (k_in),a
    ld a,b
    ld hl,k_q
    add a,l
    ld l,a
    jr nc,.n
    inc h
.n:
    ld (hl),c
    ret

;; k_pop: -> carry and A = the next code from the queue; NC if it is empty.
;; BC, DE, HL kept.
k_pop:
    push hl
    ld a,(k_out)
    ld hl,k_in
    cp (hl)
    jr z,.none
    push af
    inc a
    and KQ-1
    ld (k_out),a
    pop af
    ld hl,k_q
    add a,l
    ld l,a
    jr nc,.n
    inc h
.n:
    ld a,(hl)
    pop hl
    scf
    ret
.none:
    pop hl
    or a
    ret

;; k_paste: -> carry and A = the next character of the harness's paste; NC
;; if there is none. At its end PA_LEN is made 0. As the first is read, a
;; line to be recorded goes into the transcript (k_record) -- where the
;; CPC's harness writes it, before the editor answers it (a beep). BC, DE,
;; HL kept.
k_paste:
    ld a,(PA_LEN)
    or a
    ret z
    push bc
    push hl
    ld c,a
    ld a,(PA_POS)
    cp c
    jr nc,.end
    or a
    call z,k_record
    ld a,(PA_POS)
    ld l,a
    inc a
    ld (PA_POS),a
    ld h,PA_BUF >> 8
    ld a,(hl)
    pop hl
    pop bc
    scf
    ret
.end:
    xor a
    ld (PA_LEN),a
    pop hl
    pop bc
    or a
    ret
;; k_record: C = PA_LEN -> with PA_REC = n+1, the paste from its byte n to
;; its return into the transcript
k_record:
    ld a,(PA_REC)
    or a
    ret z
    dec a
    ld l,a
    ld h,PA_BUF >> 8
.r:
    ld a,l
    cp c
    ret nc
    ld a,(hl)
    cp 13
    ret z
    push bc
    ld c,a
    call c_echoc
    pop bc
    inc l
    jr .r

;; KEY_READ: -> carry and A = a character; no carry if there is none.
;; A key read: the pager's count starts again (c_scroll). The mark for 2ND
;; and ALPHA is brought up to date here. 2ND MODE (QUIT) goes back to
;; TI-OS from here: M_QUIT.
m_key_read:
    call k_indshow
    call k_backed
    jr c,.got
    call k_paste
    jr c,.got
    call k_pop
    ret nc
    cp #FD
    jp z,m_m_quit
    scf
.got:
    push af
    xor a
    ld (c_scrl),a
    pop af
    ret

;; KEY_WAIT: -> A = a character
m_key_wait:
    call m_key_read
    ret c
    halt
    jr m_key_wait

;; k_backed: -> carry and A = KEY_UNREAD's character, if there is one
k_backed:
    ld a,(k_back)
    or a
    ret z
    push af
    xor a
    ld (k_back),a
    pop af
    scf
    ret

;; KEY_UNREAD: A = a character, read next
m_key_unread:
    ld (k_back),a
    ret

;; KEY_TEST: A = a key number, 1-56 (TI-OS's scan codes), 41 for ON -> NZ
;; if it is down (the keyboard as the interrupt last read it). BC, DE, HL
;; kept.
m_key_test:
    push bc
    push hl
    cp KN_ON
    jr z,.on
    or a
    jr z,.no
    cp 57
    jr nc,.no
    dec a
    ld c,a
    rrca
    rrca
    rrca
    and 7
    ld hl,k_raw
    add a,l
    ld l,a
    jr nc,.n
    inc h
.n:
    ld b,(hl)
    ld a,c
    and 7
    inc a
    ld c,a
    ld a,b
.b:
    dec c
    jr z,.t
    rrca
    jr .b
.t:
    and 1
    pop hl
    pop bc
    ret
.on:
    ld a,(k_on)
    or a
    pop hl
    pop bc
    ret
.no:
    xor a
    pop hl
    pop bc
    ret

;; ---------------------------------------------------------------------------
;; GRAPHICS

;; g_clamp: HL = a coordinate -> within -C*256..C*256
g_clamp:
    ld a,h
    bit 7,a
    jr nz,.neg
    cp c
    ret c
    ld h,c
    ld l,0
    ret
.neg:
    neg
    cp c
    ret c
    ld a,c
    neg
    ld h,a
    ld l,0
    ret

;; g_div: HL = a signed number, C = a divisor -> HL = it divided, floored
g_div:
    bit 7,h
    jr z,g_udiv
    xor a                       ; floor(x / c) for x < 0:
    sub l                       ;   -((-x + c - 1) / c)
    ld l,a
    sbc a,a
    sub h
    ld h,a
    ld a,c
    dec a
    add a,l
    ld l,a
    jr nc,.n
    inc h
.n:
    call g_udiv
    jp g_neg
;; g_udiv: HL / C -> HL, A = the remainder
g_udiv:
    xor a
    ld b,16
.l:
    add hl,hl
    rla
    cp c
    jr c,.s
    sub c
    inc l
.s:
    djnz .l
    ret
g_neg:
    xor a
    sub l
    ld l,a
    sbc a,a
    sub h
    ld h,a
    ret

;; g_pix: DE = x, HL = y, logical, from the origin -> DE = the pixel's
;; column, HL = its row, from the top (signed, perhaps off the screen): a
;; column is 20/3 units, a row 25/4
g_pix:
    push hl
    ld hl,(g_ox)
    add hl,de
    ld c,32                     ; within +-8192
    call g_clamp
    ld d,h
    ld e,l
    add hl,hl
    add hl,de                   ; * 3
    ld c,20
    call g_div                  ; / 20
    ex (sp),hl                  ; the column kept; HL = y
    ld de,(g_oy)
    add hl,de
    ld c,7                      ; within +-1792
    call g_clamp
    add hl,hl
    add hl,hl                   ; * 4
    ld c,25
    call g_div                  ; / 25
    ex de,hl
    ld hl,SCRH-1
    or a
    sbc hl,de                   ; rows go down
    pop de
    ret

;; M_NEXTY: HL = a y, logical, from the origin -> HL = the next y up on
;; another pixel row (a row is 25/4 units: up to seven on; eight tries at
;; most, off the screen's range). fill-box and disc (lib/gfx.asm) step by
;; it: every row once, none left out. BC, DE kept. (The Model 4's and the
;; PCW's, which have rows of 5/3 and 25/16 units.)
m_m_nexty:
    push bc
    push de
    push hl
    ld de,0
    call g_pix                  ; HL = y's row
    ld b,h
    ld c,l
    pop hl                      ; y
    ld de,8
.l:
    inc hl
    push de
    push hl
    push bc
    ld de,0
    call g_pix
    pop bc
    or a
    sbc hl,bc                   ; another row?
    pop hl
    pop de
    jr nz,.x
    dec e
    jr nz,.l
.x:
    pop de
    pop bc
    ret

;; g_cell: DE = column, HL = row, on the screen -> HL = the pixel's byte in
;; SCRBUF, C = its bit, g_row and g_bcol where it is. NC if off the screen. B
;; lost; DE kept.
g_cell:
    ld a,h
    or a
    ret nz                      ; (nz with carry clear: or)
    ld a,l
    cp SCRH
    ret nc
    ld a,d
    or a
    ret nz
    ld a,e
    cp SCRW
    ret nc
    ld a,l
    ld (g_row),a
    push de
    call fb_row                 ; HL = the row in SCRBUF
    pop de
    ld a,e
    rrca
    rrca
    rrca
    and 31
    ld (g_bcol),a
    add a,l
    ld l,a
    jr nc,.l
    inc h
.l:
    ld a,e
    and 7
    ld c,#80
    jr z,.b
.s:
    srl c
    dec a
    jr nz,.s
.b:
    scf
    ret

;; g_put: A = the byte for (HL), which g_cell found -> there and on the LCD
g_put:
    ld (hl),a
    push bc
    ld b,a
    ld a,(g_bcol)
    push bc
    ld b,a
    ld a,(g_row)
    ld c,a
    call lcd_at
    pop bc
    ld a,b
    call lcd_dat
    pop bc
    ret

;; g_set: DE, HL = a pixel -> darkened or cleared, as the pen and ink-mode
;; say
g_set:
    call g_cell
    ret nc
    ld b,(hl)
    ld a,(g_ink)
    dec a
    jr z,.xor
    dec a
    jr z,.and
    dec a
    jr z,.or
    ld a,(g_pen)                ; plain: the pen's
    or a
    jr nz,.on
.off:
    ld a,c
    cpl
    and b
    jr .put
.xor:
    ld a,(g_pen)
    or a
    ret z
    ld a,b
    xor c
    jr .put
.and:
    ld a,(g_pen)
    or a
    jr z,.off
    ret
.or:
    ld a,(g_pen)
    or a
    ret z
.on:
    ld a,b
    or c
.put:
    cp b
    ret z                       ; as it was
    jp g_put

;; g_get: DE, HL = a pixel -> A = 1 if it is dark, else 0 (and off the
;; screen)
g_get:
    call g_cell
    ld a,0
    ret nc
    ld a,(hl)
    and c
    ret z
    ld a,1
    ret

;; GFX_MOVE, GFX_MOVER: DE = x, HL = y
m_gfx_mover:
    call g_rel
m_gfx_move:
    ld (g_x),de
    ld (g_y),hl
    ret
g_rel:
    push hl
    ld hl,(g_x)
    add hl,de
    ex de,hl
    pop hl
    push de
    ld de,(g_y)
    add hl,de
    pop de
    ret

;; GFX_PLOT, GFX_PLOTR
m_gfx_plotr:
    call g_rel
m_gfx_plot:
    call m_gfx_move
    call g_pix
    jp g_set

;; GFX_TEST, GFX_TESTR -> A = the pen there
m_gfx_testr:
    call g_rel
m_gfx_test:
    call m_gfx_move
    call g_pix
    jp g_get

;; GFX_WHERE: -> DE = x, HL = y
m_gfx_where:
    ld de,(g_x)
    ld hl,(g_y)
    ret

;; GFX_ORIGIN: DE = x, HL = y; the position goes there
m_gfx_origin:
    ld (g_ox),de
    ld (g_oy),hl
    ld hl,0
    ld (g_x),hl
    ld (g_y),hl
    ret

;; GFX_PEN: A = a pen: 0 clears, any other darkens. GFX_PAPER: nothing
m_gfx_pen:
    and 15
    ld (g_pen),a
    ret
m_gfx_paper:
    ret

;; M_INKMODE: A = how lines are drawn: 0 plain, 1 XOR, 2 AND, 3 OR (the
;; pen with what is there)
m_m_inkmode:
    and 3
    ld (g_ink),a
    ret

;; GFX_CLEAR: the screen blank (text and graphics share it); the position
;; at the origin
m_gfx_clear:
    call c_hide
    push bc
    push de
    push hl
    ld a,(c_col)
    push af
    ld a,(c_row)
    push af
    call c_clear
    pop af
    ld (c_row),a
    pop af
    ld (c_col),a
    ld hl,0
    ld (g_x),hl
    ld (g_y),hl
    pop hl
    pop de
    pop bc
    jp c_show

;; GFX_LINE, GFX_LINER: from where the last one ended, Bresenham's way
m_gfx_liner:
    call g_rel
m_gfx_line:
    push de
    push hl
    ld de,(g_x)
    ld hl,(g_y)
    call g_pix
    ld (l_x0),de
    ld (l_y0),hl
    pop hl
    pop de
    call m_gfx_move
    call g_pix
    ld (l_x1),de
    ld (l_y1),hl
    ; dx = |x1 - x0|, sx = the sign
    ld hl,(l_x1)
    ld de,(l_x0)
    ld bc,1
    or a
    sbc hl,de
    jp p,.dxp
    ld bc,-1
    call g_neg
.dxp:
    ld (l_dx),hl
    ld (l_sx),bc
    ; dy = -|y1 - y0|, sy = the sign
    ld hl,(l_y1)
    ld de,(l_y0)
    ld bc,1
    or a
    sbc hl,de
    jp p,.dyp
    ld bc,-1
    call g_neg
.dyp:
    call g_neg
    ld (l_dy),hl
    ld (l_sy),bc
    ld de,(l_dx)
    add hl,de
    ld (l_err),hl               ; err = dx + dy
.step:
    ld de,(l_x0)
    ld hl,(l_y0)
    call g_set
    ld hl,(l_x0)
    ld de,(l_x1)
    or a
    sbc hl,de
    jr nz,.on
    ld hl,(l_y0)
    ld de,(l_y1)
    or a
    sbc hl,de
    ret z                       ; at the end
.on:
    ld hl,(l_err)
    add hl,hl                   ; e2 = 2 err
    push hl
    ld de,(l_dy)
    or a
    sbc hl,de                   ; e2 >= dy?
    jp m,.noy
    ld hl,(l_err)
    add hl,de
    ld (l_err),hl
    ld hl,(l_x0)
    ld de,(l_sx)
    add hl,de
    ld (l_x0),hl
.noy:
    pop hl
    ld de,(l_dx)
    ex de,hl
    or a
    sbc hl,de                   ; dx >= e2?
    jp m,.step
    ld hl,(l_err)
    ld de,(l_dx)
    add hl,de
    ld (l_err),hl
    ld hl,(l_y0)
    ld de,(l_sy)
    add hl,de
    ld (l_y0),hl
    jr .step

;; M_FILL: DE = x, HL = y, logical -> the area around that pixel of its
;; colour, to where the other starts, made the pen's; the position there.
;; A row at a time: a run of pixels to its ends, the runs above and below
;; it noted on a stack to do next (FILL_STK: a column's two bytes and a
;; row's, and one spare). Two colours: a pixel painted is no longer the
;; area's, so nothing is done twice. IX corrupt. (The PCW's.)
m_m_fill:
    call m_gfx_move
    call g_pix
    ld a,h
    or a
    ret nz                      ; off the screen
    ld a,l
    cp SCRH
    ret nc
    ld a,d
    or a
    ret nz
    ld a,e
    cp SCRW
    ret nc
    call ff_get
    ld (ff_t),a
    ld b,a
    ld a,(g_pen)
    or a
    jr z,.p0
    ld a,1
.p0:
    cp b
    ret z                       ; the pen's already
    ld a,(g_ink)
    push af
    xor a
    ld (g_ink),a                ; the pen as it is, whatever ink-mode says
    ld ix,FILL_STK
    call ff_push
.next:
    push ix
    pop hl
    ld bc,FILL_STK
    or a
    sbc hl,bc
    jr z,.done
    dec ix
    dec ix
    dec ix
    dec ix
    ld e,(ix+0)                 ; DE = a column,
    ld d,(ix+1)
    ld l,(ix+2)                 ;   L = a row
    ld h,0
    call ff_is
    jr nz,.next                 ; done already
.left:
    ld a,d                      ; to the run's left end
    or e
    jr z,.run
    dec de
    call ff_is
    jr z,.left
    inc de
.run:
    xor a
    ld (ff_up),a
    ld (ff_dn),a
.r:
    call ff_is
    jr nz,.next                 ; its right end
    call ff_set
    ld a,l
    or a
    jr z,.below
    dec l                       ; the row above
    ld bc,ff_up
    call ff_side
    inc l
.below:
    ld a,l
    cp SCRH-1
    jr nc,.right
    inc l                       ; the row below
    ld bc,ff_dn
    call ff_side
    dec l
.right:
    inc de
    ld a,e
    cp SCRW
    jr c,.r                     ; (past the last column: the run's end)
    jr .next
.done:
    pop af
    ld (g_ink),a
    ret
;; ff_side: DE, L = a pixel next to the run, BC = its side's flag -> a run
;; starting there noted, if it is the area's and the pixel before it was
;; not
ff_side:
    call ff_is
    jr z,.is
    xor a
    ld (bc),a
    ret
.is:
    ld a,(bc)
    or a
    ret nz                      ; noted already
    inc a
    ld (bc),a
;; ff_push: DE, L = a pixel -> on the stack (unless it is full)
ff_push:
    push hl
    push ix
    pop hl
    push de
    ld de,FILL_END
    or a
    sbc hl,de
    pop de
    pop hl
    ret nc
    ld (ix+0),e
    ld (ix+1),d
    ld (ix+2),l
    inc ix
    inc ix
    inc ix
    inc ix
    ret
;; ff_is: DE, L = a pixel -> Z if it is the area's colour. BC, DE, HL kept.
ff_is:
    call ff_get
    push hl
    ld hl,ff_t
    cp (hl)
    pop hl
    ret
;; ff_get, ff_set: g_get, g_set on DE, L (H = 0). BC, DE, HL kept.
ff_get:
    push bc
    push de
    push hl
    call g_get
    jr ff_pop
ff_set:
    push bc
    push de
    push hl
    call g_set
ff_pop:
    pop hl
    pop de
    pop bc
    ret

;; ---------------------------------------------------------------------------
;; SYSTEM

;; SYS_TIME: -> DEHL = the 1/300 s since the start (the interrupt counts)
m_sys_time:
    di
    ld hl,(RS_FRAMES)
    ld de,(RS_FRAMES+2)
    ei
    ret

;; M_EDIT: a line typed into (HL), for when there is no library's editor
;; -> carry for ENTER, none for ESC
m_m_edit:
    push hl
    ld b,0
    ld a,1
    ld (c_sys),a
.k:
    call c_show
    call m_key_wait
    cp 13
    jr z,.enter
    cp #FC
    jr z,.esc
    cp #7F
    jr z,.del
    cp 32
    jr c,.k
    ld c,a
    ld a,b
    cp 250
    jr nc,.k
    ld (hl),c
    inc hl
    inc b
    ld a,c
    call m_con_wrch
    jr .k
.del:
    ld a,b
    or a
    jr z,.k
    dec hl
    dec b
    ld a,8
    call m_con_putc
    ld a,' '
    call m_con_wrch
    ld a,8
    call m_con_putc
    jr .k
.enter:
    ld (hl),0
    call m_con_curoff
    pop hl
    scf
    ret
.esc:
    ld (hl),0
    call m_con_curoff
    pop hl
    or a
    ret

;; M_QUIT: back to TI-OS (RS_QUIT); under the harness RS_QUITF says so
;; first: the harness ends there, or follows into TI-OS (ti84run's !tios)
m_m_quit:
    ld a,(c_echo)
    or a
    jp z,RS_QUIT
    ld a,1
    ld (RS_QUITF),a
    jp RS_QUIT

;; M_MIDI: A = a byte -> nowhere: a TI-84 Plus has no MIDI. Under the
;; harness it goes to the transcript, as <hex>. All kept but AF.
m_m_midi:
    push bc
    push hl
    ld l,a
    ld a,(c_echo)
    or a
    call nz,mi_echo
    pop hl
    pop bc
    ret
;; mi_echo: L = a byte -> "<hex>" into the transcript. HL kept.
mi_echo:
    ld c,'<'
    call c_echoc
    ld a,l
    rrca
    rrca
    rrca
    rrca
    call .hex
    ld a,l
    call .hex
    ld c,'>'
    jp c_echoc
.hex:
    and 15
    add a,'0'
    cp '9'+1
    jr c,.h
    add a,7
.h:
    ld c,a
    jp c_echoc

font:
    include "font.inc"

page_a_end:
    print "machine page A: ",page_a_end-#C000," bytes; its RAM to ",{hex}pva_top
    defs #10000-$,0

    include "pageb.asm"
