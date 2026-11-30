;; CPC Lisp -- files on the TI-84 Plus, in machine page B (pageb.asm
;; includes this). Not yet: TI-OS's variables (AppVars) are to be the
;; files, through TI-OS with its RAM put back for the call. Until then
;; every open fails ("cannot open"), and (dir) says so; drive M:, the RAM
;; disc (rdisc.asm), works. Here also what the RAM disc borrows: f_fail,
;; and the catalogue's printing (fc_*: the PCW's files.asm, one entry a
;; row on 24 columns).

    PVARS
fi_buf:     dw 0                ; the input file's buffer, 0 when none
fo_buf:     dw 0                ;   the output file's
fi_rd:      db 0                ; 1 if it is on the RAM disc
fo_rd:      db 0
f_drive:    db 0                ; the current drive: 0 (A:, TI-OS's)
fc_buf:     dw 0
fc_cnt:     db 0                ; the files in the list
fc_col:     db 0                ; files on this row so far
fc_n:       db 0                ; characters of this one so far
    PCODE

;; f_init: from b_init
f_init:
    xor a
    ld (f_drive),a
    ret

;; f_fail: no carry, NZ: it failed
f_fail:
    ld a,1
    or a
    ret

;; FILE_IOPEN, FILE_OOPEN: B = the name's length, HL = the name, DE = the
;; buffer -> carry if open: never yet, but for M: (M_RDIN and M_RDOUT open
;; those, and set fi_rd, fo_rd: rdisc.asm)
b_file_iopen:
    xor a
    ld (fi_rd),a
    jr f_fail
b_file_oopen:
    xor a
    ld (fo_rd),a
    jr f_fail

;; FILE_GETC: -> carry and A = the next byte; NZ and no carry at the end
b_file_getc:
    ld a,(fi_rd)
    or a
    jr z,f_fail
    push bc
    push de
    push hl
    push ix
    push iy
    ld ix,(fi_buf)
    call rd_getc
f_out:
    pop iy
    pop ix
    pop hl
    pop de
    pop bc
    ret

;; FILE_PUTC: A = a character -> to the output file (M:'s; nowhere else
;; yet)
b_file_putc:
    push af
    ld a,(fo_rd)
    or a
    jr z,.no
    pop af
    push bc
    push de
    push hl
    push ix
    push iy
    ld ix,(fo_buf)
    call rd_putc
    jr f_out
.no:
    pop af
    ret

;; FILE_ICLOSE, FILE_IABANDON: the input file closed, if one is open
b_file_iclose:
b_file_iabandon:
    xor a
    ld (fi_rd),a
    ld hl,0
    ld (fi_buf),hl
    scf
    ret

;; FILE_OCLOSE: the output file's rest written (M:'s) -> carry if it went
b_file_oclose:
    ld a,(fo_rd)
    or a
    scf
    ret z
    xor a
    ld (fo_rd),a
    push ix
    ld ix,(fo_buf)
    call rd_close
    pop ix
    ld hl,0
    ld (fo_buf),hl
    ret

;; FILE_OABANDON: the output file let go
b_file_oabandon:
    xor a
    ld (fo_rd),a
    ld hl,0
    ld (fo_buf),hl
    scf
    ret

;; M_DELETE ((delete-file name), ramdisc.asm): TOKBUF holds the name, B its
;; length, DE = a buffer -> carry if the file was there and is gone (M:'s
;; only yet)
b_m_delete:
    ld hl,TOKBUF
    push bc
    push de
    call rd_is                  ; on M:?
    pop de
    pop bc
    jp nz,f_fail
    ld a,(RS_RDN)               ; (no RAM disc with 48 KB)
    or a
    jp z,f_fail
    jp rd_del

;; FILE_CAT: DE = a buffer -> TI-OS's files are not there yet: said so
b_file_cat:
    push hl
    ld hl,fc_none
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
fc_none:    db "No files yet: M: only",13,10,0

;; M_DRIVE ((cd), drive.asm): A = a drive's letter -> carry if there is
;; such a drive: it is the current one from now on; A = 0: back to the
;; start's (A); A = &FF -> A = the current drive's letter
b_m_drive:
    inc a
    jr z,.ask
    dec a
    jr z,.set
    and #DF
    cp 'A'
    jp nz,f_fail
    xor a
.set:
    ld (f_drive),a
    scf
    ret
.ask:
    ld a,(f_drive)
    add a,'A'
    ret

;; fc_k: HL = a size in K -> it shown right-aligned in five places, "nnnK";
;; then on to the next row (one to a row here). (The RAM disc's too.)
fc_k:
    ld a,' '
    call fc_out
    ld a,h
    or a
    jr nz,.n
    ld a,l
    cp 100
    jr nc,.n
    ld a,' '
    call fc_out
    ld a,l
    cp 10
    jr nc,.n
    ld a,' '
    call fc_out
.n:
    call fc_num
    ld a,'K'
    call fc_out
fc_next:
    call fc_nl
    xor a
    ld (fc_col),a
    ret

;; fc_to: blanks up to B characters of this entry. All kept but AF.
fc_to:
    ld a,(fc_n)
    cp b
    ret nc
    ld a,' '
    call fc_out
    jr fc_to

;; fc_num: HL = a number below 10000 -> it in decimal
fc_num:
    ld c,0                      ; no digit shown yet
    ld de,-1000
    call .d
    ld de,-100
    call .d
    ld de,-10
    call .d
    ld a,l
    add a,'0'
    jr fc_out
.d:
    ld a,'0'-1
.l:
    inc a
    add hl,de
    jr c,.l
    sbc hl,de                   ; (carry clear: one subtraction undone)
    cp '0'
    jr nz,.show
    inc c
    dec c
    ret z                       ; a leading zero
.show:
    ld c,1
;; fc_out: A to the screen, counted (fc_n). All kept but AF.
fc_out:
    push hl
    ld hl,fc_n
    inc (hl)
    pop hl
    jp JB+4*J_CON_PUTC          ; CON_PUTC, through the jumpblock: page A
;; fc_nl: a new line, the count 0
fc_nl:
    ld a,13
    call JB+4*J_CON_PUTC
    ld a,10
    call JB+4*J_CON_PUTC
    xor a
    ld (fc_n),a
    ret
