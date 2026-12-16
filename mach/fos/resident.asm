;; CPC Lisp on FutureOS itself -- the resident part: what must be there
;; whatever is at &C000. LISP.64K (loader.asm) puts it at RESIDENT, below
;; FutureOS's &A000-&BFFF, and it stays there.
;;
;; There is no firmware: FutureOS stays, with its RAM, and Lisp runs beside
;; it. The CPC firmware's routines that Lisp calls -- by their names,
;; machine.asm -- are a trampoline each here (fwtab.inc, made by
;; tools/fos/mkfw.py), into the machine page (page.asm): a 16 KB image of
;; our own, in bank 7's block 3, mapped at &C000 for the call (PAGE_CFG).
;; What the page cannot do from there is here, in the main RAM: anything
;; that writes the screen (the screen's RAM is at &C000 only in
;; configuration C0), the interrupts and the keyboard's matrix, the ROM
;; switches, and the way back to FutureOS.
;;
;; The interrupts are ours while Lisp runs (IM 1, &0038 jumps to r_int):
;; a 300 Hz tick, and every sixth the keyboard, into kb_mat and the keys'
;; queue, which the page's KM routines read.
;;
;; The configuration in now is kept in rs_now: a call into the page
;; (fwp) and the screen's routines put back the one they found.

    include "firmware.asm"      ; the names (and jumps.asm)
    include "memmap.asm"
    include "fos.asm"
    include "nfw.asm"

C_POS       equ #B848           ; FutureOS: PR_2's cursor (ROM A &C9BD;
                                ;   PR_2, fos.asm: glyph from &3800)
PR_2I       equ #D064           ;   ... inverted
S80X25      equ #D60E           ; ROM A: the CRTC as the firmware's (80 x 25)
S64X32      equ #D5A8           ; ROM A: FutureOS's own (64 x 32)
FOS_COLS    equ #FE0B           ; ROM B: FutureOS's border and inks 0-3

    org RESIDENT
    jp r_bank
    jp r_curbank
    jp r_ramrd
    jp r_ramwr
    jp r_reset
    jp r_vidinit
    jp r_vidchar
    jp r_xfer
    jp r_fgetc
    jp r_fputc
    jp r_ficlose
    jp r_fiabandon
    jp r_foclose
    jp r_foabandon
    jp r_fm
    assert $ == FWJB
    include "fwtab.inc"

;; the state, set by LISP.64K's finisher (loader.asm)
rs_cur:     db 0                ; the Lisp's bank at &C000,
rs_cfg:     db #C1              ;   its configuration (C1 + 8 * bank),
rs_now:     db #C1              ;   and the configuration in now
rs_rom:     db #8E              ; the gate array's mode and ROM byte now:
                                ;   &8C + mode, both ROMs off
rs_roma:    dw 0                ; FutureOS's ROMs A, B, D: number, &DF
rs_romb:    dw 0
rs_romc:    dw 0
rs_romd:    dw 0
rs_fossp:   dw 0                ; FutureOS's stack when it started LISP.64K
rs_ramchar: db #82              ; FutureOS's RAMCHAR then
ticks:      dw 0,0              ; 1/300 s since the start
kb_mat:     defs 10,#FF         ; the matrix, a byte a row, 0 = down
kb_new:     defs 10,#FF
kb_last:    db #FF              ; the key that repeats, or &FF
kb_rep:     db 0                ; scans to its next repeat
kb_put:     db 0                ; the queue: kb_buf, 16 keys of two bytes
kb_get:     db 0                ;   (the key's number; bit 0 SHIFT, 1 CTRL)
kb_buf:     defs 32,0
in_open:    db 0                ; the input file: open,
in_pos:     dw 0                ;   where, of
in_len:     dw 0                ;   how many bytes (bank 6's blocks 0-2)
out_open:   db 0                ; the output file: open,
out_pos:    dw 0                ;   its bytes so far (bank 0's blocks 0-2)
rs_fname:   db 0,"           "  ; a file's user, name, extension (LADE_N)
rs_ebuf:    defs 32,0           ; r_eread's
rs_cell:    defs 40,0           ; a character's bytes for r_cellw (32), its
                                ;   glyph (8)

;; fwp: from a trampoline ("call fwp : dw address") with every register
;; as the caller left it: the machine page in at &C000, the routine called,
;; the configuration that was in put back, every register as the routine
;; left it. (fp_call is written each time: the page's routines call each
;; other directly, never through here.)
fwp:
    ex (sp),hl                  ; HL -> the address; the caller's HL on top
    push af
    ld a,(hl)
    ld (fp_call+1),a
    inc hl
    ld a,(hl)
    ld (fp_call+2),a
    ld a,(rs_now)
    ld h,a                      ; H: the configuration to come back to
    pop af
    ex (sp),hl                  ; it on the stack, the caller's HL back
    call to_page
fp_call:
    call 0
    ex (sp),hl                  ; H = that configuration; the routine's HL
    push af                     ;   on the stack
    push bc
    ld a,h
    call set_cfg
    pop bc
    pop af
    pop hl
    ret

;; to_page, to_main, to_lisp: the machine page, the screen's RAM (C0), the
;; Lisp's bank at &C000. All registers kept.
to_page:
    push af
    push bc
    ld a,PAGE_CFG
    jr to_cfg
to_main:
    push af
    push bc
    ld a,#C0
    jr to_cfg
to_lisp:
    push af
    push bc
    ld a,(rs_cfg)
to_cfg:
    call set_cfg
    pop bc
    pop af
    ret
;; to_xb: the buffers' block at &4000 (XB_CFG), the screen at &C000
to_xb:
    push af
    push bc
    ld a,XB_CFG
    jr to_cfg
;; set_cfg: configuration A, and rs_now. B, C lost.
set_cfg:
    ld (rs_now),a
    ld b,#7F
    ld c,a
    out (c),c
    ret
;; rom_set: A = the gate array's mode and ROM byte (&8x), and rs_rom. All
;; else kept.
rom_set:
    push bc
    ld (rs_rom),a
    ld b,#7F
    out (c),a
    pop bc
    ret

;; SYS_BANK: C = a bank -> it at &C000, C = the one before. AF, B lost.
r_bank:
    ld a,(rs_cur)
    ld b,a
    ld a,c
    and 7
    ld (rs_cur),a
    push hl
    ld hl,rs_cfgs
    add a,l
    ld l,a
    adc a,h
    sub l
    ld h,a
    ld a,(hl)                   ; its configuration
    pop hl
    ld (rs_cfg),a
    push bc
    call set_cfg
    pop bc
    ld c,b
    ret
rs_cfgs:    BANK_CFGS           ; (memmap.asm)
r_curbank:
    ld a,(rs_cur)
    ret

r_ramrd:
    call to_main
    ld a,(hl)
    jp to_lisp
r_ramwr:
    call to_main
    ld (hl),a
    jp to_lisp

;; KL L ROM ENABLE: the lower ROM in (its font at &3800), the interrupts
;; off meanwhile -- its &0038 is the firmware's, not ours -> A = the ROM
;; state before. KL ROM RESTORE: A = such a state; the interrupts on again
;; once the lower ROM is out.
r_lromon:
    di
    ld a,(rs_rom)
    push af
    and #FB
    call rom_set
    pop af
    ret
r_romrest:
    call rom_set
    and 4
    ret z
    ei
    ret
r_romsel:                       ; (KL ROM SELECT, KL CURR SELECTION: not
r_romcur:                       ;   used here)
    ret

;; KL TIME PLEASE: -> DEHL = the time in 1/300 s.
r_time:
    di
    ld hl,(ticks)
    ld de,(ticks+2)
    ei
    ret
;; MC WAIT FLYBACK: until the frame flyback (PPI port B, bit 0). All kept
;; but the flags.
r_flyback:
    push af
    push bc
    ld b,#F5
.w:
    in a,(c)
    rra
    jr nc,.w
    pop bc
    pop af
    ret
;; KM TEST KEY: A = a key number -> NZ if it is down (kb_mat). A lost; all
;; else kept.
r_testkey:
    push hl
    push bc
    ld c,a
    srl a
    srl a
    srl a
    ld hl,kb_mat
    add a,l
    ld l,a
    adc a,h
    sub l
    ld h,a
    ld a,c
    and 7
    inc a
    ld b,a
    xor a
    scf
.m:
    rla
    djnz .m
    ld c,a
    ld a,(hl)
    cpl
    and c
    pop bc
    pop hl
    ret

;; r_int: the interrupt, 300 times a second (&0038: jp r_int). The tick;
;; every third, the page's p_tick -- the sound, and every other time the
;; keyboard (kb_scan, page.asm) -- with the page mapped in and what was in
;; put back after.
r_int:
    push af
    push bc
    push de
    push hl
    ld hl,ticks
    inc (hl)
    jr nz,.t
    inc hl
    inc (hl)
    jr nz,.t
    inc hl
    inc (hl)
    jr nz,.t
    inc hl
    inc (hl)
.t:
    ld hl,sn_div
    dec (hl)
    jr nz,.out
    ld (hl),3
    ld a,(rs_now)
    push af
    ld a,PAGE_CFG
    call set_cfg
    call #C000+3*NFW+3          ; (p_tick: the sound, the keyboard)
    pop af
    call set_cfg
.out:
    pop hl
    pop de
    pop bc
    pop af
    ei
    ret
sn_div:     db 3

;; r_glyph: for the page -- A = a character, HL = its cell on the top pixel
;; line (&C000-&C7FF), B = 0 normal, 1 inverted: drawn in mode 2 by
;; FutureOS's PR_2 (or PR_2I), its glyph from the lower ROM's font at
;; &3800 -- FutureOS's character output. All kept; the page in again.
r_glyph:
    push af
    push bc
    push de
    push hl
    di
    call to_main
    dec hl
    ld (C_POS),hl               ; PR_2 moves it on by one first
    ld l,a
    ld de,PR_2
    dec b
    jr nz,.n
    ld de,PR_2I
.n:
    ld (.call+1),de
    ld bc,(rs_roma)
    out (c),c                   ; FutureOS's ROM A
    ld a,(rs_rom)
    push af
    and #F3                     ; the upper and the lower ROM in
    call rom_set
.call:
    call 0
    pop af
    call rom_set                ; both out again
    call to_page
    ei
    pop hl
    pop de
    pop bc
    pop af
    ret

;; r_rowfill: for the page -- HL = an address on a character row's top
;; pixel line (&C000-&C7FF), B = bytes (1-80), A = a byte: the row's eight
;; pixel lines filled there, each wrapping in its 2 KB. All kept.
r_rowfill:
    push af
    push bc
    push de
    push hl
    call to_main
    ld c,a
    ld e,8
.line:
    push hl
    push bc
.b:
    ld (hl),c
    inc l
    jr nz,.n
    inc h
    ld a,h
    and 7
    jr nz,.n
    ld a,h
    sub 8
    ld h,a
.n:
    djnz .b
    pop bc
    pop hl
    ld a,h
    add a,8
    ld h,a
    dec e
    jr nz,.line
    call to_page
    pop hl
    pop de
    pop bc
    pop af
    ret

;; r_rowcopy: for the page -- HL, DE = addresses on two character rows' top
;; pixel lines (&C000-&C7FF), B = bytes (1-80): each of the eight pixel
;; lines copied from HL's row to DE's, wrapping in its 2 KB. All kept.
r_rowcopy:
    push af
    push bc
    push de
    push hl
    call to_main
    ld c,8
.line:
    push hl
    push de
    push bc
.b:
    ld a,(hl)
    ld (de),a
    inc l
    jr nz,.s
    inc h
    ld a,h
    and 7
    jr nz,.s
    ld a,h
    sub 8
    ld h,a
.s:
    inc e
    jr nz,.d
    inc d
    ld a,d
    and 7
    jr nz,.d
    ld a,d
    sub 8
    ld d,a
.d:
    djnz .b
    pop bc
    pop de
    pop hl
    ld a,h
    add a,8
    ld h,a
    ld a,d
    add a,8
    ld d,a
    dec c
    jr nz,.line
    call to_page
    pop hl
    pop de
    pop bc
    pop af
    ret

;; r_pix: for the page -- HL = a screen address, C = a pixel's mask in its
;; byte, B = the pen's byte (every pixel that ink), A = the ink mode (0 as
;; it is, 1 XOR, 2 AND, 3 OR): the pixel written. All kept.
r_pix:
    push af
    push de
    call to_main
    ld e,a
    ld a,b
    and c
    ld d,a                      ; the pen's bits of this pixel
    ld a,e
    or a
    jr nz,.x
    ld a,c
    cpl
    and (hl)
    or d
    jr .w
.x:
    dec a
    jr nz,.a
    ld a,(hl)
    xor d
    jr .w
.a:
    dec a
    jr nz,.o
    ld a,c
    cpl
    or d
    and (hl)
    jr .w
.o:
    ld a,(hl)
    or d
.w:
    ld (hl),a
    call to_page
    pop de
    pop af
    ret
;; r_span: for the page -- HL = a screen address, B = bytes (1-80) along
;; its pixel line, D = the first byte's mask, E = the last's (the ones
;; between all of theirs; one byte: D and E), C = the pen's byte, A = the
;; ink mode (as r_pix): written. All kept.
r_span:
    push af
    push bc
    push de
    push hl
    call to_main
    ld (sp_mode),a
    dec b
    jr nz,.many
    ld a,d
    and e
    ld d,a
.many:
    inc b
    ld a,d                      ; this byte's mask
.l:
    push de
    ld e,a
    ld a,c
    and e
    ld d,a                      ; the pen's bits in it
    ld a,(sp_mode)
    or a
    jr nz,.x
    ld a,e
    cpl
    and (hl)
    or d
    jr .w
.x:
    dec a
    jr nz,.a
    ld a,(hl)
    xor d
    jr .w
.a:
    dec a
    jr nz,.o
    ld a,e
    cpl
    or d
    and (hl)
    jr .w
.o:
    ld a,(hl)
    or d
.w:
    ld (hl),a
    pop de
    inc l                       ; the next byte, in its 2 KB
    jr nz,.n
    inc h
    ld a,h
    and 7
    jr nz,.n
    ld a,h
    sub 8
    ld h,a
.n:
    ld a,b
    cp 2
    ld a,#FF                    ; between: every pixel
    jr nz,.mid
    ld a,e                      ; (the last one next)
.mid:
    djnz .l
    call to_page
    pop hl
    pop de
    pop bc
    pop af
    ret
sp_mode:    db 0

;; r_pixrd: for the page -- HL = a screen address -> A = its byte
r_pixrd:
    call to_main
    ld a,(hl)
    jp to_page

;; r_cellw: for the page -- HL = a character cell's address on its top
;; pixel line, B = bytes a line (1, 2, 4): its eight lines from rs_cell.
;; All kept.
r_cellw:
    push af
    push bc
    push de
    push hl
    call to_main
    ld de,rs_cell
    ld c,8
.l:
    push hl
    push bc
.b:
    ld a,(de)
    ld (hl),a
    inc de
    inc l
    jr nz,.n
    inc h
    ld a,h
    and 7
    jr nz,.n
    ld a,h
    sub 8
    ld h,a
.n:
    djnz .b
    pop bc
    pop hl
    ld a,h
    add a,8
    ld h,a
    dec c
    jr nz,.l
    call to_page
    pop hl
    pop de
    pop bc
    pop af
    ret

;; r_romfont: for the page -- A = a character, DE = 8 bytes in the main
;; RAM: its glyph from the lower ROM's font. All kept but AF.
r_romfont:
    push bc
    push de
    push hl
    ld l,a
    ld h,#07
    add hl,hl
    add hl,hl
    add hl,hl                   ; &3800 + 8 * the character
    call r_lromon
    ld bc,8
    ldir
    call r_romrest
    pop hl
    pop de
    pop bc
    ret

;; The way back to FutureOS's desktop (SYS_RESET, (reset)): FutureOS's
;; restarts and XRAM marks back from the page (where LISP.64K kept them),
;; its RAMCHAR and its font copy at &3800, its screen -- 64 by 32 (S64X32,
;; ROM A), at &C000, its colours (ROM B's table) -- mode 2 with the upper
;; ROM in, IM 2 with I = &BD, and TUR_E, which draws the desktop afresh
;; and keeps the directories FutureOS has read and the drives tagged (TUR_D
;; would forget them: every disc file went through FutureOS, so they hold).
r_reset:
    di
    call to_page
    ld hl,FOS_KEEP0
    ld de,#0000
    ld bc,#0100
    ldir
    ld hl,FOS_KEEPX             ; and its XRAM marks
    ld de,XRAM_C4
    ld bc,32
    ldir
    call #C000+3*NFW+6          ; (p_fini: the drives as FutureOS had them,
    call to_main                ;   the directories' block marked)
    ld a,(rs_ramchar)           ; FutureOS's ROM byte for its text (r_fos
    ld (RAMCHAR),a              ;   gives it ours, lower ROM out: after a
                                ;   file call its dialogs read the glyphs
                                ;   from the RAM at &3800, Lisp's cells)
    ld a,#82                    ; and its copy of the lower ROM's font
    call rom_set                ;   there, again: the ROM read, the RAM
    ld hl,#3800                 ;   under it written
    ld de,#3800
    ld bc,#0800
    ldir
    ld a,#86                    ; mode 2, the upper ROM in, the lower out
    call rom_set
    ld bc,(rs_roma)
    out (c),c
    call S64X32
    ld bc,#BC0C                 ; the screen at &C000, unscrolled
    out (c),c
    ld bc,#BD30
    out (c),c
    ld bc,#BC0D
    out (c),c
    ld bc,#BD00
    out (c),c
    ld bc,(rs_romb)
    out (c),c
    ld hl,FOS_COLS              ; border, inks 0-3 (hardware values)
    ld bc,#7F10
    out (c),c
    ld a,(hl)
    out (c),a
    ld c,0
.ink:
    inc hl
    out (c),c
    ld a,(hl)
    out (c),a
    inc c
    bit 2,c
    jr z,.ink
    ld bc,(rs_romd)
    out (c),c                   ; ROM D at &C000
    im 2
    ld a,#BD
    ld i,a
    ld sp,#C000
    jp TUR_E

;; RS_FM: IX = a routine's entry in FM_JB (fp.asm); A, BC, DE, HL for it
;; -> what it leaves in them, and its flags. The lower ROM in, the
;; interrupts off; the RAM the maths package keeps its state in -- the
;; 464's at &B8D0-&B8F7, the 664/6128's at &B100-&B117, FutureOS's
;; variables and disc buffers now -- swapped with its own copy (fm_s1,
;; fm_s2) for the call: the angle's unit, set once, stays.
r_fm:
    di
    push af
    push bc
    push de
    push hl
    call fm_x
    ld a,(rs_rom)
    and #FB
    call rom_set
    pop hl
    pop de
    pop bc
    pop af
    call jp_ix
    push af
    push bc
    push de
    push hl
    ld a,(rs_rom)
    or 4
    call rom_set
    call fm_x
    pop hl
    pop de
    pop bc
    pop af
    ei
    ret
jp_ix:
    jp (ix)
fm_x:
    ld hl,#B8D0
    ld de,fm_s1
    ld b,40
    call .x
    ld hl,#B100
    ld de,fm_s2
    ld b,24
.x:
    ld a,(de)
    ld c,(hl)
    ld (hl),a
    ld a,c
    ld (de),a
    inc hl
    inc de
    djnz .x
    ret
fm_s1:      defs 40,0
fm_s2:      defs 24,0
fm_fail:                        ; (an FM_JB entry the lower ROM had none for)
    or a
    ret

;; The function editor's renderer (frcode.asm): with the screen's RAM in,
;; and its font copy in the buffers' block (XBUF: no string space lent).
r_vidinit:
    call to_xb
    ld de,XB_FONT
    call VID_INIT
    jp to_lisp
r_vidchar:
    call to_xb
    call VID_CHAR
    jp to_lisp

;; r_eread: for the page -- A = a configuration (C4-C7 + 8 x bank, or C0),
;; HL = an address in it, B = bytes (1-32): copied to rs_ebuf. All kept.
r_eread:
    push af
    push bc
    push de
    push hl
    push bc
    call set_cfg
    pop bc
    ld c,b
    ld b,0
    ld de,rs_ebuf
    ldir
    call to_page
    pop hl
    pop de
    pop bc
    pop af
    ret

;; fos_derr: FutureOS's disc-error vector (FOS_DERRV) during r_fos's
;; calls. FutureOS tries a disc command nine times (ROM B &E6C0), then
;; jumps through it -- to its "Diskfehler St0:.." box and the desktop,
;; with no way back to Lisp (Mike's 464 with a real DDI-1, 2026-12-16).
;; Here the call ends instead: r_fos returns A = &FE, rs_derrf is set,
;; and rs_derr holds FutureOS's copy of the FDC's result (&B840: ST0, ST1,
;; ST2, C, H, R, N) for the page's f_derr to say.
FOS_DERRV   equ #BB9C
fos_derr:
    di
    ld hl,#B840
    ld de,rs_derr
    ld bc,7
    ldir
    ld a,#FE
    ld (rs_derrf),a
    jp fos_back
rs_derrf:   db 0
rs_derr:    defs 7,0
fos_vec:    dw 0

;; r_fos: for the page -- HL = a function in FutureOS's ROM C, A and DE for
;; it (and FutureOS's variables, set by the page) -> its A. The main RAM
;; in, ROM C, the interrupts off; FutureOS told the screen's mode (RAMCHAR:
;; its loading sets the gate array from it). &8000-&8FFF -- the top of the
;; heap, Lisp's stack -- waits in the buffers' block meanwhile: FutureOS
;; may use it as a sector buffer; the call runs on FutureOS's own stack,
;; where LISP.64K found it (TEISI's calls go deep).
;; With fos_low set, for TEISI, &0000-&3FFF -- Lisp's symbols and cells --
;; waits in a block of its own too (LOW_CFG, then whichever of &FC and
;; &FE the directories are not in: f_reread): TEISI writes there (MAME,
;; 2026-11-19). Our interrupt (IM 1, &0038) is put back after: FutureOS's
;; functions may leave its own. BC, DE, HL, IX, IY and the alternate
;; registers lost. r_fosb, r_fosd: the same in FutureOS's ROM B, ROM D.
r_fosd:
    push hl
    ld hl,(rs_romd)
    jr r_fos_rom
r_fosb:
    push hl
    ld hl,(rs_romb)
    jr r_fos_rom
r_fos:
    push hl
    ld hl,(rs_romc)
r_fos_rom:
    ld (fos_romw),hl
    pop hl
    di
    ld (fos_sp),sp
    ld sp,(rs_fossp)
    ld (fos_call+1),hl
    ld (fos_a),a
    ld hl,(FOS_DERRV)           ; FutureOS's disc-error vector Lisp's for
    ld (fos_vec),hl             ;   the call (fos_derr)
    ld hl,fos_derr
    ld (FOS_DERRV),hl
    push de
    ld bc,#7F00+XB_CFG
    out (c),c
    ld hl,#8000
    ld de,XB_HI
    ld bc,#1000
    ldir
    ld a,(fos_low)
    or a
    jr z,.nolow
    ld bc,(rs_lowbc)
    out (c),c
    ld hl,#0000
    ld de,#4000
    ld bc,#4000
    ldir
.nolow:
    ld bc,#7FC0
    out (c),c
    ld a,#C0
    ld (rs_now),a
    pop de
    ld a,(rs_rom)
    ld (fos_rom),a
    ld (RAMCHAR),a
    ld bc,(fos_romw)
    out (c),c                   ; FutureOS's ROM C (or B),
    and #F7
    ld b,#7F
    out (c),a                   ;   the upper ROM in
    ld a,(fos_a)
fos_call:
    call 0
fos_back:
    di
    ld (fos_a),a
    ld hl,(fos_vec)
    ld (FOS_DERRV),hl
    ld a,(fos_rom)
    ld b,#7F
    out (c),a                   ; the ROMs as they were
    ld bc,#7F00+XB_CFG
    out (c),c
    ld hl,XB_HI
    ld de,#8000
    ld bc,#1000
    ldir
    ld a,(fos_low)
    or a
    jr z,.nolow2
    ld bc,(rs_lowbc)
    out (c),c
    ld hl,#4000
    ld de,#0000
    ld bc,#4000
    ldir
    xor a
    ld (fos_low),a
.nolow2:
    ld sp,(fos_sp)
    im 1
    ld a,#C3
    ld (#0038),a
    ld hl,r_int
    ld (#0039),hl
    call to_page
    ld a,(fos_a)
    ei
    ret
fos_sp:     dw 0
fos_romw:   dw 0
fos_low:    db 0                ; 1: keep &0000-&3FFF too, for this call
rs_lowbc:   dw #7F00+LOW_CFG    ; where: &FC or &FE (the page's f_reread)
fos_a:      db 0
fos_rom:    db 0

;; RS_XFER: A = a unit of the RAM disc (0 to RD_NBANKS - 1: rs_units
;; has its configuration, a 16 KB block at &4000), carry set if HL is the
;; block's side, clear if DE is; BC bytes from HL to DE. The other side is
;; the main RAM, and may be at &4000-&7FFF too (a file's buffer, low in
;; block space): so each piece goes through rx_buf, read in the one
;; configuration and written in the other. The Lisp's configuration after.
r_xfer:
    push hl
    push af                     ; (the direction: carry)
    ld hl,rs_units
    add a,l
    ld l,a
    adc a,h
    sub l
    ld h,a
    ld a,(hl)
    ld (rx_src),a
    ld (rx_dst),a
    pop af
    ld a,(rs_cfg)
    jr c,.tomain
    ld (rx_src),a               ; from the main RAM to the block
    jr .go
.tomain:
    ld (rx_dst),a               ; from the block to the main RAM
.go:
    pop hl
.l:
    ld a,b
    or c
    jp z,to_lisp
    push bc                     ; what is left
    ld a,b
    or a
    jr nz,.full
    ld a,c
    cp RX_LEN
    jr c,.part
.full:
    ld bc,RX_LEN
.part:
    push de
    ld de,rx_buf
    ld a,(rx_src)
    call rx_out
    pop de
    push hl
    ld hl,rx_buf
    ld a,(rx_dst)
    call rx_out
    pop hl
    ex (sp),hl                  ; HL = what was left, the source's place kept
    or a
    sbc hl,bc
    ld b,h
    ld c,l
    pop hl
    jr .l
;; rx_out: configuration A, then BC bytes from HL to DE (HL, DE moved on)
rx_out:
    push bc
    call set_cfg
    pop bc
    push bc
    ldir
    pop bc
    ret
RX_LEN      equ 64
rx_buf      equ rs_ebuf         ; (rs_ebuf and rs_cell, 72 bytes: neither
    assert rs_cell == rs_ebuf+32 ;   is in use meanwhile)
rx_src:     db 0
rx_dst:     db 0
rs_units:   defs 12,0           ; the RAM disc's blocks' configurations, in
                                ;   order (LISP.64K: those of banks 1, 2, 4
                                ;   and 5 FutureOS had free)

;; The file routines: for a file on M: the RAM disc's (in the library,
;; ramdisc.asm, called in its bank -- RD_IN, RD_OUT say one is open, the
;; library's buffer, RD_BANK and its routines are in RS_RD), for any other
;; FutureOS's: the input file is all in bank 6's blocks 0-2 (LADE_N, the
;; page's CAS IN OPEN), read from there a byte at a time to its length or
;; its first &1A; the output file goes into bank 0's blocks 0-2 and the
;; page's CAS OUT CLOSE writes it.
r_fgetc:
    ld a,(RD_IN)
    or a
    jr z,.fos
    push de
    push hl
    push ix
    ld ix,(RD_IBUF)
    ld hl,(RD_VGETC)
    jp rd_call
.fos:
    ld a,(in_open)
    or a
    ret z                       ; (no carry: nothing open)
    push bc
    push hl
    ld hl,(in_pos)
    ld bc,(in_len)
    ld a,l
    cp c
    jr nz,.go
    ld a,h
    cp b
    jr z,.end
.go:
    ld a,h                      ; which block
    rlca
    rlca
    and 3
    add a,IN_CFG0
    call set_cfg
    ld a,h
    and #3F
    or #40
    ld h,a
    ld a,(hl)
    call to_lisp
    cp #1A
    jr z,.end
    ld hl,(in_pos)
    inc hl
    ld (in_pos),hl
    pop hl
    pop bc
    scf
    ret
.end:
    ld hl,(in_len)
    ld (in_pos),hl
    pop hl
    pop bc
    ld a,#1A
    or a
    ret
;; FILE_PUTC: A into the output file -> carry if there was room. The
;; configuration that was in, back. All kept.
r_fputc:
    push af
    ld a,(RD_OUT)
    or a
    jr z,.fos
    pop af
    push de
    push hl
    push ix
    ld ix,(RD_OBUF)
    ld hl,(RD_VPUTC)
    jp rd_call
.fos:
    pop af
    push bc
    push hl
    push af
    ld a,(out_open)
    or a
    jr z,.no
    ld hl,(out_pos)
    ld a,h
    cp #C0
    jr nc,.no                   ; 48 KB: full
    ld a,(rs_now)
    ld (fp_now),a
    ld a,h
    rlca
    rlca
    and 3
    add a,OUT_CFG0
    call set_cfg
    ld a,h
    and #3F
    or #40
    ld h,a
    pop af
    push af
    ld (hl),a
    ld a,(fp_now)
    call set_cfg
    ld hl,(out_pos)
    inc hl
    ld (out_pos),hl
    pop af
    pop hl
    pop bc
    scf
    ret
.no:
    pop af
    pop hl
    pop bc
    or a
    ret
fp_now:     db 0
r_ficlose:
r_fiabandon:
    xor a
    ld (in_open),a
    ld (RD_IN),a
    scf
    ret
r_foclose:
    ld a,(RD_OUT)
    or a
    jp z,CAS_OUT_CLOSE
    xor a
    ld (RD_OUT),a
    push de
    push hl
    push ix
    ld ix,(RD_OBUF)
    ld hl,(RD_VCLOSE)
    jr rd_call                  ; its entry and the header written
r_foabandon:
    ld a,(RD_OUT)
    or a
    jp z,CAS_OUT_ABANDON
    xor a
    ld (RD_OUT),a               ; forgotten: the space past the files is
    scf                         ;   free again
    ret

;; rd_call: rd_far, then IX, HL, DE back from the stack
rd_call:
    call rd_far
    pop ix
    pop hl
    pop de
    ret
;; rd_far: HL = a routine of the RAM disc's, in RD_BANK; A and IX for it ->
;; its A and flags, in the caller's bank again. BC, DE kept.
rd_far:
    ld (rf_go+1),hl
    ld (rf_a),a
    push bc
    ld a,(rs_cur)
    ld (rf_bank),a
    ld a,(RD_BANK)
    ld c,a
    call r_bank
    ld a,(rf_a)
rf_go:
    call 0
    push af
    ld a,(rf_bank)
    ld c,a
    call r_bank
    pop af
    pop bc
    ret
rf_a:       db 0
rf_bank:    db 0

    include "frcode.asm"

res_end:
    print "resident: ",res_end-RESIDENT," bytes"
    assert res_end <= FM_JB
