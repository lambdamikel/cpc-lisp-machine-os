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

## Tools

| | |
|---|---|
| `tools/ti84/mkapp.py` | pages to `.app` (flash image, for the emulator); with `--key` (or `$TI84_KEY`) signed, plus a `.8xk` for the calculator |
| `tools/ti84/send.py` | sends a `.8xk` (or a variable) over USB through TiLP's libraries (Ubuntu's `tilp2` package) |
| `tools/ti84/ti84run.c` | TilEm 2.0's emulation core, headless: `app`, `run`, `key`, `shot`, `text`, `regs` commands from a script |
| `tools/ti84/build-harness.sh` | builds TilEm's core and `build/ti84/ti84run` |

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

- The core assumes it sits at &C000 (its `cp #C0` SUBR tests). Here
  code runs at &4000, so that address becomes a build setting.
- The RAM layout: the heap in RAM pages &82-&87 or in banks B and C,
  with TI-OS's RAM put aside while Lisp runs.
- A machine layer for text on the 96x64 screen, keys, TI-OS's floats
  (BCD, as on the MSX) and files as AppVars.
