;; CPC Lisp -- the TI-84 Plus: the hardware, as the machine layer uses it.
;; There is no firmware of the CPC's kind: TI-OS is put aside while Lisp
;; runs (its RAM pages kept as they were, its interrupt replaced by ours)
;; and given back by (quit). Included by src/defs.asm (and by the resident
;; part, the machine pages and the app's first page, the loader).

;; MEMORY: flash and RAM in pages of 16 KB -- flash &00-&3F, RAM &80-&87
;; (as ports 5-7 name them). &0000-&3FFF is always flash page 0, TI-OS's.
;; In memory mode 1 (port 4 bit 0), which Lisp runs in:
;;   &4000 port 6's page with bit 0 clear, &8000 with bit 0 set -- RAM
;;         &80 and &81, TI-OS's own, Lisp's while it runs (what TI-OS uses
;;         of them kept in &82 meanwhile: the loader copies it there and
;;         back);
;;   &C000 port 7's page: one of the six images, a machine page while one
;;         of its routines runs, or a RAM page for a moment (RS_XFER).
;; In mode 0, TI-OS's: &4000 port 6, &8000 port 7, &C000 port 5 (RAM).
;; Code may run from RAM only in page &81 (ports &25, &26, as TI-OS sets
;; them: &4000-&7FFF of the RAM; a TI-84 Plus resets at once otherwise --
;; Mike's did when the resident part ran in &83), so Lisp's RAM is &80 and
;; &81 and the resident part is in &81. Flash pages &08 up to below the
;; lowest app may not run code either (ports &22, &23); an app's own pages
;; may. TI-OS keeps data of its own in &83 (its block copies, an LCD
;; buffer).
;;
;; HOW MUCH RAM: the first TI-84 Plus have 128 KB, pages &80-&87; later
;; ones (Mike's) 48 KB: &80, &81 and one more, which every number from &82
;; to &87 shows (tools: mach/ti84/ramtest.asm read "80 81 87 87 87 87 87
;; 87" there). So TI-OS's 32 KB cannot be put aside whole: the loader keeps
;; what TI-OS uses of it -- &8000 to (FPS), its system area and the
;; user's variables, and (OPS) to &FFFF, the variable table and the stack
;; -- in &82 (16 KB at most: more, and it says what to archive and goes
;; back), and the RAM disc is there only with 128 KB (&84-&87; TI-OS's &83
;; left alone).
P_LINK      equ #00
P_KEYS      equ #01             ; write a group mask (0 bits), read its keys
P_INTMASK   equ #03             ; the interrupts on: bit 0 ON, 1 timer 1,
                                ;   2 timer 2, 3 (TI-OS's: no low power)
P_INTST     equ #04             ; read: what interrupted (bits 0-2 as above),
                                ;   bit 3 clear while ON is down; write:
                                ;   bit 0 the memory mode, bits 1-2 timer speed
P_RAMC      equ #05             ; mode 0: the RAM page at &C000 (0-7)
P_MAPA      equ #06             ; the page at &4000 (mode 1: &4000/&8000)
P_MAPC      equ #07             ; mode 1: the page at &C000
P_LCDCMD    equ #10             ; the T6A04: commands, bit 7 read = busy
P_LCDDAT    equ #11
P_SPEED     equ #20             ; 0: 6 MHz, 1: 15 MHz
;; USB (the 84+'s controller): TI-OS leaves its line events (the cable,
;; VBUS) and protocol events interrupting, and our handler knows nothing of
;; them -- one left unanswered interrupts again at once, for ever. Lisp
;; switches them off while it runs (&57, &5B to 0, TI-OS's values kept for
;; (quit)) and answers any that come all the same: reading &82, &84, &86
;; answers protocol events, &56 the line events (KnightOS's and lwIP-84p's
;; ways).
P_USBINT    equ #55             ; read: what interrupted, 0 bits (bits 0-4)
P_USBLINE   equ #56             ; read: the line events
P_USBLMASK  equ #57             ; the line events that interrupt
P_USBPIE    equ #5B             ; the protocol interrupts on (bit 0)

PM_LISP     equ #01             ; port 4: mode 1, timer 1 at 512 Hz
PM_TIOS     equ #06             ;   TI-OS's: mode 0, 108 Hz
INT_LISP    equ #0A             ; port 3: timer 1, no low power (ON is read
                                ;   from port 4; TI-OS has #0B, ON too)
TICKHZ      equ 512             ; our interrupts a second

RAM_LO      equ #80             ; Lisp's RAM: at &4000 (and &81 at &8000);
RAM_HI      equ #81             ;   TI-OS's in mode 0 (&81 at &8000, &80 at
                                ;   &C000: port 5 = 0)
SAVE_PG     equ #82             ; what TI-OS uses of &80, &81 while Lisp runs
RD_PAGE0    equ #84             ; the RAM disc's, with 128 KB: &84-&87
RD_BLOCKS   equ 4
TIOS_FPS    equ #9824           ; TI-OS's: the top of the user's variables,
TIOS_OPS    equ #9828           ;   the bottom of the variable table
WINDOW      equ #C000           ; where RS_XFER shows a RAM page

;; THE APP'S PAGES, from its first (page 0: the header, the loader, the
;; resident part's image), downward: the core and the library images,
;; then machine pages A and B. The loader reads the first from port 6.
AP_IMG      equ 1               ; the six images: first - 1 ... first - 6
AP_PA       equ 7               ; machine page A: first - 7
AP_PB       equ 8               ;   and B: first - 8
AP_PAGES    equ 9

;; THE LCD (Toshiba T6A04, 96 by 64 here): commands to &10 once it is not
;; busy (bit 7 of &10 read), data to &11. 8-bit mode: a column is 8 pixels.
LCD_8BIT    equ #01
LCD_XINC    equ #05             ; the row goes down after each data byte
LCD_YINC    equ #07             ;   the column right
LCD_ON      equ #03
LCD_COL     equ #20             ; + a column, 0-11 (of 8 pixels)
LCD_ROW     equ #80             ; + a row, 0-63
LCD_ZADDR   equ #40             ; + the row shown at the top

;; THE KEYS: seven groups, a bit each (0 = down), as TI-OS's scan codes
;; number them: code = 8 * group + bit + 1. ON is port 4's bit 3.

;; PVARS ... PCODE: a machine page's variables. The pages are flash, so
;; their variables are RAM's (memmap.asm: PV_A, PV_B): between the two
;; macros nothing is assembled into the page, the labels get the next
;; addresses in RAM (PV_PTR, which the page sets at its start), and the
;; code goes on where it was. Their initial values are the page's init's
;; to give (b_init, m_init zero them all first). The PCW's pages are RAM
;; and keep their variables: its macros are empty.
macro PVARS
PV_SAVE = $
PV_SAVEP = $$                   ; (the page's physical place in its image)
    org PV_PTR
    nocode
mend
macro PCODE
PV_PTR = $
    code
    org PV_SAVE,PV_SAVEP
mend
