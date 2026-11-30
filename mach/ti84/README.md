# CPC Lisp on the TI-84 Plus -- work in progress

Mike's TI-84 Plus: OS 2.55MP, boot code 1.03, hardware version 2. It
has a Z80 at 15 MHz, 128 KB of RAM (24 KB of it for the user) and 1 MB
of flash (480 KB for apps and archive).

The plan is CPC Lisp's six images as one **Flash app**, each image a
16 KB page that port 6 maps at &4000. This is the CPC's arrangement,
where only one upper ROM is visible at a time, except that switching
is a single OUT.

## Step 1: the probe (2026-11-29) -- passed

`probe.asm` (page 0) and `probe1.asm` (page 1) make a two-page app,
CPCLISP. On Mike's calculator it showed what TilEm showed:

    CPC LISP PAGE 0
    P=29
    PAGE 1 P=28
    BACK ON 0 P=29
    RAM:828384858687

What it established:

- **An app's pages run downward from its first.** On an empty flash
  the first page is &29. Page 1 is the first page minus one, so a
  switcher can work out every page from `in a,(6)`.
- **Code in RAM runs only in bank B**, &8000-&BFFF (RAM page &81;
  ports &25/&26 set the limits). The page switcher lives at
  `appBackUpScreen` (&9872), which works. It must never map anything
  into bank B itself: a first RAM test did that, its own code went
  away, and TI-OS reset the calculator ("Executing in restricted RAM
  area" in TilEm).
- **RAM pages &82-&87 can all be mapped at &4000** (port 6 with &80
  plus the page), written and read back. That's 96 KB for the heap,
  M: or TI-OS's RAM put aside.
- **A bcall maps the OS's page at &4000**, so `_PutS` cannot read text
  on an app page. The probe prints with `_PutC`, one character at a
  time.
- The app header: 80 0F (length), 80 12 01 04 (key 0104, freeware),
  80 21 (id), 80 31 (build), 80 48 (name, 8 characters), 80 81
  (pages), 80 90, the date stamp and its dummy signature, then 80 7F
  and four bytes. The OS starts right after 80 7F's four bytes, so 16
  zero bytes (NOPs) lead to &4080.

## Step 2: memory mode 1 (2026-11-29) -- passed, TilEm and the calculator

The core's code tests whether a value is a ROM address with `cp #C0`
in 22 places: characters, symbols, cells and then code, in that order.
Moving the core to &4000 would break that ordering. **The 84+'s memory
mode 1** (port 4 bit 0) gives the CPC's layout instead:

- &4000 shows port 6's page with bit 0 clear;
- &8000 shows the same page with bit 0 set;
- &C000 shows port 7's page, which may be flash.

So the plan is RAM &82 at &4000, RAM &83 at &8000, and the images and
machine pages taking turns at &C000. That is the PCW's design, and
`src/` and `lib/` need no change.

TI-OS's protection, while an app runs:
- Flash pages &08-&27 may not execute (ports &22/&23). The app's own
  pages lie outside that range.
- RAM may execute where `(address & &7C00)` lies in &4000-&8000 (ports
  &21, &25, &26). That means the odd RAM pages: &81, &83, &85, &87.
  The resident part therefore goes in &83, at &8000.

The probe's `mode1`:
1. Moves the stack into RAM &81 at &8000-&BFFF, the bank that stays.
2. Maps RAM &80 at &4000, switches to mode 1 and copies itself into
   &83.
3. Calls `m1fn` at &F000 on its flash page 1.
4. Switches to &82/&83 and tests a byte there.
5. Switches back.

TilEm and Mike's calculator both show `MODE1 5A A5`. Before the
resend, the calculator asked "Garbage collect?" (the old app's pages
were marked deleted): the send timed out (error 4) until Mike answered
Yes. TI-OS writes 6 to port 4 (its timer
speed); a read of port 4 gives the interrupt status instead.

## Step 3: CPC Lisp runs (2026-11-29) -- in TilEm, and boots on Mike's calculator

**On the real calculator** the first version reset it at once ("RAM
cleared"). Its resident part ran in RAM page &83, and the hardware lets
code run only in &81. TilEm folds RAM onto 32 KB for that check and let
every odd page run code. The probe had not caught it: its copy of the
code in &83 was the same as the one in &81, so it ran either way. Now
Lisp's RAM is TI-OS's own &80 and &81:
- the loader copies TI-OS's &80 into &82 and &81 into &84;
- `(quit)` copies them back;
- &83 is left alone, because TI-OS keeps data there;
- `M:` is &85-&87, 48 KB.

TilEm is made as strict as the calculator (`build-harness.sh`). Lisp
switches USB interrupts off while it runs (TI-OS leaves them on) and
answers any that come. That version booted on Mike's TI-84 Plus
(2026-11-29: "it boots!").

**`(quit)` then reset it ("RAM cleared").** The check added to `(quit)`
stopped with its black bar: TI-OS's RAM did not come back as it was.
`ramtest.asm`, a one-page app of its own, read `80 81 87 87 87 87 87 87`
on Mike's calculator. That means 48 KB: &80, &81 and one page more,
which every number from &82 to &87 shows. (The first TI-84 Plus have
128 KB; TilEm models those.) So TI-OS's 32 KB cannot be put aside
whole. The loader keeps what TI-OS uses:
- &8000 to (FPS): its system area and the user's variables;
- (OPS) to &FFFF: the variable table and the stack.

These go into the one spare page, with a header holding FPS, OPS and a
sum. It allows 16 KB at most; with more, it says how much to archive
and goes back untouched. `(quit)` copies it back and checks the sum.
There is no `M:` with 48 KB. `TI84_RAM48=1` makes TilEm's &82-&87 show
one page, as on Mike's (RAMTEST reads the same there). **On Mike's
calculator `(quit)` came back to the home screen with nothing lost**
(2026-11-29: "yes that worked").

`MACH=ti84 tools/build.sh` makes `build/ti84/cpclisp.8xk`. It is a
nine-page app of 136 KB:

| page | what |
|---|---|
| first | the header, the loader (`loader.asm`), the resident part's image |
| -1 to -6 | the core and the five library images, unchanged |
| -7, -8 | machine pages A (`page.asm`) and B (`pageb.asm`) |

The loader notes TI-OS's stack, IY and speed on TI-OS's own stack,
copies the resident part into RAM page &83 and starts it. The resident
part (`resident.asm`, at &B400) then:
- builds the IM 2 table (&B900, every vector to &B8B8);
- switches to mode 1 with &82/&83, 15 MHz and timer 1 at 512 Hz;
- starts the core at &C006.

The design is the PCW's (`mach/pcw`): the images and the machine pages
take turns at &C000 (port 7), and the floats, the RAM disc, far arrays
and the natives are its files (symlinks). The machine pages are flash, so
their variables live in RAM: `PVARS`/`PCODE` (`firmware.asm`) declare
them there with rasm's `nocode`. The shared files (`fparith.asm`,
`fpfun.asm`, `fppcw.asm`, `rdisc.asm`) wrap their variables in those
macros. They are empty on the PCW, the Spectrum and the MSX, whose builds
came out byte for byte the same (BUILD_ID=77).

What you get:
- the banner and 3059 cells (the MSX has 2899);
- a 24 by 10 screen (`font.inc`, `tools/ti84/mkfont.py`: 3x5 glyphs,
  lowercase as small capitals);
- graphics on the 96x64 pixels;
- `M:`, the RAM disc, 64 KB in RAM pages &84-&87;
- floats and the compiler;
- `(quit)` back to TI-OS's home screen.

Not yet: files (TI-OS's AppVars), sound (the link port could click).

`tools/ti84/test.sh` runs the suite in TilEm (`ti84run --lisp`). 31 of
31 pass; `test/skip.ti84` lists the file tests, and `sstream`, which hit
a bug of the library's (below). The `.ti84.out` files differ from the
CPC's where the TI-84 Plus rightly does:
- the pretty printer breaks lines at 24 columns;
- one colour (pens read back as 1), and no CPC-only functions;
- 3059 cells (`gc`);
- `M:`'s listing has one file a row.

**Two bugs in TilEm 2.0**, patched by `tools/ti84/build-harness.sh`:
- Its 16-bit ADC and SBC put the overflow into bit 4 (H), not P/V. So
  `jp pe` never jumped, and `(+ 16383 1)` wrapped to -16384.
- It keeps register pairs in 32 bits, and `JP (HL)`, `JP (IX)` and
  `LD SP,HL` copied all 32. A carry left above bit 15 made the PC
  &FFFFC127, and the calculator reset: the compiler's VM dispatches by
  `JP (HL)`.

**A bug in the library**, found here: `pprint` into a string stream
garbles its text when it breaks a line. `pp_bodycount` calls `CORE
sym_to_tokbuf`, which overwrites TOKBUF, where the stream collects its
text. A CPC shows it with a long form. The fix is the library's, for
every port.

### The keys

Like TI-OS: 2ND and ALPHA are pressed before the key they change.
2ND ALPHA locks ALPHA, and ALPHA again unlocks it. ALPHA twice gives a
small letter. **ON breaks** (the CPC's ESC).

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
| MODE | COPY (the function editor's done) | | ESC |
| Y= | TAB | | |
| arrows | the cursor | a line's ends (CPC CTRL) | the copy cursor (CPC SHIFT) |

## Tools

| | |
|---|---|
| `tools/ti84/mkapp.py` | pages to `.app` (flash image, for the emulator); with `--key` (or `$TI84_KEY`) signed, plus a `.8xk` for the calculator |
| `tools/ti84/send.py` | sends a `.8xk` (or a variable) over USB through TiLP's libraries (Ubuntu's `tilp2` package) |
| `tools/ti84/ti84run.c` | TilEm 2.0's emulation core, headless: `app`, `run`, `key`, `shot`, `text`, `regs` commands from a script |
| `tools/ti84/build-harness.sh` | builds TilEm's core (patched: above) and `build/ti84/ti84run` |
| `tools/ti84/ti84run --lisp` | types a file at CPC Lisp in TilEm and prints the transcript (the PCW harness's protocol: EDHOOK, the paste buffer, `t_out`) |
| `tools/ti84/test.sh` | the suite (`test/NAME.ti84.out` where it differs) |
| `tools/ti84/mkfont.py` | the 4 by 6 font |

**Signing** follows RabbitSign (Benjamin Moody): a Rabin signature
of the app's MD5 with key 0104, the key TI gave out for free apps. The
key file is RabbitSign's `keys/0104.key`. It stays outside this repo,
in `~/claude/ti84/src/rabbitsign/keys/`. The calculator checks the
signature as the app arrives and accepted ours.

**The emulator needs a ROM**: a dump of Mike's calculator
(`~/claude/ti84/ti84p.rom`). That is TI's, and never goes in the
repo. It was dumped over USB with libticalcs. Ubuntu's libticalcs has
TiLP's ROM dumper stripped out, so the dumper from tilibs' `rom84p.h`
was sent as a program first. `ti84run`'s `app` command wipes the app
area (pages &0E-&29) in its copy and puts the app at &29, as the OS
would on an empty flash.

**Room**: the calculator came with 12 apps, which left 25 KB of
flash free. Mike reset them (2nd MEM, 7:Reset, ARCHIVE, 2:Apps), and
451 KB was free after that. Deleting apps over USB timed out (the OS
doesn't answer the delete), so do it on the calculator.

## Next

- Files as TI-OS's AppVars, through TI-OS with its RAM put back for the
  call.
- Sound through the link port, maybe.
