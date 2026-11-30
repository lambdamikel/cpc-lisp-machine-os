;; CPC Lisp -- the memory map, on the TI-84 Plus.
;;
;; In memory mode 1 Lisp's RAM is pages &80 at &4000 and &81 at &8000
;; (TI-OS's, kept in &82 and &84 meanwhile), always there; &C000 shows one
;; of the six images, or a machine page while one of its routines runs
;; (firmware.asm). &0000-&3FFF is TI-OS's flash page 0, never called. Code
;; in RAM runs only in &81 (&8000-&BFFF): the resident part and the
;; trampoline are there.
;;
;;   &4000-&44FF  the low system area: mark stack, symbol hash table,
;;                LIBDEFS, FNBOUND
;;   &4500-&54FF  symbols: 512 slots of 8 bytes
;;   &5500-       cells, the mark bitmap, block space, the stack
;;   &AC00-&B3FF  machine page A's variables (page.asm: PVARS)
;;   &B400-&B8B7  the resident part (resident.asm)
;;   &B8B8        jp to the interrupt (IM 2: every vector points here)
;;   &B900-&BA00  the interrupt's table: 257 bytes of &B8
;;   &BA01-&BAFF  machine page B's variables
;;   &BB00-&BFFF  fixed variables and buffers
;;
;; (Below &0500 a value is an immediate -- a character, a marker -- and
;; nothing lives between &0500 and &4500 either: flash. The symbols' test,
;; `cp SYM_HI >> 8`, is right for them all.)

LOWMEM            equ #4000         ; the low system area starts here
MARKSTK           equ #4000         ; 256 words
MARKSTK_END       equ #4200
OBARRAY           equ #4200         ; NBUCKETS words, each a list of symbols
NBUCKETS          equ 64
OBARRAY_END       equ OBARRAY+2*NBUCKETS
LIBDEFS           equ OBARRAY_END   ; NSYMS bits: the symbol's definition came
LIBDEFS_END       equ LIBDEFS+NSYMS/8 ;   from library text (SAVE leaves it out)
FNBOUND           equ #4300         ; NSYMS bytes: non-zero if flet or labels
                                    ;   ever bound the symbol (ev_cons)
SYM_LO            equ #4500
NSYMS             equ 512
SYM_HI            equ SYM_LO+8*NSYMS   ; #5500
                  assert LIBDEFS_END <= FNBOUND
                  assert FNBOUND+NSYMS <= SYM_LO
                  assert (FNBOUND and #FF) == 0
CELL_LO           equ SYM_HI

PV_A              equ #AC00         ; machine page A's variables (256-aligned:
PV_A_END          equ #B400         ;   its paste buffer is first)
PV_B              equ #BA01         ;   and B's, after the interrupt's table
PV_B_END          equ #BB00
HEAP_END          equ PV_A          ; the stack starts under it

LINEBUF           equ #BB00         ; 256: the line buffer
TOKBUF            equ #BC00         ; 256: the reader's token
VARS              equ #BD00         ; the variables
LIBSCR            equ #BE00         ; 256: scratch for the library
HISTBUF           equ #BF00         ; 128: the line editor's history
TRAMP             equ #BF80         ; 58: the cross-bank trampoline
RDISK             equ #BFC0         ; 64: an entry of the RAM disc's (32)
VARS_END          equ LIBSCR
