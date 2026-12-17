# CPC Lisp 1.3.2 -- the discs

*A Lisp machine for the Amstrad CPC*

Ready to use, built from this repository: CPC Lisp loaded from disc, and
the test discs for the real machine. Each disc's test is `HWTEST.LSP`:

    (load "hwtest")
    (hwtest)        each check says yes or NO
    CTRL-SHIFT-ESC, then (load "hwtest") and (hwtest2) where it says so:
                    what a reset should leave

| disc | what | build |
|---|---|---|
| `cpclisp512.dsk` | **CPC Lisp from disc, for a 512K RAM expansion** (`mach/cpc512`): `RUN"LISP` -- all of it, the compiler too, and a RAM disc `M:` of 399 KB; and its test: the cells, two files open at once, lazy loading, the RAM disc, far arrays (into the expansion's banks 6 and 7), the compiler | 1320 |
| `cpclisp6128.dsk` | **CPC Lisp from disc, for a plain 6128** (or a CPC with 64 KB more; `mach/cpc6128`): `RUN"LISP` -- everything but the compiler, no RAM disc; and its test, of what it has | 1320 |
| `cpclispfos.dsk` | **CPC Lisp under FutureOS** (`mach/futureos`), on a 464, 664 or 6128 with a 512K RAM expansion: on FutureOS's desktop, drive A, tag `LISP.64K`, RUN (X); `(reset)` goes back to the desktop. The 512K version and its test (check 5 sized for the smaller RAM disc); `mach/futureos/README.md` has the details | 1320 |
| `cpclispfos-n.dsk` | **CPC Lisp on FutureOS itself** (`mach/fos`), on a 464, 664 or 6128 with a 512K RAM expansion: no firmware -- FutureOS stays resident, and Lisp loads, saves and prints through it, from any FutureOS drive (A, E...). Started the same way (tag `LISP.64K`, X); `(reset)` back to the desktop. Its own test (far arrays sized for its 191 KB RAM disc); `mach/fos/README.md` has the details | 1320 |
| `cpclisp-demo.dsk` | **the demo disc**, for the ROMs (or a disc version): the programs of `examples/` -- `APFEL.LSP`, the Apfelmaennchen: `(load "apfel")`, `(apfel)` (mode 2) | -- |
| `cpclisp-classics.dsk` | **the classics disc**: ELIZA, symbolic differentiation, the animal game that learns, Lisp in Lisp, Conway's Life, tic-tac-toe by minimax, SICP's Huffman codes (`examples/`) -- `(load "classics")` lists them | -- |
| `cpclisp-hwtest.dsk` | **the test of the ROMs' use of a RAM expansion** (or a 6128's second 64 KB): two files at once, lazy loading from the drive and from `M:`, the RAM disc, far arrays over its banks, the compiler. Needs the 0.96 ROMs or later (`roms/`) | -- |

| `cpclisp-trs80-model1.dsk` | **CPC Lisp on a TRS-80 Model I** with X-MEM/80 (LDOS 5.3.1, single density): `LISP` at LDOS Ready, and its test, `HWTEST/LSP` -- also `(hwtest-big)`, the RAM disc past 256 KB -- and `APFEL/LSP` (since 2026-11-14, without its comments: in the room of LDOS's KI/DVR, which nothing loads) | 1320 |
| `cpclisp-trs80-model3.dsk` | **the same for a Model III** (LDOS 5.1.4, double density, JV3), and `APFEL/LSP` (since 2026-11-14: the same images, the disc made again) | 1320 |
| `cpclisp-trs80-model4.dsk` | **CPC Lisp on a TRS-80 Model 4** with 128 KB, natively (`mach/trs80m4`): LS-DOS 6.3.1's system disc (double density, 40 tracks, JV3) with `LISP` and `HWTEST/LSP` -- boot it, give the date and time, `LISP` | 1320 |
| `cpclisp-trs80-model4.hfe` | the same disc for a **Gotek** (FlashFloppy) or an **HxC** | 1320 |
| `cpclisp-trs80-classics-model1.dsk`, `-model3.dsk`, `-model4.dsk`, `-model4.hfe` | **the classics disc for the TRS-80s**: the same programs on an LDOS 5.3.1, LDOS 5.1.4 and LS-DOS 6.3.1 data disc (`tools/trs80/mkclassics.py`); put it in a drive other than the system's: `(load "classics")` | -- |
| `frehd/cpclisp4` | the same on the **FreHD**'s hard disc: an LS-DOS 6.3.1 system (1.6 MB, Radio Shack hard disc driver; the hard disc is drive :0 only, the floppies :4 and :5) with `LISP` and `HWTEST/LSP`. Copy it to the root of the FreHD's SD card *as it is named* (no extension, as the FreHD's images); its boot menu lists it, ENTER boots it, `LISP` -- no date asked | 1320 |
| `spectrum/` | **CPC Lisp on a ZX Spectrum 128K with a DivMMC** (`mach/spectrum`): not a disc but the files for the DivMMC's SD card -- `LISP.TAP`, `HWTEST.LSP`, `APFEL.LSP` and the classics. Copy them into a folder of their own (`LISP`); switch on, NMI, the folder, `LISP.TAP`, ENTER. The DivMMC needs 128 KB of RAM and esxDOS | 1320 |
| `msx/` | **CPC Lisp on an MSX** (`mach/msx`), an MSX1 or later with a memory mapper (144 KB free) and MSX-DOS 2 or Nextor -- say an MSX SD Mapper & Megaram 512 KB, its switches at ON and MP: the files for its SD card -- `LISP.COM`, `LISP.IMG`, `HWTEST.LSP`, `APFEL.LSP`, `TORUS.LSP` and the classics. Copy them into a folder of their own (`LISP`); at DOS's prompt `CD LISP`, `LISP` | 1320 |
| `pcw/cpclisp-pcw.dsk` | **CPC Lisp on an Amstrad PCW 8256 or 8512** (`mach/pcw`), the disc that boots it -- no CP/M: our boot sector, our loader, `LISP.IMG`, `HWTEST.LSP`, `APFEL.LSP` (180 KB, the 8256's format: CP/M reads its files). Put it in drive A -- on a Gotek, the image as it is -- and switch on | 1320 |
| `pcw/cpclisp-pcw-classics.dsk` | **the classics disc for the PCW**: the example programs on a CP/M data disc of the same format -- swap it in once Lisp runs, `(load "classics")` | 1320 |
| `pcw/pcwcopy.dsk` | **PCWCOPY, for a CPC with two drives** (a 464 with its DDI-1, a 664, a 6128): a CPC disc -- `RUN"PCWCOPY` -- with the copier that writes the two PCW discs onto real 3" discs: the image on a Gotek as one drive, the 3" drive the other; every track read back and compared; it worked on a 464 with its DDI-1 and a Gotek, for a PCW 8256. Any 180K PCW disc, CPC discs too. `mach/pcw/README.md` has the steps | -- |
| `ti84/` | **CPC Lisp on a TI-84 Plus** (`mach/ti84`), 48 or 128 KB: not a disc but the files for TI-OS -- `cpclisp.8xk`, the app, and the AppVars `HWTEST.8xv`, `APFEL.8xv`, `TORUS.8xv` and the classics, which Lisp reads (and writes) as its files. Send them with TiLP or `tools/ti84/send.py`, the calculator on at its home screen; then APPS, CPCLISP | 1320 |
| `ld4-631.dsk` | **LS-DOS 6.3.1** for the Model 4, its system disc as distributed (Tim Mann's `ld4-631.zip`), which the Model 4 discs are made from -- see below | -- |

Checked on a real CPC 464 with Revaldinho's universal 512K RAM card, on
2026-11-12: all three, every check yes (with the builds before 0.96's,
the same but for the version). **That card wants DIP
configuration 4 on a 464** (switches 1234 = 0100: DK'tronics mode, all
eight banks; 0 on a 6128): its shadow modes give bank 3 to the base RAM,
and the 512K version's loader then stops with "Banks of 64K that answer:
3".

The TRS-80's test passed on Mike's Model III with X-MEM/80, Talker/80
and MIDI/80 (2026-11-12) -- **with X-MEM/80 switched to 16 KB pages**:
in its 32 KB (SuperMem) mode it answers 16 page numbers, and the RAM
disc keeps to 112 KB (`(dir "m:")` says so). The build before this one
(977, the same but for the version) passed there too: `(hwtest)` 8 yes,
and after `(quit)` and `LISP` `(hwtest2)` 2 yes, with all 367 KB of the
RAM disc. For an HxC or a Gotek:
`hxcfe -finput:cpclisp-trs80-model3.dsk -conv:HXC_HFE -foutput:x.hfe`.

**Since 2026-11-18** `cpclisp512.dsk` (26738) and `cpclispfos.dsk`
(26078) have more string space: a disc file's 2 KB buffer and the
function editor's font copy live in the expansion (the RAM disc is 16 KB
smaller for it), and string space is a quarter of the heap -- 7.7 KB at
start, some 5500 cells. After `(hwtest)` and the demos, a `load` and
`(ed 'tree)` had failed for want of it. In MAME: the 512K suite, and
under FutureOS on a 6128 `(hwtest)` 7 yes, eight demos (3.9 KB left),
`(ed 'tree)`, `(load "apfel")`. On Mike's 6128 under FutureOS, build
23879 (the buffer alone) made `(load "apfel")` work after the demos, and
**26078 passed there** (2026-11-18, Mike: "works now"): hwtest, demos,
then `(ed 'tree)` and `(load "apfel")`. The 512K disc's 26738 is the
same code, tried in MAME only.

`cpclispfos.dsk` build 4236 passed on Mike's 6128 under FutureOS (2026-11-17):
`(hwtest)` 7 yes, `(rose)`, the demos and `(reset)` back to the
desktop -- FutureOS from the LambdaSpeak card's slots (the card on its
664/6128 firmware), Revaldinho's card in configuration 0, the disc on the
6128's Gotek as drive A (`LISP.64K` also loads from the card's drive E;
the images come from A). On his 464 the build before it (the same but
for the 664's and 6128's lower ROMs) passed too: 7 yes, `(rose)`,
`(reset)` -- the card on its 464 firmware, `|DDI1,4`, the disc in the
card's drive as A. `mach/futureos/README.md` has the details.

`cpclispfos-n.dsk` (since 1.0) build 9475 passed on Mike's 464 (2026-11-20: the
1.0 ROM, Revaldinho's card in configuration 8, FutureOS from the
LambdaSpeak card's slots, the disc in the card's drive as A):
`(hwtest)` 7 yes, `(rose)`, `(say)`, three starts with `(reset)`
between, `(hwtest2)`, and `save` and `load` of everything hwtest
defined (its far array written as `#S(...)`). The same code passed on
his 6128 the day before (Revaldinho's card in configuration 0, from the
card's drive E and the Gotek's A): hwtest, the graphics, sound, speech,
`save` and `load` on both drives, `cd`, `dir`, `(reset)`, hwtest2.
With **a real 3" drive** as A (2026-12-16, Mike's 464 with its DDI-1,
the card's drive as E, a build before 1320 with the same disc code):
`(dir)` first, then `(load "hwtest")`, `(hwtest)` 7 yes, `(dir)`. The
cursor's fix came after it: checked in MAME (the cursor, the copy
cursor and COPY screen for screen as the ROM version's), then on the
same 464 with build 1320 itself from the Gotek as B (Mike: "everything
checks out").

Every disc here also carries **APFEL.LSP**, the
Apfelmaennchen (`examples/apfel.lsp`): `(load "apfel")`, `(apfel)`.

(HWTEST writes small files to drive A -- LZ.LSP, NOTES.LSP -- and to
`M:`; the 512K version's test 5 takes a minute or two. The Model 4's
writes HWCOPY/LSP and HWSAVE/LSP on its own disc and deletes them.)

The Model 4's test passed on Mike's Model 4 (2026-11-13: from the FreHD,
build 25495, with the Improved Grafyx: `(hwtest)` 8 yes; F1 confirms the
function editor), and in trs80gp from the floppy and from the FreHD
image (trs80gp's FreHD, its boot menu); build 31726, the same code but
for the version, passed there too (Mike: "all checks out"), and the
release's build 475 passed every machine's tests in the emulators. The
Model 4's discs are build 2554 since (2026-11-13): `disc` filled only
the CPC's even rows and left every sixth pixel row out -- `(shapes)`'
discs were striped; Mike: "check out round now". Since 2026-11-14 the
TRS-80 discs are build 19680 (the Model 4's 19042) and the 512K's 19682,
since 2026-11-15 10997 (the Model 4's 11294: the function editor's key
line says SHIFT ->, indent, too; Model I hwtest 8 yes, Model 4 suite 30 ok).
**1.3.2** (2026-12-16): every disc build 1320 -- CPC Lisp on FutureOS
itself (`cpclispfos-n.dsk`) works with a real 3" drive (Mike's 464 with
its DDI-1: the motor's spin-up and run-on, 12 ms steps, disc errors and
write protection reported by Lisp, and `(dir)` no longer puts FutureOS's
directories into bank 3 -- the base RAM's shadow on Revaldinho's card in
configuration 8); its text cursor is back (gone since 1.0) and its copy
cursor shows every time; on the TRS-80 Model I, III and 4 the line
editor's copy cursor shows, as a block (it was invisible). Else 1.3.2 is
1.3.1 but for the version. In the emulators (`tools/release-checks.sh`):
the 464's suite 44 ok, the 6128's 44, the 512K 44, the plain 6128 42,
the Spectrum 43 (with the real esxDOS: `(hwtest)` 10 yes, `(hwtest2)` 2
yes), the MSX 43 and `(hwtest)` 10 yes, the PCW 43 and `(hwtest)` 10 yes
on an 8256 and an 8512, the Model 4 37, the TI-84 Plus 43 and `(hwtest)`
9 yes (7 as a 48 KB calculator); on FutureOS on a 464 and a 6128,
natively and as the firmware island, `(hwtest)` 7 yes; the Model I's
`(hwtest)` 8 yes; Pocket Lisp 37.
**1.3.1** (2026-12-16): every disc build 1310 -- the PCW's disc runs on
a real PCW 8256 (its drive needed a second's spin-up and the motor kept
on through a whole transfer: `(hwtest)` 10 yes there with build 31199,
which 1310 is but for the version); the TRS-80 Model I and III HFEs are
made by the build now (0.99, 1.0 and 1.2 to 1.3 shipped 0.98's); else
1.3.1 is 1.3 but for the version. In the emulators
(`tools/release-checks.sh`): the 464's suite 44 ok, the 6128's 44, the
512K 44, the plain 6128 42, the Spectrum 43 (`disc`'s `(dir)` order is
the PC's folder order in ZEsarUX: its expectation follows the PC's since
an OS upgrade; with the real esxDOS: `(hwtest)` 10 yes, `(hwtest2)` 2
yes), the MSX 43 and `(hwtest)` 10 yes, the PCW 43 and `(hwtest)` 10 yes
on an 8256 and an 8512, the Model 4 37, the TI-84 Plus 43 and
`(hwtest)` 9 yes (7 as a 48 KB calculator); on FutureOS on a 464 and a
6128, natively and as the firmware island, `(hwtest)` 7 yes; the Model
I's `(hwtest)` 8 yes; Pocket Lisp 37.
**1.3** (2026-11-29): every disc build 1300 -- the TI-84 Plus's files
(`ti84/`) are new; on every machine `pprint` into a string stream no
longer garbles its text; else 1.3 is 1.2.1 but for the version. In the
emulators (`tools/release-checks.sh`): the 464's suite 44 ok, the 6128's file tests 44, the 512K 44, the
plain 6128 42, the Spectrum 43 (with the real esxDOS: `(hwtest)` 10
yes, `(hwtest2)` 2 yes), the MSX 43 and `(hwtest)` 10 yes, the PCW 43
and `(hwtest)` 10 yes on an 8256 and an 8512, the Model 4 37, the TI-84
Plus 43 and `(hwtest)` 9 yes (7 as a 48 KB calculator); on FutureOS on
a 464 and a 6128, natively and as the firmware island, `(hwtest)` 7 yes;
the Model I's `(hwtest)` 8 yes; Pocket Lisp 37.
**1.2.1** (2026-11-25): every disc build 1210 -- the PCW's AY plays
the notes without the beeper; everything else is 1.2 but for the
version. In the emulators: the 464's suite 44 ok, the 6128's file
tests 8, the 512K 44, the plain 6128 42, the Spectrum 43 (with the real
esxDOS: `(hwtest)` 10 yes, `(hwtest2)` 2 yes), the MSX 43 and `(hwtest)`
10 yes, the PCW 43 and `(hwtest)` 10 yes on an 8256 and an 8512, the
Model 4 37; on FutureOS on a 464 and a 6128, natively and as the
firmware island, `(hwtest)` 7 yes; the Model I's `(hwtest)` 8 yes.

**1.2** (2026-11-23): every disc build 1200 -- the MSX's SD card files
(`msx/`, build 11262 ran on Mike's HX-10 and VG-8020: 1200 is 11262 but
for the version) and the PCW's discs (`pcw/`, in ZEsarUX only so far) are
new with the release; for the CPC, the TRS-80s and the Spectrum 1.2 is
1.1 but for the version. In the emulators: the 464's suite 44 ok, the
6128's file tests 8, the 512K 44, the plain 6128 42, the Spectrum 43
(with the real esxDOS: `(hwtest)` 10 yes, `(hwtest2)` 2 yes), the MSX 43
and `(hwtest)` 10 yes, the PCW 43 and `(hwtest)` 10 yes on an 8256 and
an 8512, the Model 4 37; on FutureOS on a 464 and a 6128, natively and
as the firmware island, `(hwtest)` 7 yes; the Model I's hwtest 8 yes.
**1.1** (2026-11-21): every disc build 1100 -- the ZX Spectrum's SD
card files (`spectrum/`) are new (build 362 passed on Mike's +2A: 1100
is 362 but for the version and `(demo)`'s list), and `(demo)` lists
what each machine has, in 40 columns. In the emulators: the 464's suite
44 ok, the 6128's file tests 8, the 512K 44, the plain 6128 42, the
Spectrum 43 (with the real esxDOS 0.8.5: `(hwtest)` 10 yes, after
`(quit)` `(hwtest2)` 2 yes), the Model 4 37; on FutureOS on a 464 and a
6128, natively and as the firmware island, `(hwtest)` 7 yes; the Model
I's hwtest 8 yes.
**1.0** (2026-11-20): every disc build 1000 -- the native FutureOS
version is new (`cpclispfos-n.dsk`: build 9475 passed on Mike's 464,
earlier builds on his 6128, then 26017 -- with the image checks -- on
the 464 again; 1000 is 26017 but for the version), `cd` and the reader's
`#S(...)` are on every disc. In the emulators: the 464's suite 44 ok,
the 6128's file tests 8, the 512K 44, the plain 6128 42, the Model 4
37; on FutureOS on a 464 and a 6128, natively and as the firmware
island, `(hwtest)` 7 yes; the Model I's hwtest 8 yes.
**0.99** (2026-11-18): every disc build 990 -- the FutureOS version and
the classics discs are new, and the 512K's and FutureOS's have more
string space (above; 26078 passed on Mike's 6128, the same but for the
version). In the emulators: the 464's suite 42 ok, the 6128's file
tests 6, the 512K 42, the plain 6128 40, the Model 4 35; under FutureOS
on a 464 and a 6128 `(hwtest)` 7 yes, the demos, `(ed 'tree)`,
`(load "apfel")`; the Model I's hwtest 8 yes.
**0.98** (2026-11-15): the 512K's 14340, the plain 6128's 14943, the
TRS-80's 14193, the Model 4's 14431 -- a new `(ed 'name)` lets the last
edited text go when string space is short, and the Model I/III have 3/8
of the heap for strings (6184 bytes free at start, 2315 cells): 512K 37,
6128 35, Model 4 30 ok, the Model I's hwtest 8 yes. Before 0.98:
the function editor's status line was drawn at row 24 -- past a TRS-80's
16 rows, into the Model III's ROM and LDOS variables (it turned LDOS's
clock display on; Mike); it is on the last row now, with the machine's
keys. And `compile-file` wrote a quoted name of a compiled function
(`'compile`) as an empty function: APFEL's .FAS said "not a symbol"
(the compiler: the Model I/III's and the 512K's). Model I hwtest 8 yes,
Model 4 30 ok, 512K 37 ok. From an HxC it worked on his Model 4
too: LS-DOS booted from a built-in floppy drive, `SYSTEM
(DRIVE=2,ENABLE)` for the HxC as drives :2 and :3, the `.hfe` chosen
there, `LISP` (LS-DOS finds it and its images on any drive). The HxC's
settings must be its defaults, all "Auto": they take the bitrate and the
interface mode from the image. **LS-DOS 6.3.1** is MISOSYS's; Roy Soltoff made it free to use
and pass on, which is why it is here. The FreHD image's LS-DOS is the one
from Mike's FreHD card with only LS-DOS's own files kept (at its Level 1K
patches, its Radio Shack hard disc driver RSHARD6 and the CONFIG/SYS that
loads it), every other sector zeroed: `tools/trs80m4/mkhdv.py`, which can
also put the Lisp on any LS-DOS 6 `.hdv`.

The disc versions' own documentation: `mach/cpc512/README.md`,
`mach/cpc6128/README.md`. Licence: GPL-3.0, as the rest of the
repository; what you write in CPC Lisp is yours (see the main README).

Every disc is build 1320 (1.3.2) since 2026-12-16. On the PCW, the
Spectrum and the MSX an earlier build ran on
the real machine: the Spectrum's 362 (the same but for the version and
`(demo)`'s list), the MSX's 11262 (the same but for the version), the
PCW's 31199 (the same but for the version):

`spectrum/` build 362 passed on Mike's ZX Spectrum +2A (2026-11-21:
a DivMMC with esxDOS 0.8.5, the files in a folder `LISP` on its SD
card, `LISP.TAP` started from esxDOS's NMI browser): `(hwtest)` 10 yes,
the keys, `(tune)`, `(rose)`. In ZEsarUX with the real esxDOS 0.8.5
(`tools/spectrum/esxtest.sh`) also `(quit)` and `(hwtest2)` 2 yes.
`mach/spectrum/README.md` has the details.

`msx/` build 11262 runs on Mike's Philips VG-8020 (2026-11-22, the
same cartridge and card): GRAPH as SHIFT (while its own SHIFT was out:
the keyboard's foil connector, reseated since), STOP and ESC. It is build 7971 but for GRAPH, which ran on his Toshiba HX-10
(2026-11-22: an MSX SD Mapper & Megaram 512 KB with Nextor 2.1.0, the
files in a folder `LISP` on its SD card): the keys, the demos, ESC in
`(rose)`; the build before it, the same but for ESC and the clock in float code, gave `(hwtest)`
10 yes there, the demos, sound, `(quit)` back to DOS. In openMSX
(`tools/msx/test.sh`) the regression tests, 43 of 43, and `(hwtest)` 10
yes. `mach/msx/README.md` has the details.

`pcw/` (build 5462, then 1200 for 1.2, 1210 for 1.2.1, 1300 for 1.3,
1310 for 1.3.1, 1320 for 1.3.2) has run in ZEsarUX (2026-11-23: an emulated PCW
8256 and 8512, booted from the disc as a real one boots): the regression
tests, 43 of 43 (`tools/pcw/test.sh`), and `(hwtest)` 10 yes on both;
and in MiSTer's PCW core (2026-11-25, Mike's MiSTer: it boots and runs,
`(hwtest)` passes, `(tune)` on its DKTronics AY -- with the beeper buzzing over it until
1.2.1). **On Mike's real PCW 8256** build 31199 passed (2026-12-16,
from a 3" disc PCWCOPY wrote on his 464 with a DDI-1 and a Gotek):
`(hwtest)` 10 yes; `(quit)`, `(tune)` on the beeper, ESC and the keys
too. The discs before 1.3.1 do not read the real drive: the motor was
given no time to spin up, and stopped during long seeks.
`mach/pcw/README.md` has the details.

`ti84/` (since 1.3) runs on Mike's TI-84 Plus (2026-11-29: 48 KB, OS
2.55MP; the builds before 1300, 1310 and 1320, the same but for the version): the
REPL, the demos, the classics and ELIZA from its archive, saving -- a
file Lisp wrote listed by TI-OS's memory menu, archived there and read
again --, the pager, the function editor, 2ND QUIT, and `(hwtest)` 7
yes, run first of all (after ELIZA, string space is too short for its
lazy load). In TilEm (`tools/ti84/test.sh`) the regression tests, 43 of
43, and `(hwtest)` 9 yes (7 as a 48 KB calculator). Sound in TilEm only.
`mach/ti84/README.md` has the details.
