;; PCWCOPY -- a 3" disc copier for the CPC: from one drive to the other,
;; track by track. Made for CPC Lisp's PCW discs (cpc-lisp-*-pcw.dsk): the
;; image on a Gotek, which serves a .dsk as the disc it describes, and a
;; disc to write in the CPC's 3" drive -- the PCW 8256's own drive is the
;; same, one side, 40 tracks.
;;
;; The disc is the PCW 8256's: 40 tracks of nine 512-byte sectors numbered
;; 1-9. AMSDOS cannot read it (to AMSDOS a sector 1 means the IBM format,
;; eight sectors), so this talks to the uPD765 itself, polled as AMSDOS
;; does, the interrupts off for each transfer. A CPC disc (sectors &C1-&C9,
;; or &41-&49) is copied as well: the first sector number the source shows
;; says which. Each track is read from the source, formatted on the target
;; with the same numbers -- interleaved 1 6 2 7 3 8 4 9 5, as both machines
;; format -- written, read back and compared.
;;
;; Any CPC with two drives (a 464 with its DDI-1, a 664, a 6128): RUN"PCWCOPY
;; from its disc (pcwcopy.dsk, which mach/pcw/post-build.sh makes), then
;; the image on the Gotek. The firmware is called only through vectors below
;; &BD37 (the same on all three). The CPC's FDC has no terminal count: a
;; transfer ends past its last sector with "end of cylinder", as AMSDOS's
;; do. Tested in MAME (a 6128 with two drives, both ways, the PCW's and a
;; CPC's format; a 464 with its DDI-1's one drive), the target a .dsk kept in
;; memory: MAME 0.285 crashes writing an .mfi back. It worked on the real
;; machines (2026-12-15): a 464 with its DDI-1 and a Gotek, for a PCW 8256.

TXT_OUTPUT      equ #BB5A
KM_WAIT_CHAR    equ #BB06
KM_READ_CHAR    equ #BB09
SCR_SET_MODE    equ #BC0E
KL_TIME_PLEASE  equ #BD0D

FDC             equ #FB7E       ; the main status register; data at &FB7F
MOTOR           equ #FA7E

TRACKS          equ 40
SPT             equ 9
TRACKLEN        equ SPT*512
K_ESC           equ #FC

BUF             equ #5000       ; a track as read from the source
VBUF            equ BUF+TRACKLEN ; and from the target, to compare

    org #4000
start:
    ld a,1
    call SCR_SET_MODE           ; mode 1, cleared
    ld hl,m_title
    call puts
which:
    ld hl,m_which
    call puts
.k:
    call getkey
    and #DF
    ld b,0
    cp 'A'
    jr z,.got
    inc b
    cp 'B'
    jr nz,.k
.got:
    ld a,b
    ld (tgt),a
    xor 1
    ld (src),a
    add a,'A'
    ld (m_src),a
    ld (m_src2),a
    ld a,(tgt)
    add a,'A'
    call TXT_OUTPUT
    ld (m_tgt),a
    ld (m_tgt2),a
    ld (m_tgt3),a
    call nl
    call nl

;; one copy
again:
    ld hl,m_ready
    call puts
.k:
    call getkey
    cp ' '
    jr nz,.k
    call nl
    call motor_on
    ld hl,c_spec
    call fdc_cmd
    ld a,(src)
    call recal
    ld a,(tgt)
    call recal
    ld a,(tgt)                  ; the target: a disc in it, not protected
    call drive_st
    ld hl,m_nodisc
    bit 5,a
    jp z,oops
    ld hl,m_wp
    bit 6,a
    jp nz,oops
    ld a,(src)                  ; the source's format
    call drive_st
    ld hl,m_nosrc
    bit 5,a
    jp z,oops
    xor a
    ld (trk),a
    ld a,(src)
    call seek
    ld a,(src)
    ld (c_rid+2),a
    ld hl,c_rid
    call fdc_cmd
    call fdc_res
    ld hl,m_noread
    ld a,(fres)
    and #C0
    jp nz,oops_st
    ld a,(fres+6)                ; N: 512 bytes
    cp 2
    jp nz,oops_st
    ld a,(fres+5)                ; R: 1-9 in its low nibble
    ld b,a
    and #0F
    jp z,oops_st
    cp SPT+1
    jp nc,oops_st
    ld a,b
    and #F0
    inc a
    ld (base),a
    ld hl,m_fpcw
    cp 1
    jr z,.f
    ld hl,m_fdata
    cp #C1
    jr z,.f
    ld hl,m_fsys
    cp #41
    jr z,.f
    ld hl,m_fother
    call puts
    ld a,(base)
    call hex
    ld hl,m_dash
    call puts
    ld a,(base)
    add a,SPT-1
    call hex
    ld hl,m_close
.f:
    call puts
    call nl

;; each track: read it, then format, write, read back, compare
.t:
    ld hl,m_track
    call puts
    ld a,(trk)
    call dec2
    ld hl,m_of
    call puts
    call KM_READ_CHAR           ; ESC stops between tracks
    jr nc,.go
    cp K_ESC
    ld hl,m_stopped
    jp z,oops
.go:
    call read_src
    ld hl,m_rdbad
    jp nc,oops_st
    call write_tgt
    ld hl,m_wrbad
    jp nc,oops_st
    ld a,(trk)
    inc a
    ld (trk),a
    cp TRACKS
    jr c,.t
    call motor_off
    ld hl,m_done
    call puts
    jp again

;; a failure: the message at HL (oops_st: and the controller's ST0-ST2),
;; then the next copy may start
oops_st:
    push hl
    call motor_off
    call nl
    ld hl,m_trk2
    call puts
    ld a,(trk)
    call dec2
    ld a,':'
    call TXT_OUTPUT
    pop hl
    call puts
    ld hl,m_st
    call puts
    ld hl,fres
    ld b,3
.s:
    ld a,' '
    call TXT_OUTPUT
    ld a,(hl)
    call hex
    inc hl
    djnz .s
    ld a,')'
    call TXT_OUTPUT
    call nl
    call nl
    jp again
oops:
    push hl
    call motor_off
    call nl
    pop hl
    call puts
    call nl
    call nl
    jp again

;; read_src: track (trk) of the source into BUF, five tries (a
;; recalibration after the second) -> carry if it went
read_src:
    ld a,5
    ld (tries),a
.l:
    ld a,(src)
    call seek
    ld a,(src)
    ld hl,c_read
    call rw_cmd
    di
    call fdc_cmd
    ld hl,BUF
    call x_read
    call fdc_res
    ei
    call st_ok
    ret c
    ld a,(tries)
    dec a
    ld (tries),a
    ret z                       ; no carry
    cp 3
    jr nz,.l
    ld a,(src)
    call recal
    jr .l

;; write_tgt: format track (trk) of the target, write BUF there, read it
;; back into VBUF, compare -- three tries -> carry if it went
write_tgt:
    ld a,3
    ld (tries),a
.l:
    ld a,(tgt)
    call seek
    ld a,(tgt)                  ; format
    ld (c_fmt+2),a
    ld hl,fmt_ids               ; the sectors' IDs: C H R N each
    ld a,(trk)
    ld c,a
    ld a,(base)
    ld b,a
    ld de,order
    ld a,SPT
.id:
    ld (hl),c
    inc hl
    ld (hl),0
    inc hl
    push af
    ld a,(de)
    add a,b
    ld (hl),a
    pop af
    inc hl
    ld (hl),2
    inc hl
    inc de
    dec a
    jr nz,.id
    ld hl,c_fmt
    di
    call fdc_cmd
    ld hl,fmt_ids
    call x_write
    call fdc_res
    ei
    call st_ok
    jr nc,.no
    ld a,(tgt)                  ; write
    ld hl,c_write
    call rw_cmd
    di
    call fdc_cmd
    ld hl,BUF
    call x_write
    call fdc_res
    ei
    call st_ok
    jr nc,.no
    ld a,(tgt)                  ; read back
    ld hl,c_read
    call rw_cmd
    di
    call fdc_cmd
    ld hl,VBUF
    call x_read
    call fdc_res
    ei
    call st_ok
    jr nc,.no
    ld hl,BUF                   ; compare
    ld de,VBUF
    ld bc,TRACKLEN
.c:
    ld a,(de)
    cp (hl)
    jr nz,.diff
    inc hl
    inc de
    dec bc
    ld a,b
    or c
    jr nz,.c
    scf
    ret
.diff:
    ld hl,fres                   ; ST0-ST2 say nothing then: FF FF FF
    ld (hl),#FF
    inc hl
    ld (hl),#FF
    inc hl
    ld (hl),#FF
.no:
    ld a,(tries)
    dec a
    ld (tries),a
    jp nz,.l
    or a                        ; no carry
    ret

;; rw_cmd: A = the drive, HL = c_read or c_write -> the command filled in
;; for track (trk), all nine sectors; HL kept
rw_cmd:
    push hl
    inc hl
    inc hl
    ld (hl),a                   ; unit, head 0
    inc hl
    ld a,(trk)
    ld (hl),a                   ; C
    inc hl
    ld (hl),0                   ; H
    inc hl
    ld a,(base)
    ld (hl),a                   ; R: the first
    inc hl
    ld (hl),2                   ; N
    inc hl
    add a,SPT-1
    ld (hl),a                   ; EOT: the last
    pop hl
    ret

;; st_ok: the result bytes -> carry if the transfer went: a normal end, or
;; the "abnormal" one with only "end of cylinder" (no terminal count here)
st_ok:
    ld a,(fres)
    and #C0
    jr z,.ok
    cp #40
    jr nz,.bad
    ld a,(fres+1)
    cp #80
    jr nz,.bad
    ld a,(fres+2)
    or a
    jr nz,.bad
.ok:
    scf
    ret
.bad:
    or a
    ret

;; the controller

;; fdc_cmd: HL = a command (its length, then its bytes) -> sent. A result
;; left waiting is read and dropped first. HL, BC, D, A spoilt.
fdc_cmd:
    ld d,(hl)
    inc hl
    ld bc,FDC
.l:
    in a,(c)
    add a,a
    jr nc,.l                    ; not ready for a byte
    add a,a
    jr nc,.out
    inc c                       ; it has a byte for us: drop it
    in a,(c)
    dec c
    call delay
    jr .l
.out:
    inc c
    ld a,(hl)
    out (c),a
    dec c
    inc hl
    call delay
    dec d
    jr nz,.l
    ret

;; fdc_res: the result phase -> its bytes in fres (seven at most)
fdc_res:
    ld hl,fres
    ld d,8
    ld bc,FDC
.l:
    in a,(c)
    add a,a
    jr nc,.l
    add a,a
    ret nc                      ; it waits for a command: over
    inc c
    in a,(c)
    dec c
    ld (hl),a
    dec d
    jr z,.skip
    inc hl
.skip:
    call delay
    jr .l

;; the status register takes a moment after each byte
delay:
    ex (sp),hl
    ex (sp),hl
    ret

;; x_read, x_write: the execution phase, a byte every 32 us, to or from HL
;; (the interrupts off). Ends when the controller goes over to its results.
x_read:
    ld bc,FDC
.l:
    in a,(c)
    jp p,.l
    and #20
    ret z
    inc c
    in a,(c)
    ld (hl),a
    dec c
    inc hl
    jp .l
x_write:
    ld bc,FDC
.l:
    in a,(c)
    jp p,.l
    and #20
    ret z
    inc c
    ld a,(hl)
    out (c),a
    dec c
    inc hl
    jp .l

;; seek: A = the drive -> its head on track (trk), and settled
seek:
    ld (c_seek+2),a
    ld a,(trk)
    ld (c_seek+3),a
    ld hl,c_seek
    call fdc_cmd
    call sense
    ld hl,5                     ; 15 ms or so
    jp wait

;; recal: A = the drive -> its head on track 0 (twice: a recalibration
;; gives up after 77 steps)
recal:
    ld (c_recal+2),a
    ld hl,c_recal
    call fdc_cmd
    call sense
    ld a,(fres)
    and #10                     ; equipment check: not there yet
    ret z
    ld hl,c_recal
    call fdc_cmd
    jp sense

;; sense: wait for a seek's or a recalibration's end -> ST0 in fres
sense:
    ld hl,c_sis
    call fdc_cmd
    call fdc_res
    ld a,(fres)
    cp #80                      ; nothing to tell yet
    jr z,sense
    bit 5,a                     ; a drive's ready changed, not a seek
    jr z,sense
    ret

;; drive_st: A = the drive -> A = its ST3 (bit 5 ready, 6 write-protected)
drive_st:
    ld (c_sds+2),a
    ld hl,c_sds
    call fdc_cmd
    call fdc_res
    ld a,(fres)
    ret

;; the motors (both drives' at once), and a second to come up to speed
motor_on:
    ld bc,MOTOR
    ld a,1
    out (c),a
    ld hl,300
    jp wait
motor_off:
    ld bc,MOTOR
    xor a
    out (c),a
    ret

;; wait: HL = 1/300 s
wait:
    push hl
    call KL_TIME_PLEASE
    pop de
    add hl,de
    ld (tend),hl
.l:
    call KL_TIME_PLEASE
    ld de,(tend)
    or a
    sbc hl,de
    jp m,.l
    ret

;; the screen and the keys

;; getkey: a key -> A; ESC resets the CPC
getkey:
    call KM_WAIT_CHAR
    cp K_ESC
    ret nz
    call motor_off
    rst 0

;; puts: HL = text, ended by 0
puts:
    ld a,(hl)
    or a
    ret z
    call TXT_OUTPUT
    inc hl
    jr puts
nl:
    ld a,13
    call TXT_OUTPUT
    ld a,10
    jp TXT_OUTPUT

;; dec2: A (0-99) in two digits
dec2:
    ld b,'0'-1
.t:
    inc b
    sub 10
    jr nc,.t
    add a,'0'+10
    push af
    ld a,b
    call TXT_OUTPUT
    pop af
    jp TXT_OUTPUT

;; hex: A in two hex digits
hex:
    push af
    rrca
    rrca
    rrca
    rrca
    call .d
    pop af
.d:
    and #0F
    add a,'0'
    cp '9'+1
    jr c,.p
    add a,7
.p:
    jp TXT_OUTPUT

;; the commands: their length, then their bytes
c_spec:     db 3, #03, #A1, #03     ; SPECIFY: 12 ms steps, no DMA
c_recal:    db 2, #07, 0            ; RECALIBRATE
c_seek:     db 3, #0F, 0, 0         ; SEEK
c_sis:      db 1, #08               ; SENSE INTERRUPT STATUS
c_sds:      db 2, #04, 0            ; SENSE DRIVE STATUS
c_rid:      db 2, #4A, 0            ; READ ID (MFM)
c_read:     db 9, #46, 0, 0, 0, 0, 2, 0, #2A, #FF   ; READ DATA (MFM)
c_write:    db 9, #45, 0, 0, 0, 0, 2, 0, #2A, #FF   ; WRITE DATA (MFM)
c_fmt:      db 6, #4D, 0, 2, SPT, #52, #E5          ; FORMAT A TRACK

order:      db 0, 5, 1, 6, 2, 7, 3, 8, 4    ; along the track, from the base

src:        db 1
tgt:        db 0
trk:        db 0
base:       db 1
tries:      db 0
tend:       dw 0
fres:        defs 8, 0
fmt_ids:    defs SPT*4, 0

;; the words: 39 characters a line at most (40 would leave a blank line)
m_title:
    db "PCWCOPY: CPC Lisp's 3-inch disc copier",13,10
    db 13,10
    db "It copies a disc from one drive to the",13,10
    db "other, track by track: a PCW 8256 disc",13,10
    db "(sectors 1-9, 180K) or a CPC one. Each",13,10
    db "track is read back and compared.",13,10
    db 13,10,0
m_which:
    db "Which drive has the disc to write,",13,10
    db "A or B? (ESC ends)",0
m_ready:
    db "Source: drive "
m_src:
    db "B. On a Gotek, choose",13,10
    db "the PCW disc's image now.",13,10
    db "Target: drive "
m_tgt:
    db "A. Its disc is wiped.",13,10
    db "SPACE copies, ESC ends.",13,10,0
m_nodisc:
    db "There is no disc in drive "
m_tgt2:
    db "A.",0
m_wp:
    db "The disc in drive "
m_tgt3:
    db "A is write-protected.",0
m_nosrc:
    db "There is no disc in drive "
m_src2:
    db "B.",0
m_noread:
    db " the source is not a disc I know",0
m_fpcw:
    db "A PCW disc (sectors 1-9)",0
m_fdata:
    db "A CPC data disc",0
m_fsys:
    db "A CPC system disc",0
m_fother:
    db "Sectors &",0
m_dash:
    db "-&",0
m_close:
    db 0
m_track:
    db 13,"Track ",0
m_of:
    db " of 40 ",0
m_trk2:
    db "Track ",0
m_rdbad:
    db " the source cannot be read",0
m_wrbad:
    db " it would not write",0
m_st:
    db 13,10,"(the controller said",0
m_stopped:
    db "Stopped: the disc is not finished.",0
m_done:
    db 13,10,"Done: 40 tracks, each one checked.",13,10,13,10,0

end:
    assert end <= BUF
