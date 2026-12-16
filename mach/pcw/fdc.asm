;; CPC Lisp -- the PCW's disc drives, in machine page B (pageb.asm includes
;; this): the uPD765A without DMA, polled -- the interrupts off for each
;; transfer (a byte every 32 us: the interrupt's work would lose one), the
;; ticks they miss counted all the same (port &F4: the clock loses none).
;; A transfer's end is the terminal count (port &F8's commands 5 and 6).
;; The motors (both drives' at once) go on for a transfer and off 5 s after
;; the last (RS_MOTOR, which page A's tick counts down).
;;
;; A drive's sectors are counted from track 0 side 0's first: a logical
;; track has the disc's sectors (9), a double-sided disc's alternate sides
;; (track t is cylinder t/2, head t mod 2) -- the geometry is the drive's
;; DPB's (files.asm), which fd_geo points at.

fd_unit:    db 0                ; the drive (0 A, 1 B)
fd_cyls:    db #FF,#FF          ; where each drive's head is (&FF: not known)
fd_try:     db 0
fd_op:      db 0                ; 0 read, 1 write
fd_n:       db 0                ; fd_ls's: sectors to go,
fd_cnt:     db 0                ;   this time
fd_ls:      dw 0                ;   the next one
fd_buf:     dw 0                ;   where it goes
fd_spt:     db 9                ; the geometry: sectors a track,
fd_sides:   db 1                ;   sides
fd_r:       defs 7,0            ; the controller's result bytes
fd_cmd:     db #66              ; READ DATA (MFM, deleted marks skipped) or
fd_hu:      db 0                ;   WRITE DATA (&45): head * 4 + unit
fd_cyl:     db 0
fd_head:    db 0
fd_sec:     db 0
            db 2                ;   512 bytes
fd_eot:     db 0
            db #2A,#FF
fd_recal:   db 7                ; RECALIBRATE
fd_ru:      db 0
fd_seek:    db #0F              ; SEEK
fd_su:      db 0
fd_ncn:     db 0
fd_sis:     db 8                ; SENSE INTERRUPT STATUS
fd_what:    db 0                ; what was tried: 0 a read, 1 a write, 2 a seek

FD_RUN      equ 250             ; the motors on 5 s after a command (50ths)
FD_TRIES    equ 5

;; fd_motor: the motors on, and up to speed (a second, as AMSDOS waits) if
;; they were off; off 5 s after the last command, as AMSDOS's (RS_MOTOR,
;; which page A's tick counts down: set again before every try and after
;; every transfer). All but AF kept. The test and the setting go together,
;; the interrupts off: the tick may stop the motors in between.
;; (2026-12-15, Mike's real 8256: the wait was none at all -- 150 ticks
;; added to a byte and compared as signed; then the 2 s, counted from a
;; transfer's start, ran out on the way -- a second's spin-up and a seek
;; of 30 tracks at the boot program's 32 ms a step, and the motors stopped
;; as the head arrived; the tries after never started them again. The
;; emulators' drives are ready at once and seek in no time.)
fd_motor:
    di
    ld a,(RS_MOTOR)
    push af
    ld a,FD_RUN
    ld (RS_MOTOR),a
    ld a,SC_MOTON               ; (on again, whatever the tick did)
    out (P_SYS),a
    ei
    pop af
    or a
    ret nz                      ; they were running
    ld a,150
    call fd_wait
    ld a,150
    jp fd_wait

;; fd_keep: the motors' 5 s counted from now, if they are running. All but
;; AF kept; the interrupts on.
fd_keep:
    di
    ld a,(RS_MOTOR)
    or a
    jr z,.off
    ld a,FD_RUN
    ld (RS_MOTOR),a
.off:
    ei
    ret

;; fd_wait: A = 1/300 s (255 at most) -> waited, the interrupts on. All but
;; AF kept.
fd_wait:
    push bc
    push hl
    ld b,a
    ld hl,RS_FRAMES
    ld c,(hl)
    ei
.w:
    ld a,(hl)
    sub c                       ; the ticks since, counted unsigned
    cp b
    jr c,.w
    pop hl
    pop bc
    ret

;; fd_rd, fd_wr: HL = a logical sector, A = how many, DE = where (Lisp's
;; RAM or this page) -> read or written, a track's part at a time; carry
;; if it went. fd_unit, fd_spt and fd_sides say the drive.
fd_rd:
    push af
    xor a
    jr fd_rw
fd_wr:
    push af
    ld a,1
fd_rw:
    ld (fd_op),a
    pop af
    ld (fd_n),a
    ld (fd_ls),hl
    ld (fd_buf),de
    call .l
    push af
    call fd_keep                ; (5 s from the end)
    pop af
    ret
.l:
    ld a,(fd_n)
    or a
    scf
    ret z
    ld hl,(fd_ls)
    call fd_chs                 ; C, D, E; B left on its track
    ld a,(fd_n)
    cp b
    jr nc,.max
    ld b,a
.max:
    ld a,b
    ld (fd_cnt),a
    call fd_xfer
    ret nc
    ld a,(fd_cnt)
    ld c,a
    ld b,0
    ld hl,(fd_ls)
    add hl,bc
    ld (fd_ls),hl
    ld a,(fd_n)
    sub c
    ld (fd_n),a
    jr .l

;; fd_chs: HL = a logical sector -> C = cylinder, D = head, E = sector,
;; B = the sectors left on its track from it
fd_chs:
    ld a,(fd_spt)
    ld e,a
    ld d,0
    xor a
.t:
    or a
    sbc hl,de
    jr c,.tr
    inc a
    jr .t
.tr:
    add hl,de
    ld c,a
    ld d,0
    ld a,(fd_sides)
    cp 2
    jr nz,.ss
    srl c
    rl d
.ss:
    ld a,(fd_spt)
    sub l
    ld b,a
    ld e,l
    inc e
    ret

;; fd_xfer: C = cylinder, D = head, E = first sector, B = how many ->
;; read into or written from (fd_buf), which moves past them; carry if it
;; went. Five tries, the motors on for each, the drive recalibrated before
;; the last three; a failed seek is a failed try. The last failure is said
;; (fd_err).
fd_xfer:
    ld a,FD_TRIES
    ld (fd_try),a
.again:
    call fd_motor
    ld a,c
    ld (fd_cyl),a
    ld a,e
    ld (fd_sec),a
    ld a,2
    ld (fd_what),a              ; (a seek, should it fail)
    push bc
    push de
    call fd_to                  ; the head there
    pop de
    pop bc
    jp nc,.bad
    ld a,(fd_op)
    ld (fd_what),a
    ld a,d
    ld (fd_head),a
    add a,a
    add a,a
    ld hl,fd_unit
    or (hl)
    ld (fd_hu),a
    ld a,e
    add a,b
    dec a
    ld (fd_eot),a
    ld a,(fd_op)
    or a
    ld a,#66
    jr z,.c
    ld a,#45
.c:
    ld (fd_cmd),a
    push bc
    push de
    ld a,b
    add a,a
    ld d,a
    ld e,0                      ; DE = the bytes: 512 a sector
    ld hl,fd_cmd
    ld b,9
    di
    call fd_out
    ld hl,(fd_buf)
    ld c,P_FDCDAT
    ld a,(fd_op)
    or a
    jr nz,.wr
.rd:
    in a,(P_FDCST)
    rlca
    jr nc,.rd                   ; until a byte is there
    and #40                     ; (bit 5) the execution phase still?
    jr z,.res
    ini
    dec de
    ld a,d
    or e
    jr nz,.rd
    jr .tc
.wr:
    in a,(P_FDCST)
    rlca
    jr nc,.wr
    and #40
    jr z,.res
    outi
    dec de
    ld a,d
    or e
    jr nz,.wr
.tc:
    ld a,SC_TCON                ; the terminal count: the transfer's end
    out (P_SYS),a
.res:
    push hl
    call fd_in
    pop hl
    ld a,SC_TCOFF
    out (P_SYS),a
    ei
    pop de
    pop bc
    ld a,(fd_r)                 ; ST0
    and #C0
    jr z,.ok
    cp #40                      ; abnormal, but only the track's end (EN)?
    jr nz,.bad
    ld a,(fd_r+1)
    cp #80
    jr nz,.bad
.ok:
    ld (fd_buf),hl
    scf
    ret
.bad:
    ld a,(fd_what)
    dec a
    jr nz,.nwp
    ld a,(fd_r+1)
    and 2                       ; a write, not writable: no use trying again
    jr nz,.fail
.nwp:
    ld a,(fd_r)
    and 8                       ; not ready: give the drive half a second
    ld a,150
    call nz,fd_wait
.retry:
    ld a,(fd_try)
    dec a
    ld (fd_try),a
    jr z,.fail
    cp FD_TRIES-1
    jp nc,.again                ; the second try as the first,
    ld hl,fd_cyls               ;   the rest from track 0
    ld a,(fd_unit)
    add a,l
    ld l,a
    jr nc,.n
    inc h
.n:
    ld (hl),#FF
    jp .again
.fail:
    ei
    call fd_err
    or a
    ret

;; fd_err: the last try failed too -> said, as AMSDOS says it, with the
;; controller's status bytes for whoever looks into it: "Drive A: read
;; fail, track 31 sector 7 (40 10 00)". All kept but AF.
fd_err:
    push bc
    push de
    push hl
    call f_nl
    ld hl,fd_m_drv
    call f_str
    ld a,(fd_unit)
    add a,'A'
    call f_out
    ld hl,fd_m_nr
    ld a,(fd_r)
    and 8
    jr nz,.what                 ; not ready
    ld a,(fd_what)
    ld hl,fd_m_rd
    or a
    jr z,.what
    ld hl,fd_m_sk
    cp 2
    jr z,.what
    ld hl,fd_m_wp
    ld a,(fd_r+1)
    and 2
    jr nz,.what
    ld hl,fd_m_wr
.what:
    call f_str
    ld hl,fd_m_trk
    call f_str
    ld a,(fd_cyl)
    ld l,a
    ld h,0
    call fc_num
    ld a,(fd_what)
    cp 2
    jr z,.st
    ld hl,fd_m_sec
    call f_str
    ld a,(fd_sec)
    ld l,a
    ld h,0
    call fc_num
.st:
    ld hl,fd_m_st
    call f_str
    ld a,(fd_r)
    call fd_hex
    ld a,' '
    call f_out
    ld a,(fd_r+1)
    call fd_hex
    ld a,' '
    call f_out
    ld a,(fd_r+2)
    call fd_hex
    ld a,')'
    call f_out
    call f_nl
    pop hl
    pop de
    pop bc
    ret
fd_m_drv:   db "Drive ",0
fd_m_nr:    db ": disc missing",0
fd_m_wp:    db ": disc is write protected",0
fd_m_rd:    db ": read fail",0
fd_m_wr:    db ": write fail",0
fd_m_sk:    db ": seek fail",0
fd_m_trk:   db ", track ",0
fd_m_sec:   db " sector ",0
fd_m_st:    db " (",0

;; fd_hex: A in two hex digits to the screen. All kept but AF.
fd_hex:
    push af
    rrca
    rrca
    rrca
    rrca
    call .d
    pop af
.d:
    and 15
    add a,'0'
    cp '9'+1
    jr c,.o
    add a,7
.o:
    jp f_out

;; fd_to: C = a cylinder -> fd_unit's head there (recalibrated first if
;; where it is is not known); carry if it went. B, DE, HL lost.
fd_to:
    ld hl,fd_cyls
    ld a,(fd_unit)
    add a,l
    ld l,a
    jr nc,.n
    inc h
.n:
    ld a,(hl)
    cp c
    scf
    ret z                       ; there
    push hl
    inc a
    jr nz,.seek
    ld a,(fd_unit)
    ld (fd_ru),a
    push bc
    ld hl,fd_recal
    ld b,2
    ld c,0
    call fd_go
    pop bc
    jr c,.seek
    push bc                     ; (once more: 77 steps at most a time)
    ld hl,fd_recal
    ld b,2
    ld c,0
    call fd_go
    pop bc
    jr nc,.no
.seek:
    ld a,(fd_unit)
    ld (fd_su),a
    ld a,c
    ld (fd_ncn),a
    ld hl,fd_seek
    ld b,3
    call fd_go
    jr nc,.no
    ld a,5                      ; the head settles (15 ms)
    call fd_wait
    pop hl
    ld (hl),c
    scf
    ret
.no:
    pop hl
    ld (hl),#FF
    or a
    ret

;; fd_go: HL = a SEEK or RECALIBRATE command, B its bytes, C the cylinder
;; it ends on -> sent, its end awaited (some 5 s at most, the interrupts
;; on); carry if it ended normally there. A, B, DE, HL lost. Whatever the
;; controller had pending is sensed and dropped first, and an interrupt
;; that is not this drive's seek ending (a ready line changing) is passed
;; by, as AMSDOS does.
fd_go:
    push bc
    push hl
    call fd_drain
    pop hl
    pop bc
    di
    call fd_out
    ei
    ld de,0
    ld b,6
.w:
    in a,(P_SYS)
    and #20
    jr nz,.int
.n:
    dec de
    ld a,d
    or e
    jr nz,.w
    djnz .w
    ld a,#FF                    ; (no end: no carry)
    ld (fd_r),a
    ld (fd_r+1),a
    or a
    ret
.int:
    push bc
    push de
    call fd_sense               ; A = ST0
    pop de
    pop bc
    cp #80
    jr z,.n                     ; nothing after all
    bit 5,a
    jr z,.n                     ; not a seek's end
    ld l,a
    and 3
    ld h,a
    ld a,(fd_unit)
    cp h
    jr nz,.n                    ; the other drive's
    ld a,l
    and #D8                     ; abnormal, not ready, no track 0:
    ret nz                      ;   no carry
    ld a,(fd_r+1)               ; the cylinder it is on
    cp c
    scf
    ret z
    or a
    ret

;; fd_sense: SENSE INTERRUPT STATUS -> A = ST0 (&80: nothing was
;; pending), fd_r+1 the cylinder. B, HL lost; the interrupts on.
fd_sense:
    di
    ld hl,fd_sis
    ld b,1
    call fd_out
    call fd_in
    ei
    ld a,(fd_r)
    ret

;; fd_drain: whatever the controller has to say sensed and dropped (a
;; drive's ready line changed, a seek nobody waited for ended). A, B, HL
;; lost.
fd_drain:
    ld b,8
.l:
    in a,(P_SYS)
    and #20
    ret z
    push bc
    call fd_sense
    pop bc
    cp #80
    ret z
    djnz .l
    ret

;; fd_out: HL = command bytes, B = how many -> to the controller. A lost.
fd_out:
    in a,(P_FDCST)
    rlca
    jr nc,fd_out
    rlca
    jr c,.drop                  ; it has something to say: taken, dropped
    ld a,(hl)
    out (P_FDCDAT),a
    inc hl
    ex (sp),hl                  ; (12 us before the status again)
    ex (sp),hl
    djnz fd_out
    ret
.drop:
    in a,(P_FDCDAT)
    jr fd_out
;; fd_in: the controller's result bytes -> fd_r (up to 7, the rest
;; dropped); a transfer not ended yet is waited for, a byte it still
;; offers dropped. A, B, HL lost.
fd_in:
    ld hl,fd_r
    ld b,7
.r:
    in a,(P_FDCST)
    rlca
    jr nc,.r                    ; (RQM)
    rlca
    jr nc,.cmd                  ; (DIO) it wants a byte
    rlca                        ; (EXM) a transfer's byte still:
    in a,(P_FDCDAT)
    jr c,.r                     ;   dropped
    ld (hl),a
    ex (sp),hl
    ex (sp),hl
    ld a,b
    or a
    jr z,.r
    dec b
    inc hl
    jr .r
.cmd:
    rlca                        ; a transfer wanting one more: its end
    jr c,.r                     ;   (an overrun) awaited
    ret                         ; else a command: all read
