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
;; SOUND: none yet (the link port could click a tone). A sound is taken and
;; forgotten, so (sound) and the tunes run on; the queues always free.

;; SOUND QUEUE: HL = a sound -> carry: queued (and gone)
b_snd_queue:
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
