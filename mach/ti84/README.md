# CPC Lisp on the TI-84 Plus

*Runs on Mike's TI-84 Plus (OS 2.55MP, 48 KB of RAM): the REPL, the
demos, the classics and ELIZA from AppVars, `(dir)`, the pager, the
function editor, ON breaking a program, saving files (TI-OS lists what
Lisp wrote, archives it, Lisp reads it back), `(hwtest)` 7 yes (all a 48
KB calculator has), 2ND QUIT and `(quit)` back to TI-OS with nothing
lost. In TilEm, an emulated TI-84 Plus with 128 or 48 KB: the regression
tests, 43 of 43 (22 as the CPC prints them, 21 with the TI's own
expectations), and the hardware test, 9 yes (7 with 48 KB, which has no
RAM disc). Sound has run in TilEm only.* The same Lisp as on
the CPC -- the six images built from the same sources, the compiler
included -- as **a Flash app**, CPCLISP, started from TI-OS's APPS menu.
It is the fastest of the ports: a Z80 at 15 MHz, the Lisp at 3.75 times
the CPC 464 (`docs/benchmarks.md`).

    CPC Lisp 1.3.2
    Lisp for the TI-84 Plus
    library ROMs 1 2 3 4
    3059 cells free

## What it needs

A **TI-84 Plus** with 48 or 128 KB of RAM (the first ones have 128 KB,
later ones 48 KB -- the Silver Edition's too) and about 140 KB of free
flash for the app, plus the files you send. The Silver Edition should
run it too (the app finds its pages wherever TI-OS puts them); it has not
been tried. Not the TI-83 Plus (32 KB of RAM: nowhere to keep TI-OS's
while Lisp runs) and not the TI-84 Plus CE (an eZ80, another machine).

A link cable (the USB one: TiLP, or `tools/ti84/send.py`, which uses
TiLP's libraries -- Ubuntu's `tilp2` package brings them).

## Building, installing and starting

Ready made: [`discs/ti84/`](../../discs/ti84/), or `cpc-lisp-1.3.2-ti84.zip`
with the release -- the app and the AppVars. Or build them:

    MACH=ti84 tools/build.sh            # build/ti84: the images, the
                                        #   machine pages, cpclisp.8xk, and
                                        #   8xv/: the examples and HWTEST
                                        #   as AppVars
    tools/ti84/send.py build/ti84/cpclisp.8xk      # onto the calculator
    tools/ti84/send.py build/ti84/8xv/*.8xv        # the files
    tools/ti84/mk8xv.py -o DIR file.lsp...         # files of your own
    tools/ti84/test.sh                  # the regression tests, in TilEm

The calculator must be on, at the home screen, while a file is sent.
Replacing the app takes a while (the calculator deletes the old one and
tidies its flash first; `send.py` waits and tries again). If it asks
"Garbage collect?", answer Yes. Then: **APPS**, **CPCLISP**, **ENTER**.

Lisp takes TI-OS's RAM while it runs and keeps what TI-OS uses of it
aside. If that is more than 16 KB, it says how many bytes to free and
goes back to TI-OS, which is untouched: archive or delete variables
(2ND MEM, 2:Mem Mgmt/Del) and start it again. **`(quit)`**, or **2ND
QUIT** (2ND MODE) at any time -- at the prompt, in the pager, in a
program that runs (as ON would break it) -- goes back to
TI-OS's home screen, its RAM as it was -- checked byte for byte: if it
did not come back right, a black bar across the top and a halt, rather
than a TI-OS with damaged RAM (take a battery out and in).

## Files

**A file is a TI-OS AppVar**, named as the file is without ".LSP":
`(load "eliza")` loads the AppVar ELIZA. Another extension gives the
first seven letters and the extension's first: "apfel.fas" is APFELF.
`tools/ti84/mk8xv.py` makes the AppVars (`.8xv`) from files on a PC,
named so -- archived (in flash, no RAM used, kept through a "RAM
cleared"), or in RAM with `-r`; Lisp reads both. `(dir)` lists them,
with their sizes, `*` for the archived ones:

    LISP> (dir)
    CLASSICS *794
    ELIZA    *4800
    2 files (* archived)

**Files are written too**: `save`, `compile-file` (APFEL.FAS is the
AppVar APFELF), `with-open-file` with `:direction :output`,
`delete-file`. A file Lisp writes is an AppVar **in RAM**, made as TI-OS
makes one, in Lisp's copy of TI-OS's RAM: `(quit)` hands it to TI-OS with
the rest, and TI-OS shows it in its memory menu (2ND MEM, 2:Mem
Mgmt/Del, B:AppVars), and can archive it there (ENTER) -- then it lasts
through a "RAM cleared" too. Limits:
- **Room**: that copy is 16 KB, TI-OS's own share of it some 8-9 KB, so
  files written take some 7 KB at most in all (`(dir)` shows what is
  there; `delete-file`, or archive them in TI-OS). A file that does not
  fit stops with "cannot write the file", and what was written of it
  stays (as on a full disc); then a new one says "cannot open".
- **An archived file cannot be written over or deleted from Lisp**
  (flash is TI-OS's to write): "cannot open". Unarchive it in TI-OS's
  memory menu first (ENTER again), or write another name.
- Files in RAM count when Lisp starts: TI-OS's used RAM must stay under
  16 KB, or Lisp says how much to archive.

**`M:`, the RAM disc**, is there on a 128 KB calculator: 64 KB in RAM
pages &84-&87, for everything (`save "m:work"`, far arrays). It lasts
while Lisp runs. On a 48 KB one, `M:` says "No RAM disc: M: needs a 128
KB TI-84 Plus".

## How it is arranged

The 84 Plus's **memory mode 1** gives the CPC's layout: &4000 shows port
6's page with bit 0 clear, &8000 the same with bit 0 set, &C000 port 7's
page -- RAM or flash. So the core and the libraries run unchanged at
&C000, one at a time, as the CPC's upper ROMs do; switching is one OUT.

| | |
|---|---|
| the app: nine flash pages, downwards from its first | the first: the app's header, the loader (`loader.asm`), the resident part's image; then the core and the five library images; then machine pages A (`page.asm`: screen, keys, graphics, the clock) and B (`pageb.asm`: files, floats, sound, the RAM disc) |
| RAM &80 at &4000, &81 at &8000 | Lisp's RAM -- TI-OS's own two pages: the symbols (&4500), cells (&5500), strings, the stack, to &AC00; the machine pages' variables (&AC00-&B3FF, &BA01-&BAFF: the machine pages are flash); the resident part (&B400, its jumpblock &B500); the IM 2 table (&B900); the fixed area (&BB00-&BFFF) |
| RAM &82 | what TI-OS uses of its RAM, kept while Lisp runs: &8000 to its FPS (its system area, the user's variables) and its OPS to &FFFF (the variable table, the stack), with a header and a sum |
| RAM &84-&87 (128 KB) | `M:` |

**Only &81 may run code** (TI's protection: RAM may execute only where
the address's bits &7C00 put it in &4000-&7FFF, and the hardware folds
that onto one page), so the resident part is there; the machine pages
run from flash at &C000, their variables in RAM (`PVARS`/`PCODE` in
`firmware.asm`: rasm's `nocode`). The resident part's `mfar` maps a
machine page at &C000 for a routine and the image back after.

**The loader** checks the room, tells 48 from 128 KB (on a 48 KB
calculator every page from &82 to &87 is the same page: it writes &84
after &82 and looks), adds up what TI-OS uses and copies it into &82,
copies the resident part into &81 and starts it: the IM 2 table, mode 1
with &80 and &81, 15 MHz, the core. **`(quit)`** maps the loader's page
back, which copies TI-OS's RAM back, adds it up and compares, puts back
TI-OS's speed, USB masks and interrupts and goes to the home screen.

**The interrupt** (timer 1, 512 a second) counts the clock in 1/300 s,
as the CPC's; reads the keys every tenth time; answers the USB
controller's interrupts, which TI-OS leaves on (a cable plugged in).

**Reading a file needs no TI-OS**: its variable table is in the kept
copy. `FILE_IOPEN` (`files.asm`) walks the program table down from
progPtr to pTemp (each entry, downwards: type, T2, version, the address
low and high, the page, the name's length, the name), and reads the
AppVar from the kept RAM (page 0) or from flash, past the archive
entry's head (&FC, size, type, T2, version, address, page, the name's
length, the name), on into the next page -- 512 bytes at a time through
`RS_XFER`.

## The screen

24 by 10 characters on the 96 by 64 pixels, in a font of our own (4 by 6:
`font.inc`, `tools/ti84/mkfont.py`; small letters as small capitals).
The pretty printer breaks lines at 24 columns. **A pager**: when what is
printed would scroll unread lines off the top, a small triangle at the
bottom right waits for a key (any; ON breaks). The bottom rows show
2ND, ALPHA, small letters and the ALPHA lock. The function editor's
status line: " MODE: done  ON: cancel".

**Graphics**: the CPC's 640 by 400 on the 96 by 64 pixels, one colour
(any pen but 0 darkens; `test` reads 1 or 0). Text and graphics share
the screen, so the REPL's printing scrolls a drawing.

## The keys

Like TI-OS: 2ND and ALPHA are pressed before the key they change.
2ND ALPHA locks ALPHA, and ALPHA again unlocks it. ALPHA twice gives a
small letter. **ON breaks** (the CPC's ESC); **2ND QUIT** leaves, as
`(quit)`.

| | plain | ALPHA | 2ND |
|---|---|---|---|
| letters | | as printed above the keys | |
| 0-9 | digits | `0` space | `1-9`: ! @ # $ % ^ & * ? `0`: ~ |
| ( ) | ( ) | K L | { } |
| , . | , . | J : | ` ; |
| + - x / ^ | + - * / ^ | " W R M H | & ] [ \ \| |
| (-) | ' (quote) | ? | " |
| STO | " | X | ; |
| X,T,0,n | space | | |
| MATH, x^2, x^-1 | | A I D | = < > |
| ENTER | return | | |
| DEL | delete | | CLR |
| CLEAR | CLR | | |
| MODE | COPY (the function editor's done) | | QUIT: back to TI-OS |
| Y= | TAB | | |
| arrows | the cursor | a line's ends (CPC CTRL) | the copy cursor (CPC SHIFT) |

## Sound

One voice: a square wave on the link port (its 2.5 mm socket: earphones
through an adapter), timed by the CPU -- the pitch within 1%, no key
scan while a note plays. One note at a time: `sound`'s pitches,
durations and rests work, its volume and envelopes do not (the wave is
all or nothing). `(tune)`
plays; `midi-tune` is not in `(demo)`. ON stops a note.

## What works, and what not yet

Everything of the language, the compiler, floats (+ - * / as the
Spectrum's, the functions by the PCW's series: no ROM is called), the
editors, the pretty printer, graphics, turtle graphics, sound, reading
and writing files, `M:` and far arrays with 128 KB, `(demo)` (what the
calculator has). Never: speech, MIDI, colours, the LambdaSpeak card.

## A test of the real calculator

`mach/ti84/hwtest.lsp` (HWTEST.8xv in `build/ti84/8xv/`): send it,
start Lisp, and **first of all** `(load "hwtest")` and `(hwtest)`. Each
check says yes or NO: cells, the compiler, an AppVar, lazy loading from
it, saving (HWTEMP, deleted again), the RAM disc and far arrays (128 KB
only), floats, the LCD's pixels. TilEm: 9 yes with 128 KB, 7 with 48;
**Mike's calculator: 7 yes** (2026-11-29). Run after the classics and ELIZA, it said "out of string
space" at lazy loading: a 48 KB calculator starts with some 4.4 KB of
strings, ELIZA leaves 2.3, the test's lazy load needs more.

## In TilEm

| | |
|---|---|
| `tools/ti84/build-harness.sh` | builds TilEm 2.0's emulation core (patched: below) and `build/ti84/ti84run` |
| `tools/ti84/ti84run.c` | TilEm headless: `app`, `run`, `key`, `send`, `peek`, `ram`, `flash`, `shot`, `text`, `regs` from a script; `--lisp` types a file at CPC Lisp and prints the transcript (the PCW harness's protocol: EDHOOK, the paste buffer, `t_out`); `-f VAR.8xv` sends a variable to TI-OS first, through the link port (TilEm's link emulation, the silent protocol TiLP uses); after `(quit)`, `!tios CMD` lines run script commands in TI-OS (a failed check of its RAM is said) and `!lisp` starts Lisp again; `!key N 2ND+MODE` presses the calculator's keys; `TI84_RAM48=1` a 48 KB calculator |
| `tools/ti84/test.sh` | the suite (`test/NAME.ti84.out` where it differs; the classics get the examples as AppVars) |
| `tools/ti84/mkapp.py` | pages to `.app` (flash image, for the emulator); with `--key` (or `$TI84_KEY`) signed, plus a `.8xk` for the calculator |
| `tools/ti84/mk8xv.py` | files to AppVars |
| `tools/ti84/send.py` | a `.8xk` or `.8xv` over USB |
| `tools/ti84/mkfont.py` | the 4 by 6 font |

**The emulator needs a ROM**: a dump of a TI-84 Plus (Mike's, at
`~/claude/ti84/ti84p.rom`). That is TI's, and never goes in the repo.
It was dumped over USB with libticalcs; Ubuntu's libticalcs has TiLP's
ROM dumper stripped out, so the dumper from tilibs' `rom84p.h` was sent
as a program first. `ti84run`'s `app` command wipes the app area (pages
&0E-&29) in its copy and puts the app at &29, as the OS would on an
empty flash.

**Signing** follows RabbitSign (Benjamin Moody): a Rabin signature of
the app's MD5 with key 0104, the key TI gave out for free apps
(RabbitSign's `keys/0104.key`, kept outside this repo in
`~/claude/ti84/src/rabbitsign/keys/`). The calculator checks the
signature as the app arrives and accepts ours.

**Four bugs and gaps in TilEm 2.0**, patched by `build-harness.sh`:
- Its 16-bit ADC and SBC put the overflow into bit 4 (H), not P/V: `jp
  pe` never jumped, and `(+ 16383 1)` wrapped to -16384.
- It keeps register pairs in 32 bits, and `JP (HL)`, `JP (IX)` and `LD
  SP,HL` copied all 32: a carry above bit 15 made the PC &FFFFC127, and
  the calculator reset (the compiler's VM dispatches by `JP (HL)`).
- It let code run in every odd RAM page; the calculator only in &81.
- It has no 48 KB model: `TI84_RAM48` makes &82-&87 all show one page.

## How it came about (2026-11-29)

Each step on Mike's calculator after TilEm:

1. **A probe** (`probe.asm`, `probe1.asm`): an app's pages run downward
   from its first (&29 on an empty flash); a bcall maps the OS's page at
   &4000, so text on an app page goes out a character at a time (`_PutC`);
   the app header (80 0F length, 80 12 the key, 80 21 id, 80 31 build, 80
   48 the name, 80 81 pages, 80 90, the date stamp and its dummy
   signature, 80 7F: the code starts after its four bytes, 16 NOPs lead to
   &4080). A RAM test that mapped the bank its own code ran in reset the
   calculator.
2. **Memory mode 1** (the probe's `mode1`): the CPC's layout, so the
   core's 22 `cp #C0` tests (a value at &C000 and up is code) hold. TI-OS
   writes 6 to port 4; a read of port 4 is the interrupt status.
3. **Lisp ran in TilEm and reset the real calculator** ("RAM cleared"):
   its resident part was in RAM page &83, and only &81 may run code. Now
   Lisp's RAM is TI-OS's own &80 and &81. It booted ("it boots!").
4. **`(quit)` cleared the RAM**: `ramtest.asm` read `80 81 87 87 87 87 87
   87` -- 48 KB, every page from &82 to &87 the same one. So only what
   TI-OS uses is kept, in that one page, with a sum (a check first stopped
   at its black bar). "Yes that worked."
5. **The screen**: the pager (Mike: "(demo) scrolls down quickly"), the
   key marks, `(demo)` for 24 columns. A library bug found here:
   `pprint` into a string stream garbled its text when it broke a line
   (`pp_bodycount` used TOKBUF, where the stream collects its text) --
   fixed for every port.
6. **Sound** on the link port (Mike: "is tune possible? then keep it").
   In TilEm the pitch was 2% flat until the key scan stopped during a
   note.
7. **Files**: AppVars, read from the kept RAM and from flash.
8. **Saving** (Mike: "if saving files is possible we should try it"): an
   AppVar made in the kept copy as TI-OS makes one. What TI-OS does was
   watched in TilEm (a 13-byte AppVar received into RAM, the copy before
   and after: `ti84run`'s `ram` command): its data goes in at
   newDataPtr, and the Y= equations' data above it and their table
   pointers move up; the entry goes in at pTemp. Checked through TI-OS
   itself: after `(quit)` its memory menu lists the file at the right
   size, archiving it there works, and the next Lisp reads it from
   flash; saved and deleted again, TI-OS's pointers are byte for byte
   what they were. On Mike's calculator the same evening: `(hwtest)` 7
   yes, then a file saved, listed in TI-OS's memory menu (39 bytes),
   archived there, and loaded again by Lisp from flash ("all worked!").

Then on Mike's calculator: the files, ELIZA, `(hwtest)` 6 yes -- after
an "out of string space" when it came after ELIZA --, 2ND QUIT, ON, the
pager, `(dir)`, the function editor ("all works well"). Sound has run only
in TilEm (no earphone adapter for the link port).
