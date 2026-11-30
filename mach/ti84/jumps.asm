;; CPC Lisp -- the TI-84 Plus's machine routines: their numbers. They live
;; in the machine pages (page.asm, pageb.asm), flash pages seen at &C000
;; only while one runs -- in place of the image there, which the routine's
;; return brings back; the resident part (resident.asm), in RAM page &81,
;; always seen, holds a jumpblock whose entry k does "call mfar : db 2k",
;; which maps the machine page, calls the kth routine of its table (MTAB: a
;; routine in page B has bit 14 clear) and maps back what was there.
;; machine.asm names the entries; tools/trs80/mkjumps.py keeps the three
;; in step.

RESIDENT    equ #B400           ; the resident part:
SYS_BANK    equ #B400           ;   C = a bank -> C = the one before
SYS_CURBANK equ #B403           ;   -> A = the bank at &C000
RS_XFER     equ #B406           ;   A = a RAM page, carry set: BC bytes from
                                ;     RAM at HL to the page at DE (seen at
                                ;     WINDOW), clear: from the page at HL to
                                ;     RAM at DE (the RAM disc, far arrays)
RS_QUIT     equ #B409           ;   back to TI-OS
RS_BOOT     equ #B40C           ;   the start, once the loader is done
RS_P3       equ #B40F           ; what &C000 shows now (port 7's page)
RS_BANK     equ #B410           ; the bank at &C000 (0-5)
RS_FRAMES   equ #B411           ; 4 bytes: 1/300 s since the start
RS_HOOK     equ #B415           ; the test harness's: EDHOOK sets it
RS_HZ       equ #B416           ; 100: page B's ticks a second (sound)
RS_QUITF    equ #B417           ; 1 once (quit) ran under the harness
RS_TK       equ #B418           ; interrupts until the next key scan
RS_FRAC     equ #B419           ; 2: the clock's fraction (300/512 a tick)
RS_SEGS     equ #B41B           ; 8: the flash pages of banks 0-5, then
SEG_A       equ RS_SEGS+6       ;   machine page A's
SEG_B       equ RS_SEGS+7       ;   and B's
RS_RDN      equ #B423           ; the RAM disc's pages: how many,
RS_RD       equ #B424           ;   then each, a RAM page (up to RD_MAX)
RD_MAX      equ 4
RS_HARN     equ RS_RD+RD_MAX    ; 1 under the test harness (ti84run)
RS_OSSP     equ RS_HARN+1       ; 2: TI-OS's stack pointer, for (quit)
RS_OSIY     equ RS_OSSP+2       ; 2: and its IY
RS_APP      equ RS_OSIY+2       ; the app's first page (the loader's)
RS_SPEED    equ RS_APP+1        ; TI-OS's CPU speed (port &20)
RS_EXIT     equ RS_SPEED+1      ; 2: the loader's way back to TI-OS (in the
                                ;   app's first page, seen at &4000)
RS_USB      equ RS_EXIT+2       ; 2: TI-OS's USB masks, ports &57, &5B
RS_SUM      equ RS_USB+2        ; 2: TI-OS's RAM (&80, &81) added up at the
                                ;   start: (quit) checks its copy back
RS_TONEON   equ RS_SUM+2        ; 1 while RS_TONE plays: no key scan
RS_TONE     equ #B4FD           ; BC = a tone period, DE = the frame it ends
                                ;   at, IX -> ON's flag: the link port's tone
JB          equ #B500           ; the jumpblock, four bytes an entry
MTAB        equ #C100           ; machine page A's table, a word an entry
P_INIT      equ #C000           ; page A: its start (rs_boot calls it),
P_TICK      equ #C003           ;   the interrupt's work (the keys)
PB_TICK     equ #C003           ; page B: the interrupt's sound
FILE_BUFSIZE equ 64+512         ; a file's buffer

J_CON_PUTC       equ 0
J_CON_WRCH       equ 1
J_CON_RDCH       equ 2
J_CON_GETCUR     equ 3
J_CON_SETCUR     equ 4
J_CON_CURON      equ 5
J_CON_CUROFF     equ 6
J_CON_CURENA     equ 7
J_CON_CURDIS     equ 8
J_CON_INVERSE    equ 9
J_CON_GETWIN     equ 10
J_CON_CLS        equ 11
J_CON_PEN        equ 12
J_CON_PAPER      equ 13
J_KEY_READ       equ 14
J_KEY_WAIT       equ 15
J_KEY_UNREAD     equ 16
J_KEY_TEST       equ 17
J_VID_MODE       equ 18
J_VID_INK        equ 19
J_VID_BORDER     equ 20
J_VID_FRAME      equ 21
J_VID_FILLBOX    equ 22
J_GFX_PLOT       equ 23
J_GFX_PLOTR      equ 24
J_GFX_MOVE       equ 25
J_GFX_MOVER      equ 26
J_GFX_LINE       equ 27
J_GFX_LINER      equ 28
J_GFX_TEST       equ 29
J_GFX_TESTR      equ 30
J_GFX_WHERE      equ 31
J_GFX_ORIGIN     equ 32
J_GFX_PEN        equ 33
J_GFX_PAPER      equ 34
J_GFX_CLEAR      equ 35
J_SND_QUEUE      equ 36
J_FILE_IOPEN     equ 37
J_FILE_ICLOSE    equ 38
J_FILE_IABANDON  equ 39
J_FILE_GETC      equ 40
J_FILE_OOPEN     equ 41
J_FILE_OCLOSE    equ 42
J_FILE_OABANDON  equ 43
J_FILE_PUTC      equ 44
J_FILE_CAT       equ 45
J_FP_MOVE        equ 46
J_FP_INT2R       equ 47
J_FP_BIN2R       equ 48
J_FP_R2INT       equ 49
J_FP_R2BIN       equ 50
J_FP_FIX         equ 51
J_FP_INT         equ 52
J_FP_EXP10       equ 53
J_FP_ADD         equ 54
J_FP_RSUB        equ 55
J_FP_MUL         equ 56
J_FP_DIV         equ 57
J_FP_CMP         equ 58
J_FP_NEG         equ 59
J_FP_SGN         equ 60
J_FP_ANGLE       equ 61
J_FP_PI          equ 62
J_FP_SQR         equ 63
J_FP_POW         equ 64
J_FP_LOG         equ 65
J_FP_EXP         equ 66
J_FP_SIN         equ 67
J_FP_COS         equ 68
J_FP_TAN         equ 69
J_FP_ATN         equ 70
J_SYS_TIME       equ 71
J_M_EDIT         equ 72
J_M_QUIT         equ 73
J_M_INKMODE      equ 74
J_M_RDIN         equ 75
J_M_RDOUT        equ 76
J_M_RDCAT        equ 77
J_M_DELETE       equ 78
J_M_FILL         equ 79
J_M_MIDI         equ 80
J_M_DRIVE        equ 81
J_M_VIDCHAR      equ 82
J_M_SNDCHECK     equ 83
J_M_SNDREL       equ 84
J_M_SNDHOLD      equ 85
J_M_SNDCONT      equ 86
J_M_AMPENV       equ 87
J_M_TONEENV      equ 88
J_M_NEXTY        equ 89
NJ             equ 90
