# CPC Lisp 1.3.2 -- the ROM images

*A Lisp machine for the Amstrad CPC*

Ready to use: six 16 KB ROM images, built from this repository (build
1320, version 1.3.2). You do not need to build anything to use them.
(No ROM board? CPC Lisp loads from disc too, with a 512K expansion or on
a 6128, and under FutureOS: [`discs/`](../discs/). The TRS-80's, the
Spectrum's, the MSX's, the PCW's and the TI-84 Plus's are there and with
the release: see the end.)

**New in 1.3.2**: **CPC Lisp on FutureOS itself
(`cpclispfos-n.dsk`) works with a real 3" drive** (checked on a 464
with its DDI-1): the motor gets a second to spin up and runs on for 5 s,
the head steps at 12 ms (FutureOS's own 10 ms are put back at
`(reset)`), a disc error or a write-protected disc says so in Lisp
("Drive A: disc error, track 28 sector &C1 (40 04 00)") instead of
FutureOS's error box ending the session, and **`(dir)` no longer
breaks Lisp** on Revaldinho's RAM card in configuration 8 (FutureOS put
the directory into bank 3, the base RAM's shadow there: "undefined
function LOAD" after it). **The text cursor is back on FutureOS
itself** (gone since 1.0) and its copy cursor shows every time, and a
cursor key pressed together with SHIFT is no longer taken for a plain
one. **The TRS-80 Model I, III and 4 show the line editor's copy
cursor** -- as a block, the function editor's cursor; it was invisible
there (no inverse video). Everything else is 1.3.1 but for the version.

**New in 1.3.1**: **the Amstrad PCW runs it on a real PCW 8256**, from
a 3" disc (`(hwtest)` 10 yes): its drive needed a second to spin up and
its motor kept on through a whole transfer -- the PCW discs of 1.2 to
1.3 do not read a real PCW's drive (emulators' drives are ready at
once). `pcwcopy.dsk`, new, writes the PCW's disc onto a real 3" disc on
a CPC with two drives. The TRS-80 Model I and III HFEs are this build's
(0.99, 1.0 and 1.2 to 1.3 carried 0.98's by mistake). Everything else is 1.3 but for the
version.

**New in 1.3**: **the TI-84 Plus** graphing calculator -- the same
Lisp, the compiler and all, as a Flash app: `cpc-lisp-1.3-ti84.zip`,
the app and the example programs as TI-OS AppVars, which Lisp reads and
writes as its files (checked on a real TI-84 Plus with 48 KB; see the
end). On every machine: `pprint` into a string stream no longer garbles
its text when it breaks a line (found by the TI's 24 columns). Everything
else is 1.2.1 but for the version.

**New in 1.2.1**: on the PCW, a DKTronics sound generator's AY now
plays the notes alone -- the beeper's one loud pitch buzzed over them
(found in MiSTer's PCW core, where the PCW version runs too). Everything
else is 1.2 but for the version.

**New in 1.2**: **the MSX** -- the same Lisp, the compiler and all, on
an MSX1 or later with a memory mapper and MSX-DOS 2 or Nextor (an MSX SD
Mapper & Megaram 512 KB has both): `cpc-lisp-1.2-msx.zip` (checked on a
real Toshiba HX-10 and Philips VG-8020); and **the Amstrad PCW** 8256
and 8512, booted from a disc of its own: `cpc-lisp-1.2-pcw.dsk` -- so
far in emulators only, **not yet on a real PCW**. See the end. For
the CPC, the TRS-80s and the Spectrum, 1.2 is 1.1 but for the version.

**New in 1.1**: **the ZX Spectrum** -- the same Lisp, the compiler and
all, on a 128K Spectrum (+2A, +2B, +3, or a 128) with a DivMMC, from its
SD card: `cpc-lisp-1.1-spectrum.zip` (see the end; checked on a real
+2A). For the CPC and the TRS-80s, 1.1 is 1.0 but for `(demo)`'s list,
which fits the CPC's 40 columns now (the speech demos' lines wrapped).

**New in 1.0**: **CPC Lisp on FutureOS itself** -- `cpclispfos-n.dsk`:
no firmware, FutureOS stays resident, and Lisp loads, saves and prints
through FutureOS's own routines, from any of its drives (`(dir "e:")`,
`(cd "e:")`), with its own keyboard, graphics and sound, the RAM disc
`M:` in the expansion's free blocks, and a check of every image it
loads; quicker than through the firmware (checked on a real 464 and
6128; [`mach/fos/`](../mach/fos/README.md)). **`cd`** on every disc
version and machine: `(cd "b:")` makes B the drive for names without
one, `(cd)` says which, and `(dir "b:")` lists another drive. **`save`
and `load` round-trip structures**: the reader reads `#S(...)` (a far
array saved after `(hwtest)` said "syntax error" when loaded). The
ROMs have the last two.

**New in 0.99**: **CPC Lisp under FutureOS**, TFM's operating system --
`cpclispfos.dsk`, started from FutureOS's desktop on a 464, 664 or 6128
with a 512K expansion, `(reset)` back to the desktop (checked on a real
464 and 6128; [`mach/futureos/`](../mach/futureos/README.md)). **More
string space** on the disc versions with a 512K expansion and under
FutureOS: a disc file's buffer and the function editor's font live in
the expansion, and strings have a quarter of the heap -- 7.7 KB at start
instead of 5.3 (some 5500 cells; the RAM disc 16 KB smaller). **The
classics discs**, for the CPC and the TRS-80s: ELIZA, symbolic
differentiation, the animal game, Lisp in Lisp, Life, tic-tac-toe by
minimax, Huffman codes -- `(load "classics")`. And **benchmarks** against
the Lisps of the day, with their discs (`docs/benchmarks.md`,
`vintage/`). The ROMs are 0.98's but for the version.

**New in 0.98**: fixes found on the real machines. `compile-file` wrote
a quoted name of a compiled function (`'compile`) as an empty function,
and the `.fas` file said "not a symbol" when loaded (the Apfelmaennchen's
did). A new `(ed 'name)` lets the last edited text go when string space
is short -- after a long session it said "out of string space", `(gc)`
or not. On the TRS-80 the function editor drew its key line past the
screen, into the Model III's LDOS variables (it turned LDOS's clock
on); it is on the last row now, with the TRS-80's keys -- SHIFT -> is
indent. The Model I and III have half as much string space again (3/8
of the heap, about 6 KB, for some 500 cells), and the Apfelmaennchen is
on every disc, the Model I's too.

**New in 0.97**: CPC Lisp on the **TRS-80 Model 4**, natively, with 128
KB under LS-DOS 6.3.1 -- 80 by 24, graphics on the high-resolution board
(Radio Shack's, the Grafyx Solution, Ian Mavric's Improved Grafyx), on a
floppy, an HxC or Gotek, or a FreHD (below); and **the Apfelmaennchen**,
`(load "apfel")` `(apfel)`, on the discs -- `cpclisp-demo.dsk` and the
others; on a CPC in mode 2, compiled.
The CPC's ROMs are 0.96's but for the version, and `(basic)` and
`|BOOTLISP` default to card slot 2. Checked on a real 464 with the
LambdaSpeak card (the demo disc's `(apfel)` too).

**New in 0.96**: programs bigger than memory -- `(load "big" :lazy t)`
reads each function from the file when it is first called -- and library
functions dropped again when the cells run out, read back when needed;
**far arrays** on the RAM disc (`make-far-array`, `far-ref`), outside
the cells; CL's `file-position`. Checked on a real 464 with Revaldinho's
512K card.


| image | what | needed? |
|---|---|---|
| `LISP.ROM` | **the core**: the Lisp itself -- the evaluator, the garbage collector, the reader and printer, the special forms, the basic functions | yes |
| `LISPLIB.ROM` | **library 1**: the screen, graphics, turtle graphics, sound, keys and joystick; strings and characters; printing and reading with streams; files and the RAM disc; the line editor and the function editor | recommended |
| `LISPLIB2.ROM` | **library 2**: floats and the maths functions, `format`, `sort`, the sequence functions, hash tables, structures, `load` (lazy too) and `file-position`, dropping library functions when the cells run out, speech, PlayCity and MIDI on the LambdaSpeak card, `(basic)` and `\|BOOTLISP` | recommended |
| `LISPLIB3.ROM` | **library 3**: about eighty Common Lisp functions and macros written in Lisp (`reduce`, `map`, `defstruct`, `typep`, `handler-case`, `with-open-file`...) | recommended |
| `LISPDEMO.ROM` | **the demo ROM**: `loop`, string streams, far arrays (`make-far-array`, `far-array`), `midi-note` and the MIDI functions, `sleep`, and the demo programs (`(demo)` lists them) | optional |
| `LISPVM.ROM` | **the VM ROM**: the compiler (`compile`, `compile-file`, `disassemble`) and the bytecode machine that runs compiled code | optional |

**All six must be from the same build** -- these are: the core recognises
the others by a build number and ignores any from another build.

## Installing them

They go into any ROM expansion -- a ROM box or ROM board, or the
LambdaSpeak card, below. The rules:

* **The core at ROM 0** replaces BASIC (the board must assert ROMDIS, as a
  ROM at 0 always does): the CPC switches on into Lisp. At another free
  number the CPC starts in BASIC, and `|LISP` is to start Lisp (built in,
  not tried yet).
* **The other five at any free numbers from 1 to 6**, in any order. Not 7:
  that is the disc ROM (AMSDOS, or Parados). On a 6128 or 664 the
  internal AMSDOS is ROM 7 and cannot be switched off: never put anything
  at 7 there.
* **Leave out any you do not want** but the core: their functions are then
  not there, and the rest works. The banner lists the library ROMs it
  found (not the VM ROM).

When it starts, it says

    CPC Lisp 1.3.2
    A Lisp machine for the Amstrad CPC
    library ROMs 4 5 6 3
    6402 cells free
    LISP>

## On the LambdaSpeak card

[LambdaSpeak 4, aka LambdaSpeak AI](https://github.com/lambdamikel/lambdaspeak4)
([Hackaday](https://hackaday.io/project/206813-lambdaspeak-4-aka-lambdaspeak-ai))
serves eight expansion ROMs from its flash, uploaded over USB -- no
EPROMs -- and does the speech, PlayCity and MIDI that `say`, `pc-tone`
and `midi-note` use.
CPC Lisp was developed on it, with these slots (the card's own Parados
and LS AI ROMs keep theirs):

| slot | ROM number | image |
|---|---|---|
| 2 | 0 | `LISP.ROM` -- the CPC boots into it |
| 5 | 4 | `LISPLIB.ROM` |
| 0 | 5 | `LISPLIB2.ROM` |
| 7 | 6 | `LISPLIB3.ROM` |
| 3 | 3 | `LISPDEMO.ROM` |
| 1 | 1 | `LISPVM.ROM` |
| 4 | 7 | Parados (the card's) |
| 6 | 2 | LS AI (the card's) |

(0.96 and before: the core in slot 4, Parados in 2.)

**The installer does it all**, with the CPC **switched off** and the card
on USB: `python3 tools/install-card.py` from this repository (beside a
clone of the LambdaSpeak 4 repository, whose loaders it uses). It puts
these images on the card, keeps the card's own ROMs, adds the test, demo
and classics discs as flash discs, and checks every checksum. It asks
before writing anything; [`docs/install-card.md`](../docs/install-card.md)
is the guide, for the 464, 664 and 6128. By hand, the card's ROM loader takes them too. **BASIC and back**:
`(basic)` at `LISP>` resets the CPC into BASIC (the card silences slot 2),
and `|BOOTLISP` in BASIC back into Lisp -- or, from the PC with the CPC
off, `python3 tools/install-card.py --basic`, and the installer again.

## On a TRS-80

The release has the same Lisp for a **TRS-80 Model I or III with
X-MEM/80** -- **in its X-MEM/80 mode, 16 KB pages** (in its 32 KB
SuperMem mode the RAM disc keeps to 112 KB) -- on LDOS discs ready to
boot, each as a `.dsk` for emulators and an `.hfe` for a Gotek or HxC
(the `.dsk` files are in [`discs/`](../discs/) too):

| file | for |
|---|---|
| `cpc-lisp-1.3.2-trs80-model1.dsk` / `.hfe` | a Model I: LDOS 5.3.1, single density (JV1) -- tested in trs80gp (0.95 also on a real Model I with X-MEM/80 and MIDI/80) |
| `cpc-lisp-1.3.2-trs80-model3.dsk` / `.hfe` | a Model III: LDOS 5.1.4, double density (JV3) -- tested on a real Model III with X-MEM/80, Talker/80 and MIDI/80 (0.96) |

Each has `HWTEST/LSP`, a test of the machine: `(load "hwtest")`,
`(hwtest)`.

Boot it, give LDOS the date (and on a Model I the time), type `LISP`.
[`mach/trs80/README.md`](../mach/trs80/README.md) has the rest.

**The TRS-80 Model 4** (128 KB, natively, LS-DOS 6.3.1) has its own:

| file | for |
|---|---|
| `cpc-lisp-1.3.2-trs80-model4.dsk` / `.hfe` | a floppy, or an HxC or Gotek: LS-DOS 6.3.1's system disc with `LISP`, `HWTEST/LSP` and `APFEL/LSP` -- boot, the date and time, `LISP` |
| `cpc-lisp-1.3.2-trs80-model4-frehd` | a FreHD: a bootable LS-DOS 6.3.1 hard disc with the same. Copy it to the FreHD's SD card **as `cpclisp4`** (no extension); its boot menu lists it, ENTER, `LISP` |

**The classics** -- ELIZA, symbolic differentiation, the animal game,
Lisp in Lisp, Life, tic-tac-toe, Huffman codes -- are on a data disc for
each: `cpc-lisp-1.3.2-trs80-classics-model1`, `-model3`, `-model4` (`.dsk`
and `.hfe`). Put it in drive 1 and `(load "classics")`. The CPC's is
`cpclisp-classics.dsk`.

Tested on a real Model 4 with a FreHD, an HxC and Ian Mavric's Improved
Grafyx; [`mach/trs80m4/README.md`](../mach/trs80m4/README.md) has the
keys (SHIFT down-arrow for `[ ] { } ~`...) and the rest.

## On a ZX Spectrum

`cpc-lisp-1.3.2-spectrum.zip` holds the files for a **DivMMC's SD card**
(the same as [`discs/spectrum/`](../discs/spectrum/)): `LISP.TAP`,
`HWTEST.LSP`, `APFEL.LSP` and the classics. The Spectrum is a 128K one
-- a +2A, +2B or +3, or a 128 or grey +2 -- and the DivMMC needs 128 KB
of RAM and esxDOS. Copy the files into a folder of their own (`LISP`);
switch on, press NMI, go into the folder, `LISP.TAP`, ENTER.
`(load "hwtest")`, `(hwtest)` is the test of the machine. Tested on a
real +2A with esxDOS 0.8.5; [`mach/spectrum/README.md`](../mach/spectrum/README.md)
has the keys (SYMBOL SHIFT and Y U F G for `[ ] { }`...) and the rest.

## On an MSX

`cpc-lisp-1.3.2-msx.zip` holds the files for an **MSX's SD card** (the
same as [`discs/msx/`](../discs/msx/)): `LISP.COM`, `LISP.IMG`,
`HWTEST.LSP`, the Apfelmaennchen, the torus and the classics. The MSX
is an MSX1 or later with a memory mapper (144 KB free) and MSX-DOS 2 or
Nextor -- an MSX SD Mapper & Megaram 512 KB, its switches at ON and MP,
brings both. Copy the files into a folder of their own (`LISP`); at
DOS's prompt `CD LISP`, `LISP`. `(load "hwtest")`, `(hwtest)` is the
test of the machine. Tested on a real Toshiba HX-10 and Philips
VG-8020 with Nextor 2.1; [`mach/msx/README.md`](../mach/msx/README.md)
has the keys and the rest.

## On an Amstrad PCW

`cpc-lisp-1.3.2-pcw.dsk` is the disc that boots CPC Lisp on a **PCW 8256
or 8512** (the Schneider Joyce) -- no CP/M: `LISP.IMG`, `HWTEST.LSP`,
`APFEL.LSP` on a 180 KB disc of the 8256's format, which CP/M reads too.
Put it in drive A -- on a Gotek, the image as it is -- and switch on.
`cpc-lisp-1.3.2-pcw-classics.dsk` has the classics: swap it in once Lisp
runs, `(load "classics")`. (The same as [`discs/pcw/`](../discs/pcw/).)
**It runs on a real PCW 8256** (since 1.3.1: `(hwtest)` 10 yes, from a
3" disc; 1.3's disc does not read a real drive), in the ZEsarUX
emulator and in MiSTer's PCW core (an FPGA); no Gotek in the PCW? A CPC
with two drives writes the disc onto a 3" one: `pcwcopy.dsk` (with the
release, and in `discs/pcw/`). [`mach/pcw/README.md`](../mach/pcw/README.md)
has the keys and the rest.

## On a TI-84 Plus

`cpc-lisp-1.3.2-ti84.zip` holds the files for a **TI-84 Plus** (the same
as [`discs/ti84/`](../discs/ti84/)): `cpclisp.8xk`, the app -- CPC Lisp
on its nine flash pages, some 140 KB -- and the example programs as
AppVars (`.8xv`): `HWTEST`, the Apfelmaennchen, the torus and the
classics. A TI-84 Plus with 48 or 128 KB of RAM; not the TI-83 Plus or
the CE. Send them with TiLP (or `tools/ti84/send.py`), the calculator
on at its home screen; then **APPS**, **CPCLISP**. **2ND QUIT** or
`(quit)` goes back to TI-OS. `(load "hwtest")`, `(hwtest)` first of all
is the test of the calculator (7 yes with 48 KB, 9 with 128). Tested on
a real TI-84 Plus with 48 KB; sound -- one voice on the link port -- in
the TilEm emulator only. [`mach/ti84/README.md`](../mach/ti84/README.md)
has the keys and the rest.

## What next

The [README](../README.md) is the overview, the
[tutorial](../docs/tutorial.md) a tour at the keyboard, and the
[reference](../docs/reference.md) has every function. Type `~` as
**CTRL + 2**: the CPC has no tilde key.

## Licence

GPL-3.0 -- [`LICENSE`](../LICENSE) is the text, and the source is this
repository. Programs you write in CPC Lisp are not covered: they are
yours (the [README](../README.md#licence) says so in full).
