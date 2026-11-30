;; CPC Lisp -- the TI-84 Plus: the hardware, as the machine layer uses it.
;; There is no firmware of the CPC's kind: TI-OS is put aside while Lisp
;; runs (its RAM pages kept as they were, its interrupt replaced by ours)
;; and given back by (quit). Included by src/defs.asm (and by the resident
;; part, the machine pages and the app's first page, the loader).

;; MEMORY: flash and RAM in pages of 16 KB -- flash &00-&3F, RAM &80-&87
;; (as ports 5-7 name them). &0000-&3FFF is always flash page 0, TI-OS's.
;; In memory mode 1 (port 4 bit 0), which Lisp runs in:
;;   &4000 port 6's page with bit 0 clear, &8000 with bit 0 set -- RAM
;;         &82 and &83, Lisp's;
;;   &C000 port 7's page: one of the six images, a machine page while one
;;         of its routines runs, or a RAM page for a moment (RS_XFER).
;; In mode 0, TI-OS's: &4000 port 6, &8000 port 7, &C000 port 5 (RAM).
;; Code may run from RAM only where (the address & &7C00) lies in &4000-
;; &8000 (ports &21, &25, &26, as TI-OS sets them): the odd pages, so the
;; resident part is in &83. Flash pages &08 up to below the lowest app may
;; not run code either (ports &22, &23); an app's own pages may.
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

PM_LISP     equ #01             ; port 4: mode 1, timer 1 at 512 Hz
PM_TIOS     equ #06             ;   TI-OS's: mode 0, 108 Hz
INT_LISP    equ #0A             ; port 3: timer 1, no low power (ON is read
                                ;   from port 4; TI-OS has #0B, ON too)
TICKHZ      equ 512             ; our interrupts a second

RAM_LO      equ #82             ; Lisp's RAM: at &4000 (and &83 at &8000)
RAM_HI      equ #83
RAM_TIOS0   equ #80             ; TI-OS's: at &C000 (port 5 = 0)
RAM_TIOS1   equ #81             ;   and &8000
RD_PAGE0    equ #84             ; the RAM disc's: &84-&87
RD_BLOCKS   equ 4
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
