;; CPC Lisp -- the TI-84 Plus's machine page B: files, floats, sound, the
;; RAM disc (page.asm includes this, after page A). Assembled for &C000,
;; where the resident part maps it; in LISPM.ROM after page A. Its
;; routines' entries in the table (MTAB, in page A) have bit 14 clear: each
;; name m_... is its routine's address - &4000. Its variables are RAM's,
;; from PV_B (PVARS, firmware.asm).

PV_PTR = PV_B

    org #C000,#8000
    jp b_init                   ; rs_boot calls this once
    assert $ == PB_TICK
    jp b_tick                   ; the interrupt's sound (none yet)
    db "TI-84 PLUS MACHINE PAGE B",0

;; b_init: from rs_boot, once: the variables zero, then each part's own
b_init:
    ld hl,PV_B
    ld de,PV_B+1
    ld bc,pvb_top-PV_B-1
    ld (hl),0
    ldir
    jp f_init

b_tick:
    ret

;; ---------------------------------------------------------------------------
;; FILES (files.asm: not yet TI-OS's) and the RAM disc (rdisc.asm, the
;; PCW's: RAM pages &84-&87, 64 KB)

    include "files.asm"
    include "rdisc.asm"

;; the RAM disc only with 128 KB (RS_RDN: the loader's): a TI-84 Plus
;; with 48 KB has no page to spare, and M: is not there -- its files do
;; not open, (dir "m:") says so
tb_rdin:
    call tb_rd
    jp b_m_rdin
tb_rdout:
    call tb_rd
    jp b_m_rdout
tb_rdcat:
    ld a,(RS_RDN)
    or a
    jp nz,b_m_rdcat
    push hl
    ld hl,tb_m_none
.l:
    ld a,(hl)
    or a
    jr z,.x
    call JB+4*J_CON_PUTC
    inc hl
    jr .l
.x:
    pop hl
    scf
    ret
tb_m_none:  db "No RAM disc: M: needs",13,10,"a 128 KB TI-84 Plus",13,10,0
;; tb_rd: return to the caller's caller with "failed" if there is no RAM
;; disc. All but AF kept.
tb_rd:
    ld a,(RS_RDN)
    or a
    ret nz
    pop af                      ; (the call's return)
    jp f_fail

;; ---------------------------------------------------------------------------
;; SOUND: one voice, a square wave on the link port's two lines -- an
;; earphone at the 2.5 mm jack hears it (RS_TONE, the resident part's: the
;; timing loop runs in RAM). A sound is played as it is queued, for its
;; duration; Lisp waits meanwhile, the clock goes on, ON ends the note. A
;; volume of 0 (with no envelope) or a period of 0 is a rest. Envelopes,
;; noise, the channels and their rendezvous are not heard: one bit cannot
;; fade, nor play two notes. The queues are always free.

    PVARS
sq_end:     dw 0                ; the note's end (RS_FRAMES' low word)
    PCODE

;; SOUND QUEUE: HL = a sound, the firmware's nine bytes (channels,
;; amplitude envelope, tone envelope, period, noise, volume, duration in
;; 1/100 s) -> played; carry (queued)
b_snd_queue:
    push bc
    push de
    push hl
    push ix
    push hl
    pop ix
    ld e,(ix+7)                 ; the duration: 1/100 s, 0 for the
    ld d,(ix+8)                 ;   envelope's (taken as 0.3 s here), a
    bit 7,d                     ;   negative one as its size
    jr z,.pos
    xor a
    sub e
    ld e,a
    ld a,0
    sbc a,d
    ld d,a
.pos:
    ld a,d
    or e
    jr nz,.dur
    ld e,30
.dur:
    ld h,d
    ld l,e
    add hl,hl
    add hl,de                   ; * 3: in 1/300 s
    di
    ld de,(RS_FRAMES)
    ei
    add hl,de
    ld (sq_end),hl
    ld c,(ix+3)                 ; the period: 12 bits
    ld a,(ix+4)
    and #0F
    ld b,a
    or c
    jr z,.rest
    ld a,(ix+6)                 ; a volume, or an envelope that makes one
    or (ix+1)
    jr z,.rest
    ld h,b                      ; the interrupt and the loop's own steps
    ld l,c                      ;   take some 2% of the time: the period
    add hl,hl                   ;   less 1/64 and 1/256 of it makes up for
    add hl,hl                   ;   it (measured in TilEm, ti84run's
    ld a,h                      ;   TI84_LINKLOG: e4 at 323.7 Hz, now
    ld h,0                      ;   within 0.3%)
    ld l,a                      ; HL = BC / 64
    ld a,b
    add a,l
    ld l,a
    jr nc,.c
    inc h                       ;   + BC / 256
.c:
    push hl
    ld h,b
    ld l,c
    pop bc
    or a
    sbc hl,bc
    ld b,h
    ld c,l
    ld hl,(sq_end)
    ex de,hl                    ; DE = the end
    ld ix,k_on
    call RS_TONE
    jr .done
.rest:
    halt
    ld a,(k_on)
    or a
    jr nz,.done
    di
    ld hl,(RS_FRAMES)
    ei
    ld de,(sq_end)
    or a
    sbc hl,de
    jp m,.rest
.done:
    pop ix
    pop hl
    pop de
    pop bc
    scf
    ret
;; SOUND CHECK: A = a channel -> A = its state: four free places
b_m_sndcheck:
    ld a,4
    ret
;; SOUND HOLD: -> no carry: nothing played
b_m_sndhold:
    or a
    ret
;; SOUND CONTINUE, SOUND RELEASE, the envelopes: nothing to do
b_m_sndcont:
b_m_sndrel:
b_m_ampenv:
b_m_toneenv:
    ret

;; ---------------------------------------------------------------------------
;; FLOATS: the PCW's (fppcw.asm, fpfun.asm the functions, fparith.asm the
;; Spectrum's + - * /): no ROM is needed

    include "fppcw.asm"

page_b_end:
    print "machine page B: ",page_b_end-#C000," bytes"
    PVARS
pvb_top:
    PCODE
    print "page B's RAM to ",{hex}pvb_top
    assert pvb_top <= PV_B_END

;; the names in the table: page B's routines, bit 14 clear
m_file_iopen    equ b_file_iopen-#4000
m_file_iclose   equ b_file_iclose-#4000
m_file_iabandon equ b_file_iabandon-#4000
m_file_getc     equ b_file_getc-#4000
m_file_oopen    equ b_file_oopen-#4000
m_file_oclose   equ b_file_oclose-#4000
m_file_oabandon equ b_file_oabandon-#4000
m_file_putc     equ b_file_putc-#4000
m_file_cat      equ b_file_cat-#4000
m_fp_move       equ b_fp_move-#4000
m_fp_int2r      equ b_fp_int2r-#4000
m_fp_bin2r      equ b_fp_bin2r-#4000
m_fp_r2int      equ b_fp_r2int-#4000
m_fp_r2bin      equ b_fp_r2bin-#4000
m_fp_fix        equ b_fp_fix-#4000
m_fp_int        equ b_fp_int-#4000
m_fp_exp10      equ b_fp_exp10-#4000
m_fp_add        equ b_fp_add-#4000
m_fp_rsub       equ b_fp_rsub-#4000
m_fp_mul        equ b_fp_mul-#4000
m_fp_div        equ b_fp_div-#4000
m_fp_cmp        equ b_fp_cmp-#4000
m_fp_neg        equ b_fp_neg-#4000
m_fp_sgn        equ b_fp_sgn-#4000
m_fp_angle      equ b_fp_angle-#4000
m_fp_pi         equ b_fp_pi-#4000
m_fp_sqr        equ b_fp_sqr-#4000
m_fp_pow        equ b_fp_pow-#4000
m_fp_log        equ b_fp_log-#4000
m_fp_exp        equ b_fp_exp-#4000
m_fp_sin        equ b_fp_sin-#4000
m_fp_cos        equ b_fp_cos-#4000
m_fp_tan        equ b_fp_tan-#4000
m_fp_atn        equ b_fp_atn-#4000
m_m_rdin        equ tb_rdin-#4000
m_m_rdout       equ tb_rdout-#4000
m_m_rdcat       equ tb_rdcat-#4000
m_m_delete      equ b_m_delete-#4000
m_m_drive       equ b_m_drive-#4000
m_snd_queue     equ b_snd_queue-#4000
m_m_sndcheck    equ b_m_sndcheck-#4000
m_m_sndrel      equ b_m_sndrel-#4000
m_m_sndhold     equ b_m_sndhold-#4000
m_m_sndcont     equ b_m_sndcont-#4000
m_m_ampenv      equ b_m_ampenv-#4000
m_m_toneenv     equ b_m_toneenv-#4000

    defs #10000-$,#FF               ; (flash's blank: mkapp.py cuts it)
