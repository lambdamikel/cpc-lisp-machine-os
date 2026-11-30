;; CPC Lisp -- the machine's macros, on the TI-84 Plus. Included by
;; src/macros.asm. (mach/README.md: the contracts.)

;; MACH_START: the resident part (rs_boot) has made the machine ready: the
;; machine pages set up, the interrupt its own, the core's page in. The
;; stack goes under the machine pages' variables (all of it in Lisp's RAM);
;; the last usable byte is pushed.
macro MACH_START
    ld sp,HEAP_END
    ld hl,HEAP_END-1
    push hl
mend

;; MACH_INIT: HL = the last usable byte -> V_MEMTOP, and V_EDITV: a plain
;; line input of the machine page's, for when there is no library
macro MACH_INIT
    ld (V_MEMTOP),hl
    ld hl,M_EDIT
    ld (V_EDITV),hl
mend

;; MACH_BLOCKS: HL = the bytes for cells and blocks -> HL = block space's
;; share: a quarter (the PCW's, the 512K's: three eighths of a smaller
;; heap left too little for cells after a classic). DE is free here.
macro MACH_BLOCKS
    srl h
    rr l
    srl h
    rr l                        ; a quarter
mend

;; FM routine: a maths routine, through the jumpblock
macro FM addr
    call {addr}
mend

;; MACH_TITLE: the banner's second line
macro MACH_TITLE
    db "Lisp for the TI-84 Plus",13,10,0        ; (23: 24 columns)
mend

;; SYS_RESET: back to TI-OS (there is nothing else to go back to)
macro SYS_RESET
    jp M_QUIT
mend
