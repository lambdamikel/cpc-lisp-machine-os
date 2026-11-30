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
;; WRITING needs no TI-OS either: the AppVar is made in the kept copy, as
;; TI-OS makes one (watched in TilEm: tools/ti84/ti84run's ram command),
;; and (quit) hands it to TI-OS with the rest. Its data goes in at
;; (newDataPtr) -- what lies above (the Y= equations' data) moves up, and
;; every table entry pointing there, in the symbol table (from symTable
;; down, 9 bytes each) and the program table, moves with it; newDataPtr,
;; tempMem, fpBase and FPS go up by its size. Its entry goes in at (pTemp)
;; (type &15, T2 0, version 0, the address, page 0, the name's length, the
;; name), and pTemp, OPBase and OPS go down by it. TI-OS must have no
;; temporary variables and empty stacks then, as it has when an app starts
;; (tw_can). While the file is open, what lies above newDataPtr in the copy
;; waits at the top of &82 (tw_g: how far it moved), the data written
;; below it; at the close it comes down after the data, the entry goes in,
;; the pointers and the header are brought up to date, and the copy is
;; added up again for (quit)'s check. Writing over an AppVar in RAM, or
;; deleting one, takes it out the other way (tv_del); an archived one
;; cannot be changed (flash is TI-OS's to write): "cannot open". Room: the
;; copy has 16 KB (some 7 KB left after TI-OS's own); and a later start of
;; Lisp needs it all to be less than 16 KB (archive files in TI-OS: 2ND
;; MEM). Drive M:, the RAM disc (rdisc.asm), works with 128 KB.
;;
;; Here also what the RAM disc borrows: f_fail, and the catalogue's
;; printing (fc_*: the PCW's files.asm, one entry a row on 24 columns).

TS_HDR      equ 8               ; the kept RAM's header (loader.asm: HDR)
TS_TOP      equ #4000           ;   and the page's size
T_TEMPMEM   equ #9820           ; TI-OS's pointers (ti83plus.inc)
T_FPBASE    equ #9822
T_FPS       equ #9824
T_OPBASE    equ #9826
T_OPS       equ #9828
TIOS_PTEMP  equ #982E           ; the program table's end,
TIOS_PROGP  equ #9830           ;   and its start
T_NEWDATA   equ #9832
T_SYMTAB    equ #FE66           ; the symbol table's first entry
SP_CH       equ 128             ; sp_move's and sp_sum's pieces

;; a file's buffer (FILE_BUFSIZE): its state, then 512 bytes of it
FB_KIND     equ 0               ; 1 archived (flash), 2 in TI-OS's RAM, 3
                                ;   being written (FB_CNT: in FB_DATA)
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
tw_g:       dw 0                ; writing: how far the copy above
tw_ndp:     dw 0                ;   newDataPtr (this) waits up, 0 if not
tw_pos:     dw 0                ; where the next bytes go (at &C000),
tw_lim:     dw 0                ;   and where they must stop
tw_e:       db 0                ; the entry's size: 7 and the name
tw_l:       dw 0                ; the data's: 2 and the bytes
tw_x:       dw 0                ; tw_adjust: from this address on,
tw_d:       dw 0                ;   so much added
tw_w:       dw 0                ; a word
tw_p:       dw 0                ; writing: the data's place (at &C000)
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

;; tr_addr: HL = an address of TI-OS's RAM -> HL = where its byte is in
;; the kept copy, seen at &C000; carry if it is not kept: &8000-(FPS) and
;; (OPS)-&FFFF are, after the header. While a file is written, what lies
;; from newDataPtr up waits tw_g higher. DE, BC kept.
tr_addr:
    push de
    push hl                     ; the address
    ex de,hl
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
    ld hl,#C000+TS_HDR-#8000    ; below FPS: the header, then it
    add hl,de
    jr .sh
.hi:
    ex de,hl                    ; the header, the first part, then this
    ld de,(tv_ops)
    or a
    sbc hl,de
    ld de,(tv_fps)
    add hl,de
    ld de,#C000+TS_HDR-#8000
    add hl,de
.sh:
    ex (sp),hl                  ; HL = the address
    ld de,(tw_ndp)
    or a
    sbc hl,de
    pop hl
    jr c,.x                     ; below newDataPtr: where it was
    ld de,(tw_g)
    add hl,de
.x:
    pop de
    or a
    ret
.none:
    pop hl
    pop de
    scf
    ret

;; tr_read: HL = an address of TI-OS's RAM, DE = where, BC = how many ->
;; those bytes of the kept copy there (one part or the other, whole); what
;; is not kept reads as nothing (left as it is). AF, BC, HL lost; DE past
;; them.
tr_read:
    call tr_addr
    jr c,.none
    ld a,SAVE_PG
    jp RS_XFER
.none:
    ex de,hl
    add hl,bc
    ex de,hl
    ret

;; tr_write: HL = an address of TI-OS's RAM, DE = whence, BC = how many ->
;; written into the kept copy (what is not kept: nothing). AF, BC, DE, HL
;; lost.
tr_write:
    call tr_addr
    ret c
    ex de,hl
    ld a,SAVE_PG
    jp RS_XFER

;; tr_word: HL = an address of TI-OS's RAM -> HL = the word there (the
;; kept copy's). AF, BC lost.
tr_word:
    push de
    ld de,tw_w
    ld bc,2
    call tr_read
    ld hl,(tw_w)
    pop de
    ret

;; tr_addw: HL = an address of TI-OS's RAM, DE = so much -> added to the
;; word there in the kept copy. AF, BC, DE, HL lost.
tr_addw:
    push hl
    call tr_word
    add hl,de
    ld (tw_w),hl
    pop hl
    ld de,tw_w
    ld bc,2
    jp tr_write

;; sp_move: HL = whence, DE = where, BC = how many, in &82 seen at &C000
;; (tr_addr's places) -> moved, overlapping or not: SP_CH bytes at a time
;; through a buffer on the stack. AF, BC, DE, HL lost.
sp_move:
    ld a,b
    or c
    ret z
    push ix
    ld ix,-SP_CH
    add ix,sp
    ld sp,ix                    ; IX: the buffer
    push hl
    or a
    sbc hl,de
    pop hl
    jr c,.back                  ; up: the last piece first
.fwd:
    ld a,b
    or c
    jr z,.done
    push bc                     ; what is left
    call .piece
    push bc
    push de
    push ix
    pop de
    ld a,SAVE_PG
    call RS_XFER                ; the piece into the buffer; HL past it
    pop de
    pop bc
    push hl
    push bc
    push ix
    pop hl
    ld a,SAVE_PG
    call RS_XFER                ; and out again; DE past it
    pop bc
    pop hl
    ex (sp),hl
    or a
    sbc hl,bc
    ld b,h
    ld c,l
    pop hl
    jr .fwd
.back:
    add hl,bc                   ; from the ends down
    ex de,hl
    add hl,bc
    ex de,hl
.bl:
    ld a,b
    or c
    jr z,.done
    push bc                     ; what is left
    call .piece
    or a
    sbc hl,bc                   ; this piece's start, both
    ex de,hl
    or a
    sbc hl,bc
    ex de,hl
    push hl
    push de
    push bc
    push ix
    pop de
    ld a,SAVE_PG
    call RS_XFER                ; into the buffer
    pop bc
    pop de
    push de
    push bc
    push ix
    pop hl
    ld a,SAVE_PG
    call RS_XFER                ; and out again
    pop bc
    pop de
    pop hl
    ex (sp),hl
    or a
    sbc hl,bc
    ld b,h
    ld c,l
    pop hl
    jr .bl
.done:
    ld hl,SP_CH
    add hl,sp
    ld sp,hl
    pop ix
    ret
;; .piece: BC = what is left -> BC = this piece: SP_CH at most
.piece:
    ld a,b
    or a
    jr nz,.ch
    ld a,c
    cp SP_CH
    ret c
.ch:
    ld bc,SP_CH
    ret

;; sp_used: -> HL = where the kept copy ends, at &C000 (the header, both
;; parts: from tv_fps, tv_ops). AF, DE lost.
sp_used:
    ld hl,(tv_fps)
    ld de,(tv_ops)
    or a
    sbc hl,de                   ; FPS - OPS = (FPS - &8000) + (&10000 - OPS)
    ld de,#C000+TS_HDR-#8000    ;   - &8000
    add hl,de
    ret

;; sp_seal: the header (FPS, OPS: tv_fps, tv_ops) and the sum brought up to
;; date: the copy's bytes added up as the loader adds up TI-OS's (SUMR: a
;; byte at a time into 16 bits), which (quit) checks. AF, BC, DE, HL lost.
sp_seal:
    ld hl,tv_fps
    ld de,#C000
    ld bc,4
    ld a,SAVE_PG
    call RS_XFER
    push ix
    ld ix,-SP_CH
    add ix,sp
    ld sp,ix
    call sp_used
    ld de,#C000+TS_HDR
    or a
    sbc hl,de
    ld b,h
    ld c,l                      ; BC: how many
    ex de,hl                    ; HL: whence
    ld de,0                     ; DE: the sum
.l:
    ld a,b
    or c
    jr z,.end
    push bc
    call sp_move.piece
    push bc
    push de
    push ix
    pop de
    ld a,SAVE_PG
    call RS_XFER                ; HL past the piece
    pop de
    pop bc
    push hl
    push ix
    pop hl
    push bc
.s:
    ld a,(hl)
    inc hl
    add a,e
    ld e,a
    jr nc,.n
    inc d
.n:
    dec bc
    ld a,b
    or c
    jr nz,.s
    pop bc
    pop hl
    ex (sp),hl
    or a
    sbc hl,bc
    ld b,h
    ld c,l
    pop hl
    jr .l
.end:
    ld (tw_w),de
    ld hl,SP_CH
    add hl,sp
    ld sp,hl
    pop ix
    ld hl,tw_w
    ld de,#C004
    ld bc,2
    ld a,SAVE_PG
    jp RS_XFER

;; tw_adjust: every table entry with page 0 whose address is (tw_x) or
;; above gets (tw_d) added: the symbol table's (from symTable down to
;; progPtr, 9 bytes each), then the program table's (tv_first). Uses
;; tv_ent, tv_p. AF, BC, DE, HL lost.
tw_adjust:
    ld hl,TIOS_PROGP
    call tr_word
    ld (tv_prog),hl
    ld hl,T_SYMTAB
.sl:
    ld (tv_p),hl
    ld de,(tv_prog)
    or a
    sbc hl,de
    jr z,.prog
    jr c,.prog
    call tw_read7
    call tw_one
    ld hl,(tv_p)
    ld de,-9
    add hl,de
    jr .sl
.prog:
    call tv_first
.pl:
    ret nc
    call tw_one
    call tv_next
    jr .pl
;; tw_read7: the seven bytes up to (tv_p)'s type into tv_ent+8..+14
tw_read7:
    ld hl,(tv_p)
    ld de,-6
    add hl,de
    ld de,tv_ent+8
    ld bc,7
    jp tr_read
;; tw_one: tv_ent's entry (at tv_p) adjusted, if it is one to adjust
tw_one:
    ld a,(tv_ent+9)             ; its page
    or a
    ret nz
    ld a,(tv_ent+11)
    ld l,a
    ld a,(tv_ent+10)
    ld h,a                      ; its address
    push hl
    ld de,(tw_x)
    or a
    sbc hl,de
    pop hl
    ret c                       ; below: as it is
    ld de,(tw_d)
    add hl,de
    ld a,h
    ld (tv_ent+10),a
    ld a,l
    ld (tv_ent+11),a
    ld hl,(tv_p)
    dec hl
    dec hl
    dec hl
    dec hl                      ; p-4: high, then low
    ld de,tv_ent+10
    ld bc,2
    jp tr_write

;; tw_can: -> carry if TI-OS's RAM is as an app finds it: no temporary
;; data (tempMem = fpBase = FPS), no temporary entries and nothing on the
;; operator stack (pTemp = OPBase = OPS), its FPS and OPS the header's.
;; AF, BC, DE, HL lost.
tw_can:
    ld hl,T_FPS
    call tr_word
    ld de,(tv_fps)
    call .eq
    ret nc
    ld hl,T_TEMPMEM
    call tr_word
    call .eq
    ret nc
    ld hl,T_FPBASE
    call tr_word
    call .eq
    ret nc
    ld hl,T_OPS
    call tr_word
    ld de,(tv_ops)
    call .eq
    ret nc
    ld hl,T_OPBASE
    call tr_word
    call .eq
    ret nc
    ld hl,TIOS_PTEMP
    call tr_word
.eq:
    or a
    sbc hl,de
    scf
    ret z
    or a
    ret

;; tv_del: tv_ent, tv_p an AppVar in RAM -> taken out of the kept copy:
;; its data (and what lies above it in the first part moves down), its
;; entry (and the entries under it move up); every pointer after; sealed.
;; Carry if done. AF, BC, DE, HL lost.
tv_del:
    ld a,(tv_ent+11)
    ld l,a
    ld a,(tv_ent+10)
    ld h,a
    ld (tw_x),hl                ; its data's address: DA
    call tr_word
    inc hl
    inc hl
    ld (tw_l),hl                ; L: its size and 2
    ld a,(tv_ent+8)
    add a,7
    ld (tw_e),a                 ; E: its entry's
    ; B and C (DA+L to FPS, then OPS to the entry) down by L
    ld hl,(tv_p)
    ld de,-6
    add hl,de
    ld a,(tv_ent+8)
    ld e,a
    ld d,0
    or a
    sbc hl,de                   ; p-6-NL: the entry's lowest byte
    call tr_addr
    push hl                     ; where C ends
    ld hl,(tw_x)
    ld de,(tw_l)
    add hl,de
    call tr_addr                ; where B starts
    pop de
    ex de,hl
    or a
    sbc hl,de
    ld b,h
    ld c,l                      ; BC: B and C's size
    ex de,hl                    ; HL: whence
    push hl
    ld de,(tw_l)
    or a
    sbc hl,de
    ex de,hl                    ; DE: where (L lower)
    pop hl
    push bc
    call sp_move
    pop bc
    ; D (above the entry, to &FFFF) down by L and E
    ld hl,(tv_p)
    inc hl
    push hl
    call tr_addr                ; where D starts
    pop de
    push hl
    ld hl,0
    or a
    sbc hl,de
    ld b,h
    ld c,l                      ; BC: &10000 - (p+1)
    pop hl
    push hl
    ld de,(tw_l)
    or a
    sbc hl,de
    ld a,(tw_e)
    ld e,a
    ld d,0
    or a
    sbc hl,de
    ex de,hl                    ; DE: where (L and E lower)
    pop hl
    call sp_move
    ; the new layout: FPS down by L, OPS up by E
    ld hl,(tv_fps)
    ld de,(tw_l)
    or a
    sbc hl,de
    ld (tv_fps),hl
    ld a,(tw_e)
    ld e,a
    ld d,0
    ld hl,(tv_ops)
    add hl,de
    ld (tv_ops),hl
    ; TI-OS's pointers
    ld hl,(tw_l)
    call tw_neg
    ld (tw_d),hl                ; -L
    ld hl,T_TEMPMEM
    call .sub
    ld hl,T_FPBASE
    call .sub
    ld hl,T_FPS
    call .sub
    ld hl,T_NEWDATA             ; (above the AppVar: it always is)
    call tr_word
    ld de,(tw_x)
    or a
    sbc hl,de
    jr c,.nd
    jr z,.nd
    ld hl,T_NEWDATA
    call .sub
.nd:
    ld a,(tw_e)
    ld e,a
    ld d,0
    push de
    ld hl,T_OPBASE
    call tr_addw
    pop de
    push de
    ld hl,T_OPS
    call tr_addw
    pop de
    ld hl,TIOS_PTEMP
    call tr_addw
    ; the entries above its data: down by L
    ld hl,(tw_x)
    inc hl
    ld (tw_x),hl
    call tw_adjust
    call sp_seal
    scf
    ret
.sub:
    ld de,(tw_d)
    jp tr_addw

;; tw_neg: HL = -HL. AF lost.
tw_neg:
    xor a
    sub l
    ld l,a
    ld a,0
    sbc a,h
    ld h,a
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
    dec hl                      ; (the character again)
    ld a,(hl)
    inc hl
    call .up
    push af
    ld a,c
    or a
    jr nz,.put1
    pop af
    push af
    cp 'A'
    jr nc,.put1                 ; a letter first: as it is
    ld a,'L'                    ; a digit: L before it (TI-OS's names
    ld (de),a                   ;   start with a letter; mk8xv.py's)
    inc de
    inc c
.put1:
    pop af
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

;; FILE_OOPEN: B = the name's length, HL = the name, DE = the buffer ->
;; carry if the AppVar can be written (above): an old one in RAM is taken
;; out first; an archived one cannot be (no carry). M:'s files open by
;; M_RDOUT (rdisc.asm).
b_file_oopen:
    xor a
    ld (fo_rd),a
    push ix
    push de                     ; the buffer
    call tv_name_of
    ld a,(tv_nl)
    or a
    jp z,.no
    call tw_can
    jp nc,.no
    call tv_find
    jr nc,.new
    ld a,(tv_ent+9)
    or a
    jp nz,.no                   ; archived: TI-OS's to change
    call tv_del
.new:
    ld a,(tv_nl)
    add a,7
    ld (tw_e),a
    call sp_used                ; the copy's end
    push hl
    ex de,hl
    ld hl,0                     ; (&C000 + TS_TOP: the page's end)
    or a
    sbc hl,de                   ; the room: G
    ld a,(tw_e)
    add a,3                     ; the entry, the size, a byte at least
    ld e,a
    ld d,0
    push hl
    or a
    sbc hl,de
    pop bc                      ; BC: G
    pop de                      ; DE: the end
    jp c,.no
    push bc
    push de
    ld hl,T_NEWDATA
    call tr_word
    push hl
    call tr_addr                ; P: newDataPtr's place
    ld (tw_p),hl
    pop hl
    ld (tw_x),hl                ; (newDataPtr, for the close)
    pop de                      ; the end
    ex de,hl
    ld de,(tw_p)
    or a
    sbc hl,de
    ld b,h
    ld c,l                      ; BC: from P to the end
    pop hl                      ; G
    push hl
    add hl,de
    ex de,hl                    ; DE: P + G
    ld hl,(tw_p)
    call sp_move                ; it all waits at the top
    pop hl
    ld (tw_g),hl
    ld de,(tw_x)
    ld (tw_ndp),de
    ld de,(tw_p)
    add hl,de
    ld a,(tw_e)
    ld e,a
    ld d,0
    or a
    sbc hl,de
    ld (tw_lim),hl              ; P + G - E: the data's end at most
    ld hl,(tw_p)
    inc hl
    inc hl
    ld (tw_pos),hl              ; after the size
    pop ix
    ld (fo_buf),ix
    ld (ix+FB_KIND),3
    xor a
    ld (ix+FB_CNT),a
    ld (ix+FB_CNT+1),a
    pop ix
    scf
    ret
.no:
    pop ix
    pop ix
    jp f_fail

;; tw_putc: IX = the output file's buffer, A = a byte -> into it, written
;; into the copy at 512; carry, or none if there is no more room
tw_putc:
    ld c,a
    ld l,(ix+FB_CNT)
    ld h,(ix+FB_CNT+1)
    ld de,(tw_pos)
    add hl,de
    ld de,(tw_lim)
    or a
    sbc hl,de
    jr nc,.full
    ld l,(ix+FB_CNT)
    ld h,(ix+FB_CNT+1)
    push hl
    inc hl
    ld (ix+FB_CNT),l
    ld (ix+FB_CNT+1),h
    pop hl
    push ix
    pop de
    add hl,de
    ld de,FB_DATA
    add hl,de
    ld (hl),c
    ld a,(ix+FB_CNT+1)
    cp 2
    call z,tw_flush             ; 512
    scf
    ret
.full:
    or a
    ret

;; tw_flush: IX = the output file's buffer -> what it holds written into
;; the copy (tw_pos on)
tw_flush:
    ld c,(ix+FB_CNT)
    ld b,(ix+FB_CNT+1)
    ld a,b
    or c
    ret z
    push ix
    pop hl
    ld de,FB_DATA
    add hl,de
    ld de,(tw_pos)
    ld a,SAVE_PG
    call RS_XFER
    ld (tw_pos),de
    xor a
    ld (ix+FB_CNT),a
    ld (ix+FB_CNT+1),a
    ret

;; tw_close: IX = the output file's buffer -> the AppVar made (above): its
;; size before its data, what waits at the top down after it, the entry,
;; the pointers, the header, the sum
tw_close:
    call tw_flush
    ld hl,(tw_pos)
    ld de,(tw_p)
    or a
    sbc hl,de
    ld (tw_l),hl                ; L: the size and 2
    dec hl
    dec hl
    ld (tw_w),hl
    ld hl,tw_w
    ld de,(tw_p)
    ld bc,2
    ld a,SAVE_PG
    call RS_XFER                ; the size
    ; the first part's rest (newDataPtr to FPS): from P + G to P + L
    ld hl,(tv_fps)
    ld de,(tw_x)
    or a
    sbc hl,de
    ld b,h
    ld c,l
    ld hl,(tw_p)
    ld de,(tw_l)
    add hl,de
    ex de,hl
    ld hl,(tw_p)
    push bc
    ld bc,(tw_g)
    add hl,bc
    pop bc
    call sp_move
    ; the second part (OPS to &FFFF): after it and the entry's room
    ld hl,(tv_ops)
    call tw_neg
    ld b,h
    ld c,l                      ; &10000 - OPS
    call sp_used                ; its place: the end less it
    or a
    sbc hl,bc
    push hl
    ld de,(tw_l)
    add hl,de
    ld a,(tw_e)
    ld e,a
    ld d,0
    add hl,de
    ex de,hl                    ; where: L and E higher
    pop hl
    push bc
    ld bc,(tw_g)
    add hl,bc                   ; whence: G higher
    pop bc
    call sp_move
    ; the new layout: FPS up by L, OPS down by E, nothing waiting
    ld hl,0
    ld (tw_g),hl
    ld (tw_ndp),hl
    ld hl,(tv_fps)
    ld de,(tw_l)
    add hl,de
    ld (tv_fps),hl
    ld a,(tw_e)
    ld e,a
    ld d,0
    ld hl,(tv_ops)
    or a
    sbc hl,de
    ld (tv_ops),hl
    ; what pointed at newDataPtr and above: up by L
    ld hl,(tw_l)
    ld (tw_d),hl
    call tw_adjust
    ; the entry, upwards from the new OPS: a free byte, the name the
    ; other way round, its length, page 0, the address (high, low),
    ; version 0, T2 0, &15
    ld hl,-16
    add hl,sp
    ld sp,hl
    ld (hl),0
    inc hl
    ld a,(tv_nl)
    ld b,a
    ld e,a
    ld d,0
    push hl
    ld hl,tv_name-1
    add hl,de                   ; its last character
    pop de
.n:
    ld a,(hl)
    ld (de),a
    dec hl
    inc de
    djnz .n
    ex de,hl
    ld a,(tv_nl)
    ld (hl),a
    inc hl
    ld (hl),0
    inc hl
    ld de,(tw_x)
    ld (hl),d
    inc hl
    ld (hl),e
    inc hl
    ld (hl),0
    inc hl
    ld (hl),0
    inc hl
    ld (hl),#15
    ld hl,0
    add hl,sp
    ex de,hl                    ; DE: whence
    ld a,(tw_e)
    inc a
    ld c,a
    ld b,0
    ld hl,(tv_ops)
    call tr_write
    ld hl,16
    add hl,sp
    ld sp,hl
    ; TI-OS's pointers
    ld hl,T_TEMPMEM
    call .addl
    ld hl,T_FPBASE
    call .addl
    ld hl,T_FPS
    call .addl
    ld hl,T_NEWDATA
    call .addl
    ld a,(tw_e)
    ld l,a
    ld h,0
    call tw_neg
    ld (tw_d),hl                ; -E
    ld hl,T_OPBASE
    call .sub
    ld hl,T_OPS
    call .sub
    ld hl,TIOS_PTEMP
    call .sub
    jp sp_seal
.addl:
    ld de,(tw_l)
    jp tr_addw
.sub:
    ld de,(tw_d)
    jp tr_addw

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

;; FILE_PUTC: A = a character -> to the output file -> carry if written
b_file_putc:
    push af
    ld a,(fo_rd)
    or a
    jr nz,.rd
    push hl
    ld hl,(tw_g)
    ld a,h
    or l
    pop hl
    jr z,.no                    ; none open
    pop af
    push bc
    push de
    push hl
    push ix
    push iy
    ld ix,(fo_buf)
    call tw_putc
    jr f_out
.rd:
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
    or a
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

;; FILE_OCLOSE: the output file's rest written -> carry if it went
b_file_oclose:
    ld a,(fo_rd)
    or a
    jr nz,.rd
    ld hl,(tw_g)
    ld a,h
    or l
    scf
    ret z                       ; none open
    push ix
    push iy
    ld ix,(fo_buf)
    call tw_close
    pop iy
    pop ix
    ld hl,0
    ld (fo_buf),hl
    scf
    ret
.rd:
    xor a
    ld (fo_rd),a
    push ix
    ld ix,(fo_buf)
    call rd_close
    pop ix
    ld hl,0
    ld (fo_buf),hl
    ret

;; FILE_OABANDON: the output file let go: an AppVar being written is
;; not made, what waited at the top comes back down
b_file_oabandon:
    xor a
    ld (fo_rd),a
    ld hl,(tw_g)
    ld a,h
    or l
    jr z,.x
    push ix
    call sp_used                ; the copy's end, as it was
    ld de,(tw_p)
    or a
    sbc hl,de
    ld b,h
    ld c,l                      ; from P to it
    ld hl,(tw_p)
    ld de,(tw_g)
    add hl,de                   ; whence: P + G
    ld de,(tw_p)
    call sp_move
    ld hl,0
    ld (tw_g),hl
    ld (tw_ndp),hl
    pop ix
.x:
    ld hl,0
    ld (fo_buf),hl
    scf
    ret

;; M_DELETE ((delete-file name), ramdisc.asm): TOKBUF holds the name, B its
;; length, DE = a buffer -> carry if the file was there and is gone: an
;; AppVar in RAM (tv_del), or M:'s; an archived one stays (no carry)
b_m_delete:
    ld hl,TOKBUF
    push bc
    push de
    call rd_is                  ; on M:?
    pop de
    pop bc
    jr z,.m
    ld hl,(tw_g)                ; (not while one is written)
    ld a,h
    or l
    jp nz,f_fail
    ld hl,TOKBUF
    call tv_name_of
    call tw_can
    jp nc,f_fail
    call tv_find
    jp nc,f_fail
    ld a,(tv_ent+9)
    or a
    jp nz,f_fail                ; archived
    jp tv_del
.m:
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
