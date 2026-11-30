;; CPC Lisp -- files on the TI-84 Plus, in machine page B (pageb.asm
;; includes this). A file is a TI-OS AppVar -- sent from a PC with TiLP
;; (tools/ti84/mk8xv.py makes them), best archived -- named as the file
;; is, without ".LSP": "eliza.lsp" is ELIZA (another extension: the first
;; seven letters and the extension's first, APFELF for "apfel.fas").
;;
;; READING needs no TI-OS: the loader kept TI-OS's used RAM in &82
;; (loader.asm) -- its variable table among it -- so the AppVar is found
;; there: the program table runs down from (progPtr) to (pTemp), an entry
;; being, downwards, its type (&15 an AppVar), T2, version, its address
;; (low, high), page, name length, the name. Page 0: in RAM, at the address
;; (in the kept copy): its size, then its bytes. Another page: archived,
;; the address that page's (&4000-&7FFF): an archive entry -- &FC, its
;; size, type, T2, version, address, page, name length, the name -- then
;; the AppVar's size and bytes, running on into the next page. RS_XFER
;; copies 512 bytes at a time into the file's buffer, from the flash page
;; or &82, seen at &C000 for the copy.
;;
;; WRITING (save, compile-file) is not there yet: TI-OS must make the
;; AppVar, so it must run -- which needs its RAM back and Lisp's put
;; aside meanwhile: a 128 KB TI-84 Plus has the room, a 48 KB one not. An
;; open for writing fails ("cannot open"). Drive M:, the RAM disc
;; (rdisc.asm), works with 128 KB.
;;
;; Here also what the RAM disc borrows: f_fail, and the catalogue's
;; printing (fc_*: the PCW's files.asm, one entry a row on 24 columns).

TS_HDR      equ 8               ; the kept RAM's header (loader.asm: HDR)
TIOS_PTEMP  equ #982E           ; TI-OS's: the program table's end,
TIOS_PROGP  equ #9830           ;   and its start

;; a file's buffer (FILE_BUFSIZE): its state, then 512 bytes of it
FB_KIND     equ 0               ; 1 archived (flash), 2 in TI-OS's RAM
FB_PAGE     equ 1               ; the flash page,
FB_ADDR     equ 2               ;   and the address there (&4000-); in RAM
                                ;   the address as TI-OS has it
FB_LEFT     equ 4               ; bytes still to read into the buffer
FB_IDX      equ 6               ; the next one in it,
FB_CNT      equ 8               ;   and how many it has
FB_DATA     equ 64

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
tv_fps:     dw 0                ; the kept RAM: TI-OS's FPS and OPS (the
tv_ops:     dw 0                ;   header's)
tv_end:     dw 0                ; the program table: its end (pTemp),
tv_prog:    dw 0                ;   its start (progPtr)
tv_p:       dw 0                ; the entry looked at
tv_ent:     defs 15             ; it: the 15 bytes up to its type (+14)
tv_name:    defs 8              ; the AppVar wanted
tv_nl:      db 0                ;   its name's length
tv_tmp:     defs 4
tv_st:      defs 10             ; a file's state, for (dir)'s sizes
    PCODE

;; f_init: from b_init: the kept RAM's FPS and OPS
f_init:
    xor a
    ld (f_drive),a
    ld hl,#C000                 ; (the header: FPS, OPS)
    ld de,tv_fps
    ld bc,4
    ld a,SAVE_PG
    or a
    jp RS_XFER

;; f_fail: no carry, NZ: it failed
f_fail:
    ld a,1
    or a
    ret

;; tr_read: HL = an address of TI-OS's RAM, DE = where, BC = how many ->
;; those bytes of the kept copy there: &8000-(FPS) and (OPS)-&FFFF are kept
;; (one or the other, whole), the rest reads as nothing (left as it is).
;; AF, BC lost; DE past them.
tr_read:
    push bc
    push de
    ex de,hl                    ; DE = the address
    ld hl,(tv_ops)
    or a
    sbc hl,de
    jr z,.hi
    jr c,.hi                    ; at or above OPS
    ld hl,(tv_fps)
    or a
    sbc hl,de
    jr z,.none
    jr c,.none                  ; not below FPS: not kept
    ld hl,TS_HDR-#8000          ; below FPS: the header, then it
    add hl,de
    jr .go
.hi:
    ld hl,(tv_ops)              ; the header, the first part, then this
    ex de,hl
    or a
    sbc hl,de
    ld de,(tv_fps)
    add hl,de
    ld de,TS_HDR-#8000
    add hl,de
.go:
    ld de,#C000
    add hl,de                   ; seen at &C000
    pop de
    pop bc
    ld a,SAVE_PG
    or a                        ; (carry clear: from the page)
    jp RS_XFER
.none:
    pop de
    pop bc
    ex de,hl
    add hl,bc
    ex de,hl
    ret

;; fl_read: IX = a file's buffer (FB_PAGE, FB_ADDR: flash), DE = where, BC
;; = how many -> those bytes, read on into the next page at its end; the
;; buffer's page and address moved on. AF, BC, HL lost; DE past them.
fl_read:
.l:
    ld a,b
    or c
    ret z
    ld l,(ix+FB_ADDR)
    ld h,(ix+FB_ADDR+1)
    push hl
    push de
    ld de,#8000                 ; what is left of the page: &8000 - address
    ex de,hl
    or a
    sbc hl,de                   ; HL = left
    push hl
    or a
    sbc hl,bc
    pop hl
    jr nc,.all                  ; enough: BC
    ld b,h
    ld c,l                      ; less: what is left, BC more after
.all:
    pop de
    ex (sp),hl                  ; HL = the address; (sp) = left
    push bc                     ; this piece
    ld a,h
    add a,#80                   ; &4000- seen at &C000-
    ld h,a
    ld a,(ix+FB_PAGE)
    or a
    call RS_XFER                ; DE past it
    pop bc                      ; this piece
    pop hl                      ; what was left of the page
    or a
    sbc hl,bc
    jr nz,.same
    inc (ix+FB_PAGE)            ; on into the next page
    ld (ix+FB_ADDR),0
    ld (ix+FB_ADDR+1),#40
    jr .more
.same:
    ld l,(ix+FB_ADDR)
    ld h,(ix+FB_ADDR+1)
    add hl,bc
    ld (ix+FB_ADDR),l
    ld (ix+FB_ADDR+1),h
.more:
    ld hl,(tv_tmp)              ; (the whole count: tv_tmp, below)
    or a
    sbc hl,bc
    ld (tv_tmp),hl
    ld b,h
    ld c,l
    jr .l

;; fl_get: IX = a buffer, DE = where, BC = how many: fl_read with its count
;; kept in tv_tmp
fl_get:
    ld (tv_tmp),bc
    jr fl_read

;; tv_name_of: B = a name's length, HL = the name -> tv_name, tv_nl: the
;; AppVar's name for it (above). A drive (A:) is passed over. AF, BC, DE,
;; HL lost.
tv_name_of:
    ld a,b
    cp 3
    jr c,.nod
    inc hl
    ld a,(hl)
    dec hl
    cp ':'
    jr nz,.nod
    inc hl
    inc hl
    dec b
    dec b
.nod:
    ld de,tv_name
    ld c,0                      ; the name's length so far
.l:
    ld a,b
    or a
    jr z,.end
    ld a,(hl)
    inc hl
    dec b
    cp '.'
    jr z,.ext
    call .up
    jr nc,.l                    ; (not a letter or digit: left out)
    ld a,c
    cp 8
    jr nc,.l
    ld a,(hl)                   ; (put back below)
    dec hl
    ld a,(hl)
    inc hl
    call .up
    ld (de),a
    inc de
    inc c
    jr .l
.ext:
    ld a,b                      ; LSP (or nothing): as it is; else the
    or a                        ;   first seven and the extension's first
    jr z,.end
    ld a,(hl)
    call .up
    jr nc,.end
    cp 'L'
    jr nz,.other
    ld a,b
    cp 3
    jr nz,.other
    inc hl
    ld a,(hl)
    and #DF
    cp 'S'
    jr nz,.oth1
    inc hl
    ld a,(hl)
    and #DF
    cp 'P'
    jr z,.end
    dec hl
.oth1:
    dec hl
    ld a,(hl)
    call .up
.other:
    push af
    ld a,c
    cp 8
    jr c,.room
    dec de                      ; a full name: its eighth becomes it
    dec c
.room:
    cp 7
    jr c,.put
    jr z,.put
.put:
    pop af
    ld (de),a
    inc de
    inc c
.end:
    ld a,c
    ld (tv_nl),a
    ret
;; .up: A = a character -> carry and A in capitals if a letter or digit
.up:
    cp '0'
    ccf
    ret nc
    cp '9'+1
    ret c
    and #DF
    cp 'A'
    ccf
    ret nc
    cp 'Z'+1
    ret

;; tv_first, tv_next: through the program table: -> carry and tv_ent, tv_p
;; the next entry; no carry at the table's end
tv_first:
    ld hl,TIOS_PTEMP
    ld de,tv_end
    ld bc,4
    call tr_read                ; tv_end, tv_prog
    ld hl,(tv_prog)
    ld (tv_p),hl
    jr tv_look
tv_next:
    ld hl,(tv_p)                ; the next: 7 and the name's length down
    ld a,(tv_ent+8)
    add a,7
    ld e,a
    ld d,0
    or a
    sbc hl,de
    ld (tv_p),hl
tv_look:
    ld hl,(tv_p)
    ld de,(tv_end)
    or a
    sbc hl,de
    jr z,.end                   ; at the end, or past it: no more
    jr c,.end
    ld hl,(tv_p)                ; the entry's seven bytes, up to its type
    ld de,-6
    add hl,de
    ld de,tv_ent+8
    ld bc,7
    call tr_read
    ld a,(tv_ent+8)             ; then its name, under them (never below
    cp 9                        ;   the table: a wider read could start
    jr c,.nl                    ;   under what was kept)
    ld a,8
    ld (tv_ent+8),a
.nl:
    ld c,a
    ld b,0
    ld hl,(tv_p)
    ld de,-6
    add hl,de
    or a
    sbc hl,bc                   ; its name's lowest byte
    ld de,tv_ent+8
    ex de,hl
    or a
    sbc hl,bc
    ex de,hl                    ; DE = where that goes (tv_ent+8-NL)
    call tr_read
    scf
    ret
.end:
    or a
    ret

;; tv_find: -> carry and tv_ent the AppVar named tv_name, tv_nl
tv_find:
    call tv_first
.l:
    ret nc
    ld a,(tv_ent+14)
    and #1F
    cp #15
    jr nz,.next
    ld a,(tv_nl)
    ld b,a
    ld a,(tv_ent+8)
    cp b
    jr nz,.next
    ld hl,tv_ent+7              ; its name runs down from +7
    ld de,tv_name
.c:
    ld a,(de)
    cp (hl)
    jr nz,.next
    inc de
    dec hl
    djnz .c
    scf
    ret
.next:
    call tv_next
    jr .l

;; tv_data: tv_ent an AppVar, IX = a buffer -> its state: where its bytes
;; are and how many (its size read first). AF, BC, DE, HL lost.
tv_data:
    ld a,(tv_ent+11)            ; its address: low at +11, high at +10
    ld l,a                      ;   (the table runs downwards)
    ld a,(tv_ent+10)
    ld h,a
    ld a,(tv_ent+9)             ; its page
    or a
    jr z,.ram
    ld (ix+FB_KIND),1           ; archived: past the archive entry's head
    ld (ix+FB_PAGE),a
    ld a,(tv_ent+8)
    add a,10                    ; (&FC, size 2, type, T2, version, address
    ld e,a                      ;   2, page, name length: 10, the name)
    ld d,0
    add hl,de
    ld a,h                      ; (on into the next page)
    cp #80
    jr c,.in
    sub #40
    ld h,a
    inc (ix+FB_PAGE)
.in:
    ld (ix+FB_ADDR),l
    ld (ix+FB_ADDR+1),h
    ld de,tv_tmp+2              ; its size: two bytes there
    ld bc,2
    call fl_get
    jr .size
.ram:
    ld (ix+FB_KIND),2
    push hl
    ld de,tv_tmp+2
    ld bc,2
    call tr_read
    pop hl
    inc hl
    inc hl
    ld (ix+FB_ADDR),l
    ld (ix+FB_ADDR+1),h
.size:
    ld hl,(tv_tmp+2)
    ld (ix+FB_LEFT),l
    ld (ix+FB_LEFT+1),h
    xor a
    ld (ix+FB_IDX),a
    ld (ix+FB_IDX+1),a
    ld (ix+FB_CNT),a
    ld (ix+FB_CNT+1),a
    ret

;; FILE_IOPEN: B = the name's length, HL = the name, DE = the buffer ->
;; carry if the AppVar is there (M:'s files open by M_RDIN: rdisc.asm)
b_file_iopen:
    xor a
    ld (fi_rd),a
    push ix
    push de
    call tv_name_of
    call tv_find
    pop ix
    jr nc,.no
    call tv_data
    ld (fi_buf),ix
    pop ix
    scf
    ret
.no:
    pop ix
    jp f_fail

;; FILE_OOPEN: for writing -- not yet (above); M:'s by M_RDOUT
b_file_oopen:
    xor a
    ld (fo_rd),a
    jp f_fail

;; tv_getc: IX = an open file's buffer -> carry and A = its next byte; no
;; carry, NZ at its end. 512 bytes at a time into the buffer.
tv_getc:
    ld l,(ix+FB_IDX)
    ld h,(ix+FB_IDX+1)
    ld e,(ix+FB_CNT)
    ld d,(ix+FB_CNT+1)
    or a
    sbc hl,de
    jr c,.have
    ld l,(ix+FB_LEFT)           ; the buffer empty: more
    ld h,(ix+FB_LEFT+1)
    ld a,h
    or l
    jp z,f_fail                 ; the end
    ld bc,512
    or a
    sbc hl,bc
    jr nc,.big
    add hl,bc                   ; less than 512: all of it
    ld b,h
    ld c,l
    ld hl,0
.big:
    ld (ix+FB_LEFT),l
    ld (ix+FB_LEFT+1),h
    ld (ix+FB_CNT),c
    ld (ix+FB_CNT+1),b
    xor a
    ld (ix+FB_IDX),a
    ld (ix+FB_IDX+1),a
    push ix
    pop hl
    ld de,FB_DATA
    add hl,de
    ex de,hl                    ; DE = the buffer's data
    ld a,(ix+FB_KIND)
    cp 1
    jr nz,.ram
    call fl_get
    jr tv_getc
.ram:
    ld l,(ix+FB_ADDR)
    ld h,(ix+FB_ADDR+1)
    push hl
    push bc
    call tr_read
    pop bc
    pop hl
    add hl,bc
    ld (ix+FB_ADDR),l
    ld (ix+FB_ADDR+1),h
    jr tv_getc
.have:
    ld l,(ix+FB_IDX)
    ld h,(ix+FB_IDX+1)
    push hl
    inc hl
    ld (ix+FB_IDX),l
    ld (ix+FB_IDX+1),h
    pop hl
    push ix
    pop de
    add hl,de
    ld de,FB_DATA
    add hl,de
    ld a,(hl)
    scf
    ret

;; FILE_GETC: -> carry and A = the next byte; NZ and no carry at the end
b_file_getc:
    push bc
    push de
    push hl
    push ix
    push iy
    ld ix,(fi_buf)
    ld a,(fi_rd)
    or a
    jr nz,.rd
    ld a,(fi_buf+1)
    or a
    call nz,tv_getc
    jr nz,f_out
    jr c,f_out
    call f_fail                 ; (none open)
    jr f_out
.rd:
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

;; FILE_CAT: DE = a buffer -> the AppVars listed: each one's name, a *
;; if archived, its size; then how many
b_file_cat:
    push bc
    push de
    push hl
    push ix
    xor a
    ld (fc_cnt),a
    ld (fc_n),a
    call tv_first
.l:
    jr nc,.end
    ld a,(tv_ent+14)
    and #1F
    cp #15
    jr nz,.next
    ld hl,fc_cnt
    inc (hl)
    ld a,(tv_ent+8)             ; the name, down from +7
    ld b,a
    ld hl,tv_ent+7
.n:
    ld a,(hl)
    call fc_out
    dec hl
    djnz .n
    ld b,9
    call fc_to
    ld a,(tv_ent+9)             ; archived?
    or a
    ld a,' '
    jr z,.ram
    ld a,'*'
.ram:
    call fc_out
    ld ix,tv_st                 ; its size: tv_data's
    call tv_data
    ld l,(ix+FB_LEFT)
    ld h,(ix+FB_LEFT+1)
    call fc_num
    call fc_nl
.next:
    call tv_next
    jr .l
.end:
    ld a,(fc_cnt)
    ld l,a
    ld h,0
    call fc_num
    ld hl,fc_files
.m:
    ld a,(hl)
    or a
    jr z,.x
    call fc_out
    inc hl
    jr .m
.x:
    call fc_nl
    pop ix
    pop hl
    pop de
    pop bc
    scf
    ret
fc_files:   db " files (* archived)",0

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
