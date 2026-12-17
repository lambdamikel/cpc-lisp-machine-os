# CPC Lisp 1.3.2 — working notes for Claude

*A Lisp machine for the Amstrad CPC.* Version 1.3.2 since 2026-12-16 (FutureOS on a real drive, the cursors), 1.3.1 from 2026-12-16 (the PCW on a real drive), 1.3 from 2026-11-29 (the TI-84 Plus), 1.2.1 from 2026-11-25 (the PCW's AY without the beeper), 1.2 from 2026-11-23 (the MSX, the Amstrad PCW), 1.1 from 2026-11-21 (the ZX Spectrum, the demo menu fit for 40 columns), 1.0 from 2026-11-20 (FutureOS itself, cd everywhere, #S), 0.99 from 2026-11-18 (FutureOS, string space, the classics), 0.98 from 2026-11-15 (fixes from the real machines), 0.97 from 2026-11-13 (the Model 4), 0.96 from 2026-11-12 (evening), 0.95 from 2026-11-12, 0.9 from 2026-11-07 (the
banner, the ROM headers' version bytes and the documents' titles say so).

A Lisp machine for the Amstrad CPC: **six ROMs** -- an auto-boot core and
five library ROMs -- that start a Lisp instead of BASIC. Mike's brief, 2026-11-06: a modern dialect
with Common Lisp syntax; speed is not the point and no byte-code compiler is
needed, though one would be nice later; closures; graphics, disc and sound.

These notes carry over what was learned on LambdaSpeak 4
(`~/git/lambdaspeak4`, private), so a session in this repo does not have to
rediscover it. That project's memory notes do not load here -- this file is
the bridge. Keep it current; put new lasting lessons here or in this repo's
own memory.

## The design

`docs/design.md` is the readable account of how it all works, and
`docs/internals.md` the deep end (the `%` names, closures, tail calls,
the speed work, the bootstrap step by step, with real listings); the
README, `docs/tutorial.md`, `docs/reference.md` are the user's side;
this file is the working notes behind it. Settled with Mike on 2026-11-06:

* **It must run on every CPC** (464, 664, 6128). Firmware is called **only
  through its vectors**, never at ROM-internal addresses. Past &BD37 the
  jumpblocks differ between the 464 and the 664/6128 -- see *CPC facts*.
* **Floats are wanted, through the firmware's maths package** (it is in the
  firmware ROM, not BASIC's, so it survives replacing BASIC).
* **Don't worry about ROM slots or numbers**: any number that does not
  collide with a built-in ROM (0 is BASIC, 7 the disc ROM). Development is
  in MAME; each build that passes the tests goes on the card, for the
  real 464.

What is built (`src/`, read `src/lisp.asm`'s header first):

* **ROM 0 is the core**, a foreground ROM: at 0 (ROMDIS) it replaces BASIC;
  at any other number `|LISP` starts it. It calls **KL ROM WALK** itself, as
  BASIC does, or no background ROM (disc!) is initialised.
* **Z80 assembly with rasm.** Common Lisp syntax and semantics where they
  fit: Lisp-2 (`#'`, `funcall`), symbols upcased, lexical closures, special
  variables (`defvar`), `defmacro` + backquote, `block`/`return-from`,
  `catch`/`throw`, `labels`/`flet`, `setf` on the usual places, `&optional`
  `&rest` `&body` `&key` `&aux` and destructuring. Unknown keys are
  ignored (as with `&allow-other-keys`); a plain key var X matches :X by
  name, so binding interns nothing.
* **Objects**: 16-bit words, tag in the low bits. Fixnums are 15-bit
  (-16384..16383). Symbols live in a fixed region (&0500-&14FF, 512 slots);
  cells (4 bytes) above; strings in a compacted block space; characters and
  markers are immediates below &0500. `src/defs.asm` has the layout.
* **Fixnums 512-639 have the markers' high byte** (&0401-&04FF; UNBOUND,
  EOFMARK... are &04xx with bit 0 clear): a test for a marker on H alone
  must look at bit 0 of L too. `check_real` did not, and `read` from a
  string or file said "syntax error" for 512-639 until 2026-11-12.
* **GC**: mark and sweep; marking is iterative with a 256-word mark stack
  and a heap rescan on overflow (not pointer reversal -- simpler, any depth).
  The machine stack is scanned **conservatively**, so native code may keep
  Lisp values on it; it must never hold a raw block-space pointer across an
  allocation (blocks move).
* **Eval** is a loop with proper tail calls; the Lisp has its own 4 KB
  machine stack (the firmware's is tiny), checked against overflow.
* **Input** is the library's line editor (below), or the firmware's EDIT
  without library 1; ESC is polled during evaluation (a counter, and the
  key buffer).
* **The library ROMs** (`lib/`, any numbers 1-6; MAME's ROM box makes them
  1-5, the VM ROM last) are up to four *parts*, each its own ROM: part 0
  (`lib/lib.asm`, LISPLIB.ROM) has graphics, sound, keys, the text screen,
  strings and characters (`lib/strings.asm`), the editors, pp, files, the
  RAM disc and the printers and readers (`lib/streams.asm`); part 1
  (`lib/lib2.asm`, LISPLIB2.ROM) floats, `format`, `sort` (`lib/seq.asm`),
  lists/sequences/`coerce` and what moved out of the core
  (`lib/lists.asm`), structures, the card; part 2 (`lib/lib3.asm`, LISPLIB3.ROM) the Lisp-defined
  functions and macros (`lib/lisp.lsp`) only -- nearly full; part 3
  (`lib/demo.asm`, LISPDEMO.ROM) `loop` (`lib/loop.lsp`, its expander
  `lib/loop.asm` -- a part may hold natives as well as text), more library
  Lisp (`lib/lisp2.lsp`) and the demos (`lib/demo.lsp`): new library code
  goes here or in part 1. **A fifth part is not possible as it is**: an
  LSUBR's or AUTOLOAD's data word keeps the part in two bits (the VM ROM,
  below, is no part). Space (2026-11-19, after `cd`): core 58 bytes
  free (TRS-80 94), parts 0-3 113, 114, 296, 409; the VM ROM 568 (512K
  and the island: part 0 25, part 1 31; the plain 6128's part 0 21,
  part 1 406; FutureOS itself 72, 133; the TRS-80's part 0 2926). A change to part 0 must give back what it takes
  there: fe_reserve's size tests compare high bytes (`ld a,h : cp n`,
  the sizes are whole pages) to pay for the drop.
  `src/xrom.asm` explains the arrangement: the core finds
  them by signature and build number (all ROMs come from one
  `tools/build.sh` run, and call each other by address), each says which
  part it is (header +22); calls cross through a trampoline in RAM using KL
  ROM SELECT; a library name costs nothing until the reader interns it, and
  a Lisp-defined function is read from the ROM's text on its first call
  (autoload). An LSUBR's or AUTOLOAD's data word is its ROM address with the
  part in the top two bits. Each part is assembled against the core's
  symbols (`build/core.inc`) and may use its constants and variables
  directly, its code only through `CORE`, and must hand the core RAM
  pointers only. **A part cannot call another part's code**: what they
  share is in `lib/common.asm`, a copy in each; a float met by part 0's
  `lint_hl` goes through the core (`num_int`). `tools/mklib.py` builds each
  part's table from its main file's includes and `;@lisp` lines, checking
  names across all parts. A new part: a main file like `lib/lib2.asm`, a
  line in `build.sh` and in the MAME scripts.
* **The line editor** (`lib/editor.asm`, asked for by Mike) replaces EDIT
  when the library is present: a typed `)` shows its `(` (beeps if there is
  none), continuation lines come indented Lisp-style, TAB, up-arrow history,
  and the CPC copy cursor. The REPL calls `EDHOOK` (a RET in RAM) before
  every line; the harness watches that, not EDIT.
* **Files** (`lib/disc.asm`): `(load "name")`, `(save "name" [symbols])`
  -- everything the user defined if none are named, pretty-printed --
  and `(dir)`, through the CAS vectors (AMSDOS, Parados, the card, tape).
  ".LSP" is added to a name without a ".". "Defined by the user" means not
  by library text: `lib_eval_text` sets `V_LIBDEF` while it evaluates, and
  `defun`/`defmacro`/`defvar` record that per symbol in the `LIBDEFS`
  bitmap (so a user's `TEST` is saved, an autoloaded `REMOVE` is not). The
  reader reads the open input
  file (`V_INSRC` 3), `putc` writes the output file (`V_OUTMODE` 3); the 2
  KB buffer is lent like the editor's, and toplevel abandons open files.
* **Streams** (`lib/streams.asm`, `open`/`close`/`with-open-file` in
  `lisp.lsp`): the printers and readers moved out of the core into part 0
  with CL's stream argument. NIL/T is the screen and keyboard, anything
  else the firmware's one input or one output file: `so_from`/`si_from`
  switch V_OUTMODE/V_INSRC for the call (the file's column and pushed-back
  character live in SO_FCOL/SO_FPEEK in between) and leave what to put
  back on the stack under the caller's return -- the native ends with
  `jp so_back`/`si_back`/`si_eof`. An input and an output file may be open
  at once: `fl_lend` lends a second 2 KB below the first, `fl_release`
  gives both back when neither is open (block space became 11/64 of the
  heap for that). A stream is `#S(FILE-STREAM name direction open-p)`.
  String streams (`lib/lisp2.lsp`, demo part): `#S(STRING-OUTPUT-STREAM
  chunks)` -- a printer prints into TOKBUF (mode 1) and `so_back` pushes
  the text as a string chunk -- and `#S(STRING-INPUT-STREAM string index)`
  read through V_INSRC 2, the index stored back by `si_back`. The natives
  tell the kinds apart by slot count (`so_kind`: 2, 3; a file stream has
  4). `*standard-output*` is a builtin special (S_STDOUT), NIL = screen.
  `so_kind` keeps IX: `so_from`/`si_from` hold their return in it, and a
  CORE call inside once sent it astray (the machine reset).
* **The RAM disc** (`mach/cpc/ramdisc.asm`): drive `M:` in the 6128's second
  64 KB, one linear space read and written a byte at a time through the
  gate array (configurations &C4-&C7 map a bank at &4000-&7FFF, &C0 maps
  it back at once -- the heap is there too; the code runs in the ROM at
  &C000 and the stack is above &8000). A 1 KB directory (63 entries), then
  the files packed; deleting moves the later ones down. `load`/`save` on an
  `M:` name swap three CAS vectors (close, abandon, char) for far calls
  into the library while the file is open, so the core's reader and putc
  need no change; close or abandon (toplevel, on an error) put the disc
  ROM's back. A 464 is recognised by a write under &C4 landing in main
  RAM. State: 64 bytes at `RDISK` (&B0C0), above the trampoline.
* **The function editor** (`lib/fed.asm`, Mike's idea): `(ed 'foo)` shows
  foo's definition pretty-printed (`lib/pp.asm`, also `pprint`) on a full
  screen; COPY or CTRL-S reads and evaluates it, ESC drops it; `(ed)`
  reopens the last text (kept in `V_EDITSTR`). **A new `(ed 'name)`
  lets that text go when the buffer would not fit** (fe_reserve with B
  = 1: drop, collect, try once more -- Mike's Model III said "out of
  string space" after an afternoon of editing, `(gc)` or not,
  2026-11-15). The reader's `V_SRCOBJ` is a GC root and kept the text
  alive after its evaluation: it is cleared where the reader stops
  reading a string (the fed's `.end`, `tl_state`). Its buffer is lent from the
  top of block space (`V_BLKSAVE`; toplevel gives it back). The core's
  `putc` can print into memory or just count (`V_OUTMODE`), and the reader
  can read a string by index (`V_INSRC` 2), which the GC may move.
* **Floats** (`lib/float.asm`, part 1) are the firmware's 5-byte reals (about nine
  digits), kept in block space behind a typed cell (`HDR_FLOAT`) as a
  string's characters are. The core keeps the fixnum arithmetic: each
  numeric subr starts with `nums_v`/`nums_1`/`nums_2`, which hand the whole
  call to the library (`lnum_arith`, keyed by the `NUM_` label after the
  call) when an argument is not a fixnum -- and `num_ovf` does the same on
  integer overflow, so `(* 200 200)` is 40000.0. The reader and printer
  call `lnum_read`/`lnum_print`; a token too big for a fixnum reads as a
  float. `/` gives a fixnum only for a whole quotient of fixnums. Graphics
  and other natives taking integers round floats (`lint_hl`).
* **`format`** (`lib/format.asm`, its header lists the routines): all of
  CL's directives but `~/name/`, parameters, `:` and `@`, `~{` `~[` `~(`
  `~<` recursively. The destination: `t` (`*standard-output*`), a stream,
  or `nil` -- printed into TOKBUF through `to_string_ix` (255 characters at
  most). On the screen a lone LF in output is a new line (`putc` adds the
  CR).
* **`unwind-protect`** is a third frame kind (2) beside block and catch;
  `throw`/`return-from` run the cleanups of the frames they pass, and
  `toplevel` runs any left (an uncaught error, ESC), each frame taken off
  before its forms run (`run_cleanup`, `tl_state` resets the reader and
  printer first).
* **Errors can be caught**: `%catch-errors` (a special form) pushes frame
  kind 3, with the reader's and printer's state under it, and answers
  `(T . value)` or `(NIL . (message . objects))`. `error` (lisp.asm) and
  `%signal` unwind there (cleanups run) when such a frame is about --
  never for ESC, out of memory or stack overflow. `error`, `ignore-errors`,
  `handler-case` are Lisp (lisp.lsp); a condition is its message string.
* **Multiple values**: `values` (library) sets V_MVN/V_MV1/V_MV2/V_MVL;
  `apply_core` clears V_MVN at every call's start; `multiple-value-list`
  (a special form) takes them if the form's value is V_MV1 (else it is
  one value). `floor`/`truncate` (core) and the library's roundings set
  the remainder; the REPL prints every value.
* **The extended LOOP**: `loop` is a macro (`lib/loop.lsp`, in the demo
  part); a simple loop becomes the core's `%loop` special form, a keyword
  loop goes to `%loop-expand` (`lib/loop.asm`, in the demo part, native: a Lisp
  expander cost 2000 cells and 3 s an expansion). It parses the clauses
  into lists in an IX frame and builds forms from byte templates
  (`lp_build`: TQ_L/TQ_E a list, TQ_S a word, TQ_A/TQ_P an argument or its
  elements); temporaries are the interned `%0`, `%1`... (nested loops
  shadow them), keywords matched by name (`lp_kwt`) or, for builtins like
  IF, by address (`lp_kwb`). A for clause that ends does `(return-from
  %loop nil)`, so finally runs; a user's `return` leaves `%loop`'s own
  block and skips it.
* **Structures**: HDR_STRUCT, a vector by another header (the GC marks it
  as one, the printer shows `#S(...)`), element 0 the type. defstruct and
  the hash tables (`lib/structs.asm`, `lisp.lsp`) are built on it.
  `setf` on an unknown place calls the operator's SETF property with the
  arguments and the value (`defsetf`).
* **Vectors** (one-dimensional; `aref`, `svref`, `elt`, `vectorp` in
  `src/subrs.asm`, `make-array` and `vector` in part 1, `lib/structs.asm`,
  for the core's room): a typed cell
  (`HDR_VECTOR`) whose block holds the elements, a word each. Its header is
  "raw" (the data word is not a Lisp value), but `mark_value` and `rescan`
  follow the elements, and a block-less vector (mid-allocation) is skipped.
  `make-array` (`:initial-element`), `vector`, `aref`/`svref` (also on
  strings) with `setf`, `elt`, `length`, `vectorp`, `#(...)` both ways.
* **MIDI** (2026-11-12, Mike: "midi-note"): `midi-out` is each machine's
  native (mach/*/card.asm), `midi-note` and the rest Lisp
  (lib/lisp2.lsp), numbered as the card's own RSXs (channels 1-16,
  instruments 1-128, values masked to 0-127). On the CPC the card goes
  into its MIDI mode (&D0 &42 0) at the first MIDI byte, V_MIDI says so,
  and every native that writes &FBEE otherwise calls `cd_speech` first
  (&FF 20 out; it sends a System Reset down the wire). MAME has no card:
  `LISP_CARDLOG=file` logs the bytes written to &FBEE, and a test named
  `card*` gets them at the end of its transcript. On the TRS-80,
  `M_MIDI` (port 8, 470 us after each byte) copies them to the printer
  under `-ee`, as `<90>`.
* **Speed** (2026-11-06): `tools/run.sh -p prof.txt` counts every
  instruction fetched while lines run, `tools/profile.py prof.txt [-l]`
  sums them by routine. Done so far: arguments that are constants or
  variables skip `eval` (ev_cons), `FNBOUND` (a byte per symbol at &0300)
  spares calls the flet/labels search, two-fixnum `+ - <`... skip
  `nums_v`, ESC is polled per body (progn), not per eval, `sort` is native,
  plain lambda lists bind straight from the stack, `apply`/`mapcar`/
  `funcall` and the library's calls build no argument lists. fib 17 went
  from 1103 to 660 frames (197 compiled). The interrupt-time firmware is
  ~8% of any run; a cross-ROM call (KL ROM SELECT twice) is expensive.
* **The compiler** (Mike, 2026-11-07: "compile" and "compile-file" for
  bytecode). `lib/vm.asm` is a sixth ROM, the VM ROM (MAME rom5, the
  card's slot 1 as ROM 1): it says "part 4" in the library header, which
  `lib_try` takes as V_VMROM -- not a part: it has no names of its own.
  A compiled function is a typed cell, HDR_CODE (&8A: its data is a Lisp
  value), data = its code vector V ([0] the bytecode, a string; [1] the
  name; then the constants), (V . env) for a closure, or a fixnum k --
  the VM ROM's kth function (vmtab.asm: natives, and bytecode kept in
  that ROM). `apply_core` sends HDR_CODE to VMCALL (like LIBCALL, to
  VM_ENTRY = &C028 in the VM ROM); the VM calls anything else through
  `apply_n` (DE = function, HL = &arg 0, C = n: copies the call into a
  frame of its own). `lib/vm.asm`'s header explains the machine: a stack
  machine, DE = PC, IX = the frame, operation k = byte 3k = the low byte
  of its JP stub in a dispatch page; the frame has the same four words
  under the arguments whether the interpreter (apply_core + ROMCALL) or
  the VM called, so RET is `ld sp,ix`, pops and `ret`. Blocks move only
  in a GC (V_GCS counts them): after anything that allocates, `vm_fix`
  moves the PC along if the code moved. The VM's names (`;@vm` lines)
  are kind 3 entries in part 1's table: the symbol gets a HDR_CODE cell
  with the number.
* **The compiler is Lisp** (`lib/compiler.lsp`), too big to run
  interpreted on a CPC (5500 cells), so `tools/bootstrap.py` -- a small
  interpreter of the Lisp it uses, no library macros (no `do`, `loop`:
  `%loop`) -- runs it on itself at build time and writes its bytecode
  into the VM ROM (build/vmcode.asm). All of it shares one pool of
  constants (vm_pool, read from its text the first time, V_VMROOT;
  `compile` lets it go again, `%vm-release`); a constant that names one
  of the compiler's functions becomes a reference to it, so they cost no
  symbols. A change to the compiler is a change to the ROM: rebuild.
  The compiler's calls of its own functions become CALLR k n (no
  constant, no cell). How it works (variables, boxes, the restarts when
  a variable turns out to be captured) is at the top of compiler.lsp.
  Space: VM ROM 574 bytes free, core 22; the pool 178 of 256 constants;
  the dispatch page is full (85 operations: a new one must replace one).
* **What a compiled call costs**: a call of something not compiled goes
  out through ROMCALL (KL ROM SELECT twice) and apply_n -- some 2000
  T-states, more than the interpreter's own call. So the usual builtins
  are operations (car... list, +, *, <, oddp, aref and its setf), and
  `vm_fn` takes a symbol's function as it is (only an autoload goes to
  `coerce_fn`). Measured (MAME, frames): sum of a 300-list 18 -> 2,
  dotimes with oddp 67 -> 21, vector fill and sum 22 -> 3, fib 17
  660 -> 197.
* **`compile-file`** reads the whole source first (two open files take
  4 KB of string space; with the compiler's pool that does not fit on a
  464 with a disc ROM), then writes `(setf (symbol-function 'f) (%code
  '("hex"...) (list constants...) 'f))` per defun -- `%code` (a VM
  native) makes the function again, so `load` needs no compiler.
  **A constant that is a symbol is written as one**: `cc-write` asked
  `%fn-info`, which for a symbol looks at its *function* -- a quoted
  `'compile` (a VM function) came out as an empty `(%CODE '("") (LIST)
  'NIL)`, and APFEL's .FAS said "not a symbol: #<FUNCTION>" at
  `(fboundp 'compile)` (Mike, 2026-11-14, on the Model III; fixed,
  test/disccomp's NAMES).
* **The machine layer** (2026-11-11, Mike: "start with the CPC abstract
  interface version"): everything CPC-specific is in `mach/cpc/` --
  `firmware.asm` (every firmware entry point, by name), `machine.asm`
  (the interface: `CON_` `KEY_` `VID_` `GFX_` `SND_` `FILE_` `FP_` `SYS_`
  names, each an equate to the firmware routine with that contract),
  `memmap.asm`, `mmacros.asm` (`MACH_START`, `MACH_INIT`, `FM`,
  `SYS_RESET`), `fp.asm` (fmcall), `fr.asm` (the fed's renderer:
  `VID_INIT`, `VID_CHAR`...), `ramdisc.asm` (`RDISC_*`), `card.asm`,
  `natives.asm` and `graphics.asm` (the CPC's own Lisp functions, which
  `lib/gfx.asm` includes where they were). `src/` and `lib/` name no
  firmware routine any more: use the interface names, and add one to
  `machine.asm` (and `mach/README.md`, the contract) when a new firmware
  call is needed. The build passes `-I mach/$MACH`; `tools/mklib.py`
  finds included machine files there and lists natives in assembly
  order. The split changed no byte of the ROMs: **check refactors with
  `BUILD_ID=n tools/build.sh`** before and after and `cmp` the ROMs.
* **Ports** (Mike, 2026-11-11), in this order: TRS-80 Model I/III with
  X-MEM/80 (Mike's own 512 KB card, `~/git/x-mem-80`: in X-MEM/80 mode 32
  pages of 16 KB, `out 65` maps one at &8000, `out 66` at &C000 -- the
  six images would run unchanged at &C000; Talker/80 and MIDI/80, also
  his, for speech and sound), then the ZX Spectrum 128/+2/+3 (banks 0,
  1, 3, 4, 6, 7 at &C000 are exactly six), the TRS-80 Model 4, MSX1, the
  TA alphatronic PC and the Sharp MZ-700; and the NABU PC (Mike,
  2026-11-17: "the Naboo computer" -- the 1982 network computer: Z80
  at 3.58 MHz, 64 KB, TMS9918A video, AY-3-8910 sound). Mike: "very
  similar to the MSX port" -- the MSX1's video and sound chips: write
  the TMS9918A/AY-3-8910 parts of the machine layer once, for both.
  Mike has all of these; no PCW, MSX2 or Enterprise.
* **The TRS-80 port** (`mach/trs80/`, branch `trs80`; its README has the
  user's side). Lessons, each one cost a round:
  * trs80gp delivers `-i`/`-if` typed input only to a program waiting in
    the ROM's key routine at &0049, not to one polling &002B: KEY_WAIT
    waits there. `-iw` waits for screen text; a killed trs80gp writes no
    printer file, so tools/trs80/run.sh uses `-itime` and `-it -ix`.
  * `-ee`: write 255 to port &47, *read it back*: 1 means extensions
    (not the carry). 128 to &47 exits with BC.
  * LDOS finds SYS0-SYS13 by directory position (the first two entries of
    each directory sector), not by name: a file put there runs instead of
    the overlay (DIR, LIB ran LISP/CMD). tools/trs80/ldoswrite.py skips
    those entries.
  * The Level II ROM's single divide needs its helper copied to &4080
    (from &18F7, 14 bytes) as BASIC does at start: under LDOS it is not
    there and LOG, SIN, SQR... hang. The ROM's function table at &1608
    gives the entry points; the Model III's ROM has them at the same
    places.
  * The CPC's five-byte reals are Microsoft's binary form with a 32-bit
    mantissa: to and from the ROM's single and double is copying bytes.
  * float.asm counts on FP_MOVE and FP_CMP keeping BC and DE (a `djnz`
    after FP_MOVE); keep that in any machine's maths.
  * Block space and file buffers are machine choices (MACH_BLOCKS,
    FILE_BUFSIZE): with half a CPC's heap the CPC's 11/64 left too little
    string space for compiled code. A quarter (4 KB) ran out too, after
    an afternoon of demos and editing (Mike's Model III, 2026-11-14:
    every name read stays): 3/8 since 2026-11-15, 2315 cells at start
    (2827 before).
  * The RAM disc (`rdisc80.asm`, pages 9-31) is seen in the &C000
    window, where the machine page itself runs: `RS_XFER` (resident)
    maps a page for one LDIR to or from RAM below &C000 (the file's
    buffer). A machine call (`M_DELETE`...) is a line in mkjumps.py.
  * LDOS's ticks: a Model I's at &4040, 25 ms, a byte running on
    through the seconds (&4041 seconds, &4042 minutes, &4043 hours); a
    Model III's at &4216 count 30 down to 1 within each second (&4217).
    Measured in trs80gp with probe programs. (time) is built on them.
  * Talker/80 (2026-11-12, a real Model III): a TRS-80 reset resets it to
    its DIP switches' mode, while X-MEM/80 keeps RAM -- so the "DECtalk
    is on" flag (TK_MODE) is cleared at every Lisp start (m_init); plain
    text speaks in any mode, DECtalk's brackets do not. Each control byte
    makes its firmware wait 200 ms, set the chip up and EMPTY its text
    buffer, and a second control byte meanwhile is lost: `tk_ctl` waits
    until it says ready (bit 7) before anything else goes (sending &E9
    &EE before every line silenced every line). The firmware keeps the
    CR that starts speaking to itself, and DECtalk speaks a clause only
    once it ends (a full stop, a new line): `say` sends LF, then CR --
    without it, phonemes in [] stayed silent (its Daisy ends "]\n"). Its
    Epson chip is DECtalk 5.01: arpabet is two characters a phoneme, the
    L is `ll` (a bare `l` ends the song there); LambdaSpeak 4's DECtalk
    Mini takes both.
  * A TRS-80 has no COPY and no CTRL: SHIFT down-arrow then C is COPY
    (&E0), then S is CTRL-S (&13) -- the function editor's "done" was
    out of reach before (k_comp in page.asm). `(reset)` goes back to
    LDOS (SYS_RESET = M_QUIT): RST 0 with X-MEM/80's pages switched hung.
  * **The copy cursor was invisible on the Model I/III and 4 until
    2026-12-16**: the line editor draws it with CON_INVERSE around a
    CON_WRCH, and CON_INVERSE was a RET there (no inverse video). Now it
    toggles `c_inv`, and c_put draws &8F (the function editor's cursor,
    fr.asm) for the character meanwhile. Checked in trs80gp by `-ik`
    (SHIFT row 7 bit 0, up row 6 bit 3, F1 row 7 bit 4) and `-it` text
    dumps between the steps; on the Model I my `-ik` SHIFT down-arrow
    never gave the compose prefix (C came as a plain c) -- not looked
    into: Mike's Model III takes it.
  * **The function editor drew its status line at row 24** (the CPC's
    last), on a TRS-80 &3C00 + 24*64 = &4200-&423F -- the Model III's
    ROM and LDOS variables (the time at &4216-&4219): 64 bytes of &8F
    there turned LDOS's clock display on, ticking with nonsense (Mike,
    2026-11-14). The row is VID_ROWS-1 now, and a TRS-80's fr.asm gives
    its own words (VID_STATUS, plain: its "inverse" is a block). The
    Model 4's went to &FF80 (unused video RAM). trs80gp has X-MEM/80
    only on a Model I: the Model III's build cannot be run there -- the
    Model I's has the same images.
  * What works where is marked in docs/reference.md (**CPC only**,
    **TRS-80 only**, *TRS-80:*) and the tutorial; keep it so when adding a
    machine-specific function (mach/*/ natives are the list).
  * rasm evaluates `assert` and `repeat` where they stand: a symbol in
    them must be defined above (an equate after it is "not found").
  * The images are compressed (`tools/trs80/lz.py`, decoded by the
    loader) to fit one single-density disc: change the format in both.
  * To work while tests run on build/trs80: `MACH=trs80
    OUT=build/trs80-dev tools/build.sh`, `TRS80_BUILD=... run.sh`.
* **The 512K CPC** (`mach/cpc512/`, branch `cpc512`, 2026-11-12; Mike
  asked for it against Revaldinho's expansion, "the standard for the
  464"): the six images loaded from disc (`RUN"LISP`, LISP.BIN =
  `loader.asm`) into block 3 of banks 0-5, run at &C000 in configuration
  C1 (&C1 + 8 x bank); SYS_BANK is one OUT. Its README has the design.
  Lessons:
  * The CPU sees the screen's RAM only in C0, so a **resident part** in
    main RAM (`resident.asm`, &A160-&A6EF) holds a trampoline per
    firmware routine (`call fwc : dw addr`; `tools/cpc512/mkfw.py` makes
    `firmware.asm`/`fwtab.inc` from mach/cpc's -- the maths package and
    the KL ROM routines are called directly), the fed's renderer, the
    file routines' dispatch, RS_XFER. At &9800 it left too little string
    space (discstream failed): &A160 now, just room for it.
  * **BASIC's RUN of a binary restarts the firmware**: the cassette
    vectors were back ("Press PLAY"). The loader calls KL ROM WALK itself.
  * **Block space reaches below &8000**: the second file buffer (fl_lend)
    was at &4000-&7FFF, where RS_XFER maps the RAM disc's block, and an
    M: output with any input open wrote garbage. RS_XFER copies through a
    128-byte buffer of its own, each side in its configuration.
  * The file dispatchers (RS_FGETC...) keep everything but AF, as CAS IN
    CHAR / OUT CHAR do (DE was lost at first).
  * `(basic)` is a reset; |BOOTLISP is a stub (the images are no ROMs).
  * **On the real 464 with Revaldinho's universal 512K card**
    (2026-11-12): "No 512K expansion found" until its DIP switches
    went to configuration 4 (0100, DK'tronics mode, 512K): in shadow
    mode (8, 12) bank 3 shadows the base RAM, so only banks 0-2
    answer. The loader now says how many answer. Then it booted, and
    **everything passed** there: `HWTEST.LSP` on the disc --
    `(load "hwtest")`, `(hwtest)`: cells, two files at once (A: to M:),
    lazy loading through Parados, the RAM disc, far arrays into banks 6
    and 7, a far array, the compiler; by hand (rose), (ed), ESC, (say);
    after CTRL-SHIFT-ESC and RUN"LISP, `(hwtest2)`: the far array and
    M:'s file kept. (Its order matters: the checks that need a 2 KB disc
    buffer first, while there is string space.)
  * The plain 6128's version passed on the same 464 too (bank 0 of
    the Revaldinho card): hwtest's cells and lazy loading, (rose),
    (ed), ESC, (say), and COMPILE undefined, as it should be.
  * **String space is the tight resource** on the disc versions (5.3 KB
    at boot on the 512K): every library function's first use costs its
    symbols' names there for good. A file on M: is lent 512 bytes
    (`fl_lend_f`, for load, save and %open; the RAM disc uses 320), and
    **since 2026-11-18 a disc file nothing** on the 512K and under
    FutureOS (`XBUF`, variant.asm): its 2 KB is in the RAM disc's top
    unit (the loader picks it by the banks found, `xb_cfgs` ->
    `RD_XBCFG`), mapped at &4000 for each disc ROM call that uses it --
    `fwx` in resident.asm, the opens and CAS CATALOG `r_fiopen`,
    `r_foopen`, `r_catalog` (input &4000, output &4800, catalogue 4 KB at
    &5000). Mike's 6128 under FutureOS ran out for a load after hwtest
    and a few demos (MAME: 1440 bytes left; `(load "apfel")` works now).
    The RAM disc is 399 KB free (FutureOS 319: bank 7's block 2 too); the
    loader's buffer went to &9800 (the resident part outgrew &8000-&87FF
    with it), FutureOS's resident part to &A100. The ROMs and the plain
    6128 came out byte for byte the same (BUILD_ID=77). On Mike's 6128
    that made `(load "apfel")` work, but `(ed 'tree)` still ran out:
    the editor lends its 768-byte font copy and half of what is free
    (fe_reserve: about 2 KB needed). So the font went to XB_FONT (&6000
    in the same block; VID_FONTSIZE 0 with XBUF, r_vidinit/r_vidchar
    map the block -- the screen stays at &C000 in C4-C7), and
    MACH_BLOCKS is a quarter on the 512K and FutureOS (7.7 KB of
    strings, ~5500 cells; after hwtest and eight demos 3.9 KB left,
    was 1.4). Build 26078 passed on Mike's 6128 under FutureOS
    (2026-11-18: "works now"). Making far arrays is slow
    on the real machine (each byte through rd_putc and a bank switch:
    test 5's 390 KB took minutes); a native 256-byte fill would help.
  * **The RAM disc's errors give the file buffer back** (fl_release
    before lib_error: an error caught by %catch-errors left it lent, and
    the next open said "a file buffer is in use already"). fl_release
    checks V_BLKSAVE first: fe_release sets V_BLKHI from it blindly, and
    `(dir "m:")` lends nothing -- without the check, string space ended
    at 0 after the first M: error on a 464 (the suite caught it).
  * **rd_close (the 512K's and the TRS-80's RAM disc) failed a file
    whose length was a multiple of 256** -- an empty one too: nothing
    left to flush, `call nz,rd_flush` fell through with carry clear,
    "cannot write the file", the file dropped. The TRS-80's hwtest
    found it (its M: probe writes an empty file).
  * **The TRS-80's hwtest** (`mach/trs80/hwtest.lsp`, put on lisp-a and
    lisp-m3 by mkdisk.py with comments and indentation squeezed out --
    the Model I's disc had 4 granules left) writes only to M:: it
    copies and lazily loads HWTEST/LSP itself. A write error inside
    %catch-errors (a full disc) leaves the output file marked open until
    toplevel: every later open says "a file is open that way already".
    `(hwtest-big)` is past 256 KB, for the real card only.
  * **`load` is Lisp since lazy loading**, so `%load` is called through
    `eval`: called directly, the file's forms were evaluated in `load`'s
    lexical environment, every loaded defun closing over NAME and LAZY
    (the compiler refused them: "closes over variables").
  * MAME: `-ramsize 576K` on cpc464 (with the DDI-1) or cpc6128, the
    stock romsets; the harness types `RUN"LISP` at BASIC's EDIT
    (`LISP_EDIT2` in repl.lua), then lines at EDHOOK. `tools/cpc512/
    run.sh`, `test.sh`; `test/NAME.cpc512.out` where the output differs.
* **The plain 6128** (`mach/cpc6128/`, 2026-11-12; Mike: "a version that
  would run on a plain CPC 6128 ... leave out the compiler"): five images
  -- the core in block 7 at &C000 (C1), parts 0-2 in blocks 4-6 at &4000
  (C4-C6), part 3 in the main RAM's &4000 (C0). Its README has the table.
  * **The parts are assembled at LIB_ORG = &4000** (memmap.asm; the
    default, src/defs.asm, is &C000): `lib_addr` and `lib_dispatch` put
    back &4000's top bits. The core stays at &C000, so its `cp #C0`
    tests (a SUBR is at &C000 and up) hold. The CPC's and the TRS-80's
    images came out byte for byte the same (BUILD_ID=77, cmp).
  * The main RAM's &4000-&7FFF is hidden while a part in 4-6 runs, so
    the cells end at CELL_TOP (&4000; src/lisp.asm's layout) and block
    space starts at BLK_LO (&8000, MACH_BLOCKS): 2430 cells, 5 KB of
    strings. **Two files open at once need 4352 bytes free** (2 KB each,
    fl_lend's 256 margin): discstream's copy was 16 bytes short until
    the stack went to 3.25 KB (STACK_SIZE in memmap.asm; ~250 calls deep,
    4 KB gives ~350) and the resident part, without the RAM disc's
    routines (`variant.asm`: RESIDENT, RAMDISC), to &A2F0.
  * The directory is **an overlay by symlinks** on mach/cpc512: rasm
    looks for an include beside the including file first (before -I),
    and beside the *link*, so the shared files get this machine's
    memmap.asm and mmacros.asm. NBANKS and BANK_CFGS (the configuration
    of each bank, r_bank's table) moved to memmap.asm for it.
  * `mach/$MACH/novm`: tools/build.sh leaves out the VM ROM and its names
    in part 1 (`compile` is then "undefined function COMPILE", not a
    HDR_CODE cell with nothing to run it). `test/skip.cpc6128` lists the
    tests the variant's runner skips (`tools/cpc6128/test.sh`).
  * The RAM disc refuses (rd_ready: RD_NBANKS < 6) -- else `M:` would
    write over the code in blocks 4-6.
* **The TRS-80 Model 4** (`mach/trs80m4/`, branch `trs80m4`,
  2026-11-13; Mike: "native. yes 128 kb.", LS-DOS 6.3.1, a FreHD, Ian
  Mavric's Improved Grafyx): six images in "slots" 2-7, half a 32 KB
  bank each (OPREG &84 bits 4-6: &20 bank 1, &30 bank 2 at &8000; slot
  s is bank s/2-1, odd slots at &C000; a ROM number of 0 is none, so
  find_library starts at 2). Its README has the map. Lessons:
  * **Write OFLAG$ before OPREG** (FLAGS$+'O'-'A', from @FLAGS$): LS-DOS's
    drivers map the keyboard and screen in from it in an interrupt and
    put it back -- so the interrupts stay on. LS-DOS is called through
    the resident gate (RS_SVC) with its bank 0 in.
  * **Anything LS-DOS reads through a pointer must be below &8000**: the
    file name buffer was in the machine page (bank 2) and @FSPEC read
    bank 0 there -- "cannot open" (FNAMEBUF, memmap.asm).
  * **In map 0 the ROM covers &0000-&37FF**, the resident part too:
    `ld a,(RS_P84)` to switch back read the ROM (fp_p84 in the page).
    trs80gp's -m4 has the Model III ROM there (an "I" at &0125); a 4P
    has not: fp_probe says so at the start, floats fail with no carry.
  * **LS-DOS's cursor blinks while @KEY waits**, at its own position,
    and puts back what it saved -- a character of the Lisp's lost at
    the bottom-left, a "_" now and then. *DO's code 15 turns it off
    (m_init), 14 on again at (quit).
  * **Passed on Mike's real Model 4** (2026-11-13): from the FreHD,
    build 25495, Improved Grafyx: hwtest 8 yes, the editor, F1, the
    tunes on the speaker, `say` through Talker/80 (MIDI untried); and
    from his HxC (Lotharek's: settings live in the device, its menu is
    "SD card out, both buttons", a reset to its defaults "right button
    at power-on, 5 s" -- his changed bitrate gave "Data record not
    found"). His Model 4 has two real floppy drives and the HxC on the
    third drive select: he boots LS-DOS from a real drive, `SYSTEM
    (DRIVE=2,ENABLE)` makes the HxC :2 and :3, `LISP` (his FreHD images
    take :0-:3 when booted from the FreHD). His
    cards: the FreHD's at /media/mike/FREHD (`cpclisp4`), the HxC's at
    /media/mike/7C24-AC2B (`cpclisp4_JV3.hfe`, `cpclisp4.JV3`) -- look
    at an image's directory before replacing it: he may have saved there.
  * The heap is the lower 32 KB beside LS-DOS (every image must see
    it): ~1900 cells, 2.7 KB of strings. Doubling it would mean the
    code in the lower half (OPREG bit 6) and the heap in the upper.
  * The hi-res board (`hires.asm`, trs80gp's default): ports &80 X byte,
    &81 Y, &82 data (bit 7 left), &83 options (bit 0 on, 2-3 count
    down, 4-7 *don't* count after read/write), &8E=1 text over
    graphics on the Tandy board. **Bit 1 of &83 is the Tandy's waits
    but the Grafyx's "no text"**: with it set, Mike's Improved Grafyx
    showed a black screen from m_init on (2026-11-13) -- it is 0 now.
    trs80gp `-gg`/`-gc` emulate the Grafyx (xtrs's grafyx_write_mode
    has the bits), `-is` screenshots what is shown (`-it` is only the
    text RAM); run.sh `M4HIRES=-gg`. g_cell must keep DE: the fill reuses it (columns past 255
    came back /8 -- the fill ran along row 119 for ever).
  * **`disc` drew only even y rows** (di_rows, `bit 0,l`): on the
    Model 4 every sixth pixel row stayed dark -- `(shapes)` striped. A
    row is drawn once at its lowest y there (`M_NEXTY` of y-1 = y), the
    XOR still clean; found by a screenshot, then the hi-res dump (-ig).
  * **fill-box stepped 2 y units** (a CPC pixel row): on the Model 4 a
    row is 5/3, and every fifth row was left out (APFEL's cells were
    striped). `M_NEXTY` (the Model 4's only: mkjumps.py's per-directory
    extra, so the Model I/III's numbers stay) gives the next y on
    another row; lib/gfx.asm uses it `ifdef M_NEXTY` -- every other
    machine's ROMs byte for byte the same (BUILD_ID=77).
  * `examples/apfel.lsp`, the Apfelmaennchen (Mike, 2026-11-13), is on
    every disc (2026-11-14, Mike: "put apfel on all disk images we
    make"): on the Model I's squeezed (mkdisk.py's `squeeze`, as
    HWTEST), in the two granules of LDOS's KI/DVR, left out -- nothing
    loads it, there is no CONFIG/SYS; a second disc would mean swapping
    the system disc away. Fixnums times 64 (no floats: slow,
    and string space), coarse to fine with `test` reading the parent's
    colour. Lighting every other escape band flooded the picture (the
    bands near the set are wider than a cell); the set alone is it.
    Compiled on a 464: 33088 frames. A test of it in Python first
    (the same integer arithmetic) saved rounds in the emulators.
  * trs80gp's `-m4` is "2 wait states per instruction": some 2.77 M
    T-states a second, measured; the speaker's delays are tuned to it.
  * trs80gp input: `-id N` waits N frames, `-ik 6 4` holds BREAK (row 6
    bit 2), `-ik 6 0` lets go: run.sh plays the tests' `!esc`/`!type`.
    **`-ik`'s mask is hex** (`-ik 5 10` is the comma, row 5 bit 4).
    Measured under LS-DOS: CTRL @ is 0, CTRL and a digit the digit,
    CLEAR and a key the key, SHIFT @ a backquote at @KEY -- no brackets
    from CTRL (Mike tried CTRL , for `[`: a replacement ROM's, not
    LS-DOS's); SHIFT down-arrow composes them, as on the Model I/III.
    F1 (COPY) is "done" in the function editor -- Mike, 2026-11-13.
    `-ig` dumps the hi-res memory (128 bytes a row).
  * The suite: `tools/trs80m4/test.sh` (3 at a time, a disc copy each);
    build elsewhere meanwhile (`OUT=build/trs80m4-dev`,
    `TRS80M4_BUILD=...`): each test copies the disc as it starts.
  * **The FreHD** (Mike uses it and a Gotek): the build makes
    `lisp-m4.hdv` (`tools/trs80m4/mkhdv.py`) from a clean LS-DOS 6.3.1
    hard disc (`ls631-frehd.hdv.gz`, made with `--base` from the image on
    Mike's card: only LS-DOS's own files, the rest zeroed -- his card's
    images hold his and others' programs: never publish them). The
    FreHD's boot menu lists every file on the card's root with the
    xtrs/Reed header (56 CB) and byte 8 bit 0 set; its LS-DOS uses the
    Radio Shack driver (RSHARD6: the FreHD answers as that controller).
    **The geometry is not the header's**: 256 sectors a cylinder in the
    file, but LS-DOS uses the first 32 -- 8 granules of 4 sectors (from
    DIR/SYS, which fills its cylinder). Reading granule g at g*32 found
    zeros, and a wipe by that zeroed real files. **Cylinder 0 is the
    boot's**: sectors 4-13 hold boot code the GAT does not mark (zeroing
    them stopped the boot after the logo). trs80gp: `-frehd_dir DIR
    -frehd_patch -frehd_menu` boots its own FreHD menu; wait for "==>"
    (`-iw`), then ENTER -- a fixed `-id` lost the key. `M4DISC=hdv`
    run.sh/test.sh. Mike's card mounts at /media/mike/FREHD.
* **Dropping library functions** (2026-11-12, Mike asked how programs
  could use more memory): when `cons` finds no cell after a GC it calls
  `lnum` +15, `ln_short` (`lib/short.asm`, part 1). Pass 0 hides every
  closure on a LIBDEFS symbol whose name is an autoload in a part's
  table (pointer + 1: odd, a fixnum to the GC), a second GC runs, pass 1
  puts back the ones still held (their cell's car is not FREEMARK) and
  marks the freed ones 1, pass 2 gives those a HDR_AUTOLOAD stub
  (`ls_probe` finds the text again). Boot forms' functions, macros,
  compiled code and the user's own definitions (`mark_def`, also from
  `setf` of `symbol-function` now) are never touched. Its scratch is
  V_PEEKROM (saved) and the stack: LIBSCR+254/255 are SO_PTYPE/SO_DIR.
  `random` moved to part 1 (`lf_random`, float.asm) to make room in the
  core; a part's error with a core message goes through `CORE error`, not
  `lib_error` (it reads the message from its own ROM: `(random 0)` reset
  the machine).
* **Lazy loading** (2026-11-12, the same request): `(load name :lazy t)`
  (`lib/lazy.lsp`, part 1's first Lisp text; `load` is Lisp now, the
  native is `%LOAD`). The file is read through once: a defun becomes a
  stub closure `(lambda (&rest args) (%lazy-call name args))`, kept in
  the plist as `%LAZY` = (stub file . position); other forms are
  evaluated after the reading. The first call reads the defun from its
  position and marks the symbol the library's (`%libdef`), so `save`
  leaves it out and the dropper takes it back to the stub (`ls_lazy`
  finds %LAZY by name in the plist). The core's reader counts what it
  takes from the input file in V_FPOS (fl_in_open zeroes it; a pushed-
  back character, V_PEEK or SO_FPEEK, is not counted): `%file-pos`,
  `%file-skip` (lib/lazy.asm) and CL's `file-position` (forward only).
  A first call while an input file is open is an error (one input file).
  test/disclazy.lsp.
* **Far arrays** (2026-11-12, the same request; Mike's expansions):
  `make-far-array`, `far-array`, `far-ref` (setf: the SETF property, a
  boot form), `far-length`. A far array is a file NAME.FAR on M: --
  "F", the element type (0 T: the object's word, fixnums, characters, T,
  NIL; 1 (unsigned-byte 8); 2 character), the elements -- made through
  the RAM disc's output file (`%far-fill`, which stops at the first byte
  that cannot be written) and read and written in place. Natives in part
  1 (`lib/farray.asm`), the Lisp in part 3 (`lib/farray.lsp`: part 1 was
  full). `#S(FAR-ARRAY name entry type)`: the directory entry is read
  again at every access (files move down when one before them is
  deleted) and searched for by name if it changed. Each machine's
  `mach/$MACH/far.asm` (included by part 1) has its directory's layout
  and `fa_xfer` -- the CPC ROM's 64 KB format by the gate array (one LDIR
  per bank: per byte it was 20% slower), the 512K's and the TRS-80's
  copies of their `rd_xfer` through RS_XFER (keep them in step);
  cpc6128 links the 512K's and refuses (RAMDISC 0). `make-far-array`
  checks the result's length: a full M: drops the file (512K, TRS-80) or
  truncates it (the ROM's). Part 1 code must not call the core for
  trivia in a hot path: is_typed/vec_data/str_data inline in `fa_get`
  took a far-ref from 3.7 to 2.9 ms (aref 1.2). test/discfar.lsp.
  **M: past X-MEM page 16 reset the TRS-80 into LDOS** -- in trs80gp
  and on the real Model III alike (2026-11-12): with 16 page numbers
  (the card's 32 KB/SuperMem mode, Mike thinks his switch is there; or
  256 KB of SRAM; trs80gp's emulation) pages 16-31 are 0-15 again and
  page 17 is the Lisp's own RAM. `rd_pages` (rdisc80.asm) probes once
  -- page 25 against page 9 -- and keeps the RAM disc to pages 9-15
  (112 KB) then. **Passed on the real Model III in 16 KB mode**
  (2026-11-12: hwtest's 8 and hwtest-big; Mike's switch had been at 32
  KB pages); build 977, with rd_pages, again: hwtest 8, hwtest2 2,
  367K free. The TRS-80 discs are in `discs/` too. TRS-80 far-refs are
  slow too (100 setf in 3.7 s, not looked into). Don't probe trs80gp's
  options by running it by hand: it pops up windows on Mike's screen.
* **FutureOS** (2026-11-16, asked by TFM, its author; Mike: disc
  based, "future os takes all the roms"): planned as a disc version
  like mach/cpc512 -- the images in E-RAM, a machine layer on
  FutureOS's API (fast text output, files loaded into and saved from
  E-RAM, its memory manager); our own keyboard scan, graphics, sound;
  floats open (the lower ROM's maths in place, or a package of our
  own). FutureOS needs &A000-&BFFF; its ROMs sit at 10-13 (the 464's
  ROM walk sees 0-7). Mike's hardware: the X-MEM (512 KB RAM, 512 KB
  flash: FutureOS's ROMs), the card's drive, a DDI-3, the M4. System .8,
  its installers, ROMs and API docs: ~/claude/cpc/futureos (not ours:
  never commit them).
  Installed on the X-MEM 2026-11-16 (from the card's drive, German
  installer 2026-11-15): with the X-MEM's own RAM, "the famous C3 bug"
  (no cursor) -- FutureOS needs a RAM expansion that does configuration
  C3 as the 6128 does (on a 464: Revaldinho's card). Only one RAM
  expansion at a time. Our 512K images use C1 and C4-C7, not C3.
* **CPC Lisp under FutureOS** (`mach/futureos`, 2026-11-17; Mike's goal:
  FutureOS in the card's slots, Lisp started from its desktop, from a
  Vortex disc): a **firmware island**. LISP.64K (loaded at &8000, started
  at &9000) puts FutureOS's RAM (&A000-&BFFF, &0000-&00FF) aside in bank
  7's block 3, starts the firmware through the 464 lower ROM's MC START
  PROGRAM body (&060E: no ROM walk, no BASIC), and runs the 512K
  version's loader, which starts only ROM 7 (KL INIT BACK: FutureOS's
  four ROMs as background ROMs left the resident part no room, "Too many
  ROMs") and loads the images through the disc ROM -- AMSDOS, Parados,
  VDOS. `(reset)` restores FutureOS's RAM, colours (ROM B &FE0B) and
  screen start and jumps to TUR_D. The rest links to mach/cpc512, with
  `ifdef FUTUREOS` there (the 512K builds byte for byte the same,
  BUILD_ID=77): bank 3 is skipped (Revaldinho's configuration 8 makes it
  the base RAM's shadow) in BANK_CFGS, the loader's map_bank and
  RS_XFER; the RAM disc gives up its top unit (bank 7's block 3) and,
  since 2026-11-18, the one below for the disc files' buffers: 320
  KB, so its own hwtest.lsp sizes check 5 at 50000. MAME
  (`tools/futureos/run.sh`, FutureOS's ROMs renumbered 1-4 in
  ~/claude/cpc/futureos/mame-1234): hwtest 7 yes, no bank-3
  configuration written, the desktop reads drive A after (reset). The
  disc for the card: cpclispfos-vortex.dsk (`tools/futureos/
  vortexdisk.py`: EXM 3 extents as TFM's own Vortex discs have them --
  lambdaspeak4's mkvortex.py takes 16 KB files only). Lessons: a stub
  that maps blocks at &4000 must not run from &4000-&7FFF; RS_XFER's
  carry is its direction (keep it across a bank translation); the
  resident part had 60 bytes left (the way back lives in the save
  block). **VDOS 2.0 assumes BASIC's RAM** (the card session): its
  catalogue fills 4 KB (the ROM Lisp's (dir) crashed under it,
  2026-11-13) -- under FutureOS CAS CATALOG's trampoline is r_catalog
  (mkfw.py's OWN), with 4 KB in the save block, and (dir) lends nothing;
  and it zeroes &AC01, a ticker waiting for BASIC's &C9 there before it
  patches &AC01-&AC06 and &BF00 (Lisp's line buffer: typed text only).
  mach/futureos/README.md has the steps on the 464. On Mike's 464
  (2026-11-17): **LISP.64K needs the 1.0 lower ROM** (it checks the
  bytes at &060E; the 1.1/6128 ROM has that body at &061F, the 664's at
  &0609 -- not done yet: under 1.1 X just stays on the desktop), and
  **VDOS 2.0 takes &052E bytes of workspace** (AMSDOS &0500): "Too many
  ROMs" at &A6F0, so FutureOS's resident part is &A120-&A6AF (&A100
  since 2026-11-18)
  (RESIDENT_END in its variant.asm, `ifndef` in jumps.asm). MAME never
  ran VDOS (no Vortex controller); its ROM: ~/claude/cpc/roms/CPC SYSTEM
  ROMS/Vortex20.zip, the card's port patch lambdaspeak4's vdos_fbf6.py.
  **Passed on the 464** the same evening: 1.0 firmware, `|DDI1,4` (the
  card's drive at &FB7E, Parados ROM 7), cpclispfos.dsk on drive A,
  hwtest 7 yes, `(reset)` back to the desktop. FutureOS hung loading
  from drive E (the Vortex disc) in ROM B's seek loop -- the card
  session's to chase. **FutureOS's screen is 64 x 256** (CRTC R1 &20, R2
  &2A, R6 &20, R7 &22; logged in MAME with an I/O tap on &BCxx/&BDxx):
  text and (rose) came out jumbled until LISP.64K set the firmware's
  (&28 &2E &19 &1E) and fosback FutureOS's again (its slot grew to 192
  bytes: FOS_BACK_LEN) -- checked on the 464: text, (rose), the
  desktop after (reset). A PC upload into the card's drive lives in
  PSRAM only: USB unplugged with the CPC off wipes it, and the card
  puts back its last flash disc (cfg.active). The card session can read the card's state
  while the CPC hangs (the CPU's ROM and address, the FDC's commands):
  ask it before Mike resets. **The 664 and 6128**: LISP.64K finds MC
  START PROGRAM's body at &060E (464), &061F (6128, and a 464 with 1.1)
  or &0609 (664) by its bytes; `tools/futureos/run.sh -m 6128` passed
  (hwtest 7 yes, (reset)). TFM tests the 6128 version. **Passed on
  Mike's 6128** (build 4236, discs/cpclispfos.dsk): 7 yes, (rose), the
  demos, (reset) back to the desktop; Revaldinho's card in configuration 0, the card's 6128 firmware
  serving FutureOS (lambdaspeak4 f008560), the disc on the Gotek as
  drive A; LISP.64K also loads from the card's drive E and runs (the
  images still from A, through AMSDOS). One earlier load from E went
  back to the desktop quietly and is not understood; reloading the
  drive fixed it (it had also lost its disc to a power cut, USB out
  with the 6128 off).
  Mike's Gotek stick mounts at /media/mike/D831-1ECE (FlashFloppy,
  alphabetical). **Copy Lisp discs into its `LSAI/` folder** (Mike,
  2026-11-18), where his CPCLISPFOS.dsk is: on 2026-11-18 a new copy at
  the root left the Gotek serving the old one from LSAI/ -- the new
  LISP.64K from E with the old images from A crashed into BASIC after
  LISP5.IMG (the resident part had moved from &A120 to &A100). Check
  every copy of a disc on the stick (md5) before he tests.
* **The images through FutureOS** (2026-11-19, the first step of TFM's
  request -- FutureOS's own loading, files and text output; Mike: "using
  its own disc routines, fast output"): LISP.64K's stub calls LADE_N
  (ROM C &FD5C, a file by name from a medium, whose directory must have
  been read -- tagging LISP.64K did that) for each image, with the medium
  LISP.64K came from (REG_PC+1, &B8DB, set by FutureOS's LADEN), load
  type 2 into the main RAM at &4000 (the AMSDOS header goes to &BC00),
  then an LDIR into the bank's block 3 at &C000 (C1 + 8 x bank).
  `fos_loaded` tells the loader to skip its CAS loading; if any image
  fails, all come through AMSDOS from A as before. LISP.64K's first 4 KB
  waits in the save block meanwhile (FOS_KEEP: a load may write past the
  file a sector at a time), and the motors go off after (&FA7E: nothing
  stops them once FutureOS is off). TFM's label file (#EQU-API.ENG) is
  not here: the variables were read from LADE_N's code -- REG08_4 &B8E0,
  REG16_3 &B8EA, REG08_1 &B8DD, TURBO_A &B858 (8 bytes a medium: +0 bit 0
  its directory read, +1 the E-RAM block it is buffered in, +2 its page
  there, +3 its pages), &B96D = &FF when no directory was read. Drive A's
  directory is buffered in &FE at &7800 (bank 7's block 2, the XBUF
  block: free again once Lisp runs). MAME: tools/futureos/run.sh tags
  LISP.64K with the cursor keys (3 down, 4 right, 4 down from where the
  pointer starts: the third file) and COPY, then X -- FutureOS's own
  loading of LISP.64K is tested now; `FOS_DIR=0` the old RAM start and
  the AMSDOS fallback. repl.lua has `!dump N LO-HI`. For the next step:
  SICHRE (save) writes &8000-&9FFF and &B000-&BFFF and saves whole KB.
* **CPC Lisp on FutureOS itself** (`mach/fos`, 2026-11-19; Mike chose
  "native" over the island for TFM's request): no firmware -- FutureOS
  stays resident with its RAM (&A000-&BFFF), Lisp's fixed area and
  resident part move to &9000-&9FFF, and a seventh image, the machine
  page (`page.asm`, bank 7's block 3), has a routine of the firmware's
  contract for each of the 82 names (`tools/fos/mkfw.py`: trampolines
  `call fwp : dw &C000+3k`). Text through FutureOS's PR_2 (ROM A &C9BD:
  C_POS &B848, the glyph from &3800 -- the lower ROM in, the interrupts
  off), our own IM 1 interrupt (300 Hz tick, keyboard matrix, the
  firmware's three translation tables from the 464's ROM at &1D69),
  floats from the lower ROM at real addresses (its jumpblock table, found
  by the copy code "00 BB 01 CF n"; FutureOS has no floats), the maths'
  RAM swapped (a restore would lose FP_ANGLE). Phase 1 runs in MAME on
  the 464 and 6128, and **passed on Mike's 6128** (build 30098, from the
  card's drive E: "all works, and much snappier"); files (phase 2),
  graphics and sound (3) to come. **All four phases passed on Mike's
  6128** (2026-11-19, from the card's drive E and the Gotek's A; this
  session uploaded the drive, with the card session's OK): hwtest 7 yes, rose, tune, say, save/load on E (the
  card's Vortex drive's first FutureOS writes) and on A, cd, dir,
  (reset), hwtest2. **And on Mike's 464** (2026-11-20, build 9475,
  1.0 ROM, Revaldinho config 8, the card's drive at &FB7E as FutureOS's
  A, loaded with dskloader, CPC off): hwtest 7 yes, rose, say, three
  starts with (reset) between, hwtest2. Mike's Gotek shows no access activity -- he thought
  A was never read; it was. **`(save)` with no names after hwtest wrote
  `'#S(FAR-ARRAY ...)`** (hwtest's *HW-A*), and the reader had no `#S`:
  "syntax error" at load, on every machine -- `read_hash` reads `#S(`
  as `#(` and puts HDR_STRUCT on the vector (24 bytes of the core;
  test/discstruct). Before suspecting the card's drive, read it back
  (`dskloader.py --get 0`, `amsdosdisk.py`): the file was perfect.
  **"The third start fails" was the card** (2026-11-19 evening, Mike's
  6128: LISP.64K from E, `(reset)` between, "unexpected end of text" --
  library text gone bad; a power cycle cleared it). The card's status
  FIFO stood empty for ~100 ns when the drive's status changed; a
  FutureOS read in that gap got &00, and ROM B's sector loop (&FEF0,
  `jp (hl)`) went to &FE00 -> &EF7F, giving the sector up -- while
  LADE_N still said loaded (A = &FF), so an image came in short. Fixed
  in lambdaspeak4 40b0fc3 (main, 2026-11-20): three starts with
  `(reset)` between passed, 1.27 MB read from E, nothing starved. MAME's
  FDC never answers &00 inside a sector, so six clean starts there said
  nothing. LADE_N's &FF is not enough: since 2026-11-20 (Mike: "yes
  please") the stub sums each image's 16-bit words in LORAM against
  `lr_sums` (post-build.sh writes `imgsum.inc` from the images) and says
  "LISPn.IMG came in damaged" on the desktop (lr_bad; ~0.1 s an image;
  MAME: a flipped byte in LISP3.IMG caught on the 464 and the 6128).
  FutureOS's &A000-&BFFF differs
  between starts only at &BA5B (ROM D &F019, at every RUN: it spoils
  OK_ATE, the OK icon's checksum -- harmless). MAME's restart after
  `(reset)` (TUR_E keeps A tagged): `!press 61 300` (D), then down x3,
  right x4, down x4, COPY, X as in tools/fos/run.sh; a second drive:
  `-upd765:1 3ssdd -flop2 b.dsk`, SPACE B on the desktop.
  Lessons: the cursor routines must keep every register (cur_hide ate
  TXT OUTPUT's character: every character came out as 0); a global
  label between a routine and its `.local` moves the local's scope;
  rasm takes no local labels starting with a digit. Its README has the
  rest. **Phase 2, files through FutureOS** (2026-11-19, MAME 464 and
  6128: load, lazy, save, compile-file, streams both ways, delete-file,
  dir): LADE_N into the expansion to read; TEISI (+ EWEG at the open,
  SIDIR after) to write, from FutureOS's short-time buffers. What it
  took: Lisp's blocks marked &11 in XRAM (FESB makes every free block a
  short-time buffer, &09, and TEISI scribbled into ours -- the return
  went astray), the output in the first free blocks (bank 0's 0-2),
  &0000-&3FFF kept aside for TEISI (it writes there), the "directory
  changed" bits cleared for the call (it sorts a changed directory in
  the first free block: the file went wrong past 11 KB -- that one was
  in fact our own block count, clobbered by f_vortex's HL), IM 1 and
  &0038 put back after every FutureOS call (TEISI left IM 2: PC ran
  wild), FutureOS's own stack for its calls. Variables found in ROM C:
  &B8C4 blocks, &BBCC/&BBCD the last extent's RC and S1 (G_BLK), REG16_8
  &B8F4 the name, REG08_1 &B8DD the drive. repl.lua prints PC and SP
  on a timeout. **Phase 3** (2026-11-19, MAME): graphics in the page
  (plot, Bresenham lines, rows a byte at a time through r_span -- 15
  discs in 1257 ticks against the firmware's 1619; slanted lines twice
  its time), text in modes 0/1 by our renderer (mode 2's by PR_2), the
  sixteen inks; sound (three queues of four, amplitude envelopes, the AY
  from the page's snd_tick, 100 Hz, the interrupt mapping the page in;
  `LISP_AYLOG` logs the AY's writes). Pitfalls that cost a round each:
  ADD HL sets no Z or S (the line never ended: use OR A : ADC HL); CP
  then RET NZ returns with carry set when A was lower (every save
  "succeeded"); a helper that loads HL clobbers a count kept there (the
  file's blocks came out 11); a comment line holding "label:" fools a
  count of labels. **Phase 4** (2026-11-19, MAME 464 and 6128): M: and
  far arrays -- the 512K's ramdisc.asm and far.asm, in blocks 0-2 of
  banks 1, 2, 4, 5 where XRAM says free (&01/&09): LISP.64K lists their
  configurations in rs_units, marks them &11, and RD_NBANKS is their
  count; RS_XFER takes a unit, not a configuration (`ifdef FOSN` skips
  rd_cfg/fa_cfg: part 0 gained 47 bytes; the 512K's images byte for byte
  the same, BUILD_ID=77). 191 KB; M: outlasts (reset) and LISP.64K
  again (hwtest2). The resident part's room came from moving kb_scan
  into the page (p_tick, the interrupt's every third tick: the sound,
  the keys every other time); ~110 bytes left. **RAMCHAR (&B847) is
  FutureOS's ROM byte for its own text**: r_fos writes ours (lower ROM
  out) there for each call, and after a save and `(reset)` the desktop's
  dialogs read their glyphs from the RAM at &3800 -- Lisp's cells --
  garbled (since phase 2); `(reset)` puts it back (rs_ramchar) and
  FutureOS's RAM copy of the font too. The island puts &A000-&BFFF back
  whole: it never had this. `mach/fos/hwtest.lsp` (32000-element far
  arrays for check 5) is the native disc's. A wait loop of `pgrep -f
  NAME` matches its own shell's command line: start runs with `&` and
  `wait`. **The desktop** (2026-11-19, Mike: "does it run in a future os
  window?"): TFM's guides (~/claude/cpc/futureos/progman) -- no
  windows; icons above, the file window below; a program that keeps the
  icons returns with KLICK, a full-screen one (Lisp) with TUR_D/TUR_E.
  `(reset)` uses **TUR_E** now (drives stay tagged, directories read;
  LISP.64K comes back untagged: D, tag, X), Lisp's text **FutureOS's
  colours** (LISP.64K reads ROM B's &FE0B, p_init sets border, inks 0, 1),
  and **`(dir "e:")`, `(cd "e:")`** (Mike: "as long as dir works on any
  drive"; then on every port, below): `cd` writes RS_DRIVE = RS_RD+14,
  a fixed address the library sees (RS_START, +15, LISP.64K's drive).
  Desktop keys in MAME: SPACE then a letter selects a drive and reads it;
  A alone is RETAG, B alone moves the pointer (bypass); a second drive
  is best added after a `(reset)` (`-upd765:1 3ssdd -flop2` on the
  6128). A one-argument native gets the value in HL, not a pointer to
  it. **The sound, finished** (tone envelopes, rendezvous, hold): checked
  against the 464's firmware by AY logs with times (`LISP_AYTIME=1`:
  run the same file on the ROM version and here, reduce each to channel
  timelines -- the stamps jitter by 1/100 s, the 300 Hz ticks being
  300.48 Hz). The firmware takes an envelope's first step as
  the sound starts, doubles the volume when there is no amplitude
  envelope (8 is silent), and starts rendezvous partners in one tick
  (snd_new keeps a partner started this tick from stepping twice). The
  page's envelope state is per channel in IX blocks (snd_tick saves IX:
  the interrupt does not). **`(dir)` re-reads**: GET_DIR (ROM D &FE7C,
  r_fosd, fos_low) re-reads every tagged drive's directory, the listed
  one tagged first -- a swapped disc is seen, an unread drive readable;
  skipped while an output file is open (it takes a free block for the
  low 16 KB: bank 0's, the output's). It repacks all directories in
  block &FE (FutureOS marks no DIR block in XRAM): never read one drive
  alone with the others untagged. repl.lua's `!disc N K file` changes
  MAME's flopK.
  **A real 3" drive** (2026-12-16, Mike's 464, a real DDI-1 as A, the
  card's drive on &FBF6 as E, nothing at ROM 7 -- board A): 1.3.1 read
  files but died at hwtest's first write in FutureOS's own "Diskfehler"
  box (St0 &4x; the rest off Lisp's 80-column screen). Now (after the
  build, not in a release yet): the motor on with a second's spin-up
  and a 5 s run-on (`f_motor`, `f_keep`, `p_tick`); drives A-D stepped
  at 12 ms, not FutureOS's &B0 (10 ms: its SPECIFY bytes at &BA50, put
  back by `p_fini` at `(reset)`); FutureOS's disc-error vector &BB9C
  (after nine immediate tries, ROM B &E6C0) pointed at `fos_derr` for
  each `r_fos` call -- "Drive A: disc error, track T sector &S (ST0 ST1
  ST2)", Lisp goes on; write protection asked first (`f_wprot`:
  FutureOS's own check goes to its desktop); and `(dir)` skips GET_DIR
  when the tagged drives need more than one 16 KB block (`f_dirfit`).
  **"undefined function LOAD" after a `(dir)`** was GET_DIR putting the
  directories in bank 3's block 3 (&DF; `(peek #xB859)` = 223 on Mike's
  464): it frees &FE, keeps &0000-&3FFF in the first free block from the
  top (&FE again, ROM C &CFD5), then takes the next one down -- below
  all of Lisp's, bank 3, which on Revaldinho's card in configuration 8
  is the base RAM's shadow (MAME's 576K has a real bank 3: it passed).
  Now f_reread lends GET_DIR Lisp's low block (`rs_lowbc`, &FC, r_fos's
  keeping place for TEISI) -- the directories go there and Lisp takes
  &FE (they swap once); p_init and p_fini keep the marks right across
  `(reset)`; LISP.64K marks bank 3 Lisp's while it runs. Passed on
  Mike's 464: `(dir)` first, hwtest 7 yes, (252 3 17) from the peeks.
  Before that fix, with A and the Gotek B read and Lisp from B, `(load
  "hwtest")` crashed (no ESC; the card saw Lisp running): not retried. The
  card's console ('d', 'n') tells Lisp from FutureOS while the CPC
  hangs: ROM selects stand still in Lisp. MAME: a read-only .dsk is a
  write-protected disc; a sector's ID changed in the .dsk is a disc
  error; `tools/fos/run.sh` with REPL_LUA taps for &FA7E and &FB7F
  logs motor and FDC commands with times. **No text cursor from phase 3
  to 2026-12-16** (Mike's 464): `cell_addr` (the hardware scroll) left
  DE = the scroll offset, and `draw_it` kept the cursor's inverse flag
  in E; the copy cursor was inverted only at offsets ending in 0. And
  kb_queue read SHIFT/CTRL from kb_mat's row 2 before that scan's row 2
  was copied in: SHIFT pressed with a cursor key in one scan was lost.
  Seen by screenshots against the ROM version's (`run.sh -s`, the same
  keys: `!press 21+0`, COPY 9) and a read tap on r_glyph logging B.
  Both fixes passed on Mike's 464 with 1.3.2.
* **`cd` and `(dir "b:")` on every disc port** (2026-11-19, Mike: "did
  you update all ports consistently?"): `(cd "b:")` -> T/NIL, `(cd)` ->
  "A:" (TRS-80: NIL until one is chosen: LDOS searches every drive),
  `(cd nil)` the start's again. `dir` is Lisp now (lisp.lsp: `(cd d)`,
  the native `%dir`, `(cd old)` in an unwind-protect; part 2 paid ~220
  bytes, part 0 gained ~20). `cd` is each machine's: `mach/$MACH/
  drive.asm`, which part 1 includes -- CPC: `mach/cpc/cd.asm`, the disc
  ROM's `|DRIVE` (a template copied to TOKBUF+80 for KL FIND COMMAND /
  KL FAR PCHL; **AMSDOS returns A = the drive's number, or an error with
  bit 7 set, &90 "Bad command"** -- carry and Z say nothing), V_DRIVE (a
  new core variable, cleared at start) remembers it; it is in part 0 on
  the ROMs (natives.asm includes cd.asm: part 1 had no room) and part 1
  elsewhere. TRS-80: M_DRIVE (a new machine call, mkjumps.py), the
  page's `f_ddrv` used by f_spec and FILE_CAT. FutureOS itself:
  RS_DRIVE. MAME: the 6128 takes a second drive (`-upd765:1 3ssdd
  -flop2`), the DDI-1 has one (AMSDOS there says "Bad command" for B
  first, then asks for the disc); a 6128 `(cd "b:")` with no disc gets
  AMSDOS's Retry/Ignore/Cancel, as `|B` does. Parados and VDOS's
  `|DRIVE` are untried.
* **The ZX Spectrum +2A** (`mach/spectrum/`, branch `spectrum`,
  2026-11-21; Mike: "start with the plus 2 then"; his is a +2A/B: the
  +3's design, &1FFD, the +3 ROMs; with a DivMMC). Its README has the
  user's side and the map. Mike can't test it for a while (not on his
  bench): work in ZEsarUX alone, ask for the real machine when it all
  passes. **Passed on Mike's +2A** (2026-11-21, build 362;
  `discs/spectrum/` is 1.1's build 1100, the same but for the version and
  `(demo)`): his DivMMC has esxDOS 0.8.5; the files in a
  folder LISP on its card, NMI, LISP.TAP, ENTER; `(hwtest)` 10 yes,
  the keys, `(tune)`, `(rose)`. His card reader drops off USB now and
  then (the kernel log's "USB disconnect"): check the copy after a
  remount. Design: the six images in banks 0, 1, 3, 4, 6, 7 (SYS_BANK's 0-5);
  the machine layer in **the DivMMC's RAM**, pages 14 (A: screen, keys,
  graphics, sound, the tick) and 15 (B: files, floats, RAM disc), mapped at
  &2000 with CONMEM (port &E3) only while a routine runs -- the jumpblock's
  `mfar` (resident.asm) maps, calls and puts back what was there (RS_E3, the
  port's copy: write it before the port), reentrant, so page B reaches page
  A through the jumpblock; a routine's MTAB word has bit 15 set for page B
  (`m_x equ b_x+#8000` in pageb.asm). Main RAM: the screen, 48 BASIC's
  variables (the calculator's), IM 2's table and the resident part at
  &5D00, then the Lisp's: ~1800 cells. Lessons:
  * **esxDOS's RST 8 sets port &E3 itself** (its page 0 at the call, its
    own idea after): RS_ESX writes 0 first, puts RS_E3 back after, with
    the interrupts off (our IM 2 handler maps page A, which would pull
    esxDOS's RAM away). Its pointers are in IX for a program (HL only in
    a dot command); names and data must be in main RAM (the file's buffer:
    FILE_BUFSIZE 288). esxDOS uses DivMMC pages 0-4 (its ROM's `out (&E3)`).
  * **No code at &3D00-&3DFF in a machine page**: an opcode fetch there
    sets the DivMMC's automap (its TR-DOS trap), which stays after CONMEM
    goes. Data lives there (the shadow, the paste buffer).
  * IM 2, not IM 1: &0038 would map the DivMMC in (and with CONMEM on it
    is the EEPROM's code). The table is 257 bytes of &5E at &5D00; the
    handler at &5E5E. The ROM's calculator runs with CONMEM off (RS_CALC:
    IY = &5C3A, ERR_SP set so a BASIC error comes back as no carry).
  * **48 BASIC's division truncates** (79 / 10 low: 7.9 - 7 printed
    0.899999999): + - * / are our own, rounded (`fparith.asm`), and
    float.out passes as the CPC's; the functions stay the ROM's (they
    match the CPC's to the last digit).
  * The CPC harness types every line with **a leading space** (read-line
    sees " hello"): the paste does too, and PA_REC = 2 leaves it out of
    the transcript; a line is recorded at its first key, before the
    editor's beep (reader's `)^G`). 40 columns like the CPC's mode 1,
    not 42: pp and the copy cursor's wrap then match.
  * The firmware **doubles the volume without an envelope and keeps four
    bits** (12 is 8, 8 is silent: mach/fos found it in AY logs).
  * rasm: `fail` and `print` are directives -- a label so named fails
    ("STOP assembling requested").
  * **ZEsarUX**: ZRCP's prompt is "command> " or "command@cpu-step> ";
    with `--vo null` save-screen is black (zx.py draws the screen's
    memory); the debug port's register 1 prints controls as "?" (the byte
    file, register 6, is raw: the transcript); a breakpoint with an action
    (`write`, `prints`) does not stop; `--emulatorspeed 1000` runs ~10x;
    its tape traps load LISP.TAP with the DivMMC's paging on (not without:
    "press PLAY"); `send-keys-ascii 100 13` is ENTER on the +2A menu's
    Loader; its AY writes are logged with breakpoints on OUTFIRED and PWA
    (&FFFD, &BFFD); `(quit)` ends it (register 3). It writes
    zesarux_index_menu.idx into its working folder: never run it from the
    repo's root. Run it only by its full path or tools/spectrum (the
    allow rules: no `cd ... &&` in front).
  * **The real esxDOS** (2026-11-21): `zx.py -M card.mmc -B steps` runs
    esxDOS 0.8.5 itself (`tools/spectrum/mkmmc.py` makes a FAT16 card;
    its SYS/BIN/TMP in ~/claude/spectrum/esxdos/card, from esxdos.org:
    not ours) -- `tools/spectrum/esxtest.sh`. ZEsarUX's handler serves
    RST 8 in no time; the real one runs. What it showed: esxDOS starts
    a +2A in **48 BASIC with the paging free and &1FFD's bit 2 set**
    (the loader's old test took that for a 128); the NMI browser's ENTER
    on a TAP loads it (cursor keys or 6/7, each key let go: at ten times
    the speed a key held 60 ms repeats), from a folder too (it becomes
    the current one, and the browser opens there after a reset); esxDOS
    keeps the interrupts off inside its calls (a breakpoint flag around
    RST 8 and one on IM2VEC); **M_QUIT dropped CONMEM from code in the
    page** -- the next fetch was the ROM's: a hang. Its OUT and RST 0
    run from LINEBUF now. In the test, `!ppoke c_echo 00` before
    `(quit)` makes it the machine's reset, `!steps` loads again.
* **The MSX1** (`mach/msx/`, branch `msx`, 2026-11-22; Mike's Toshiba
  HX-10 and Philips VG-8020, 64 KB each, and an MSX SD Mapper & Megaram
  512 KB cartridge -- switches ON and MP -- with Nextor 2.1.0 alpha 2,
  NEXTOR.SYS 2.10, COMMAND2.COM 2.44 on its card; his card mounts at
  /media/mike/MSX, his folders there: ours go in LISP/). Its README has
  the user's side and the map. Design: `LISP.COM` (the resident part at
  &0100, the loader after it) asks DOS 2 for eight mapper segments and
  reads `LISP.IMG` into them; **the images stay at &C000** -- page 3 is an
  image's segment while Lisp runs, DOS's own (its and the BIOS's
  variables) only inside `RS_DOS`/`RS_MATH` (`to_dos`/`to_lisp`), so
  `src/` and `lib/` needed no change; the machine pages A and B are at
  &8000 while a routine runs; the Lisp's RAM is pages 0-1 (2899 cells).
  **Passed on Mike's real HX-10** (2026-11-22): hwtest 10 yes, the keys,
  the demos, sound, (quit) to DOS; then build 7971, with the ESC fix
  below, "out of the box" -- `discs/msx/` is that build, and the main
  README has his photos of it (whole, not cropped: Mike wants the
  machine seen); since the same evening build 11262: **GRAPH is a
  second SHIFT** (k_emit), as Mike's VG-8020's SHIFT was out (the
  membrane's foil connector: reseated, it came back; its ESC was fine
  all along -- MSX BASIC ignores ESC, CTRL+STOP breaks there) -- it ran
  there (the VG-8020's video is composite from its
  DIN; only the French /19 has RGB) and openMSX's screenshots (`msx.py`'s `!shot`: an
  action's N counts from the action before it, not from the line).
  Merged into main the same day (fast-forward; the Spectrum's and the
  TRS-80s' builds byte for byte the same, BUILD_ID=77). Lessons:
  * **C-BIOS cannot start a disc ROM** (it has no BASIC): openMSX needs a
    real machine's ROM for Nextor -- Mike's HX-10's, by
    `tools/msx/romdump.asm` (Disk BASIC's `BSAVE` from &0000 said "Illegal
    function call"); its SHA1 is openMSX's own. `~/claude/msx`: ROMs,
    Nextor's release files -- never in the repo.
  * DOS's &0038 is `JP` into its page 3: while page 3 is an image, that
    jump's address is `r_int`; `to_dos` puts DOS's back. DOS's calls run on
    a stack in DOS's page 3 (`DOS_STACK`, &C400: the loader checks the TPA
    reaches past it), with DOS's segment in page 2 too -- DOS keeps its
    own idea of page 2 (PUT_P2) and would map it back.
  * **The Math-Pack's SIN calls BASIC's INT in page 1** (&55DF: a hang
    in our RAM): the main ROM goes in pages 0 and 1. Its errors jump into
    page 1 too (BASIC's error handler): `fpmsx.asm` looks for them first,
    as the Spectrum's did. The conversions (ten digits times a power of
    two from `pow2tab`, one DECMUL each way) make float.out the CPC's,
    digit for digit. A `sin` takes ~0.15 s.
  * **DOS's CALSLT keeps the interrupts off in the routine** (its `di`
    before the jump; the Math-Pack never turns them on): Lisp's clock ran
    at half speed in float code and ESC was seen late (Mike, on the real
    HX-10). So page B calls the Math-Pack itself (`f_mp`): DOS's ENASLT at
    its page 3 address (&0024's jump: page 0 goes from under the resident
    part) puts the ROM in pages 0 and 1, the routine runs with the
    interrupts on -- the BIOS's KEYINT takes them, its JIFFY counts -- and
    the resident part runs the ticks JIFFY counted after every DOS or ROM
    call (`r_ticks`). And ESC seen by page A sets the core's `V_BRK` to 1
    (its address from lisp.sym, post-build's -D): the core looks at the
    keys every 32nd body, which in `(rose)` was 0.7 s; 0.3 s now.
  * The VDP's address is two writes to its control port; the interrupt
    reads the status, which resets the latch: `v_wr`/`v_rd` keep the
    interrupts off for the pair, and the tick never touches the VDP. Its
    loops take 38 T-states a byte (an MSX1's VDP needs ~29).
  * DOS frees a program's segments when it ends: `M:` lasts only while
    Lisp runs (no `hwtest2`).
  * rasm again: no `dd`; `chunk`/`CHUNK` and `k_shift`/`K_SHIFT` collide
    (case-insensitive labels); `fail` is a directive.
  * **The harness** (`tools/msx/msx.py`): openMSX runs a Tcl script in
    step with the emulation -- watchpoints on port &2F (the transcript:
    `LISP /T` turns it on) and &2E ((quit)), a breakpoint at EDHOOK for the
    next line into page A's paste buffer (through the mapper's
    debuggable). Python's `str.isalnum` is true for Latin-1 letters: the
    key codes above &7F must be escaped for Tcl. The run ends at the prompt
    after the last line *and its keys* (a scroll takes 0.1 s: a fixed
    wait cut output short). Page A's segment is noted at the first prompt
    (page 0 is the ROM during a Math-Pack call). ~37x real time: the
    suite in 15 s. `-x file.tcl` for a PSG log and the like. Never a
    window: SDL's dummy drivers, `set renderer none`.
* **The Amstrad PCW** (`mach/pcw/`, branch `pcw`, 2026-11-23; Mike: "a
  new port target: the Amstrad PCW (the first version, 256 KB? AKA
  Schneider Joyce) ... we can ONLY test this in the emulator for now" --
  he has no PCW yet, a Gotek is on his wish-list). Its README has the
  user's side and the map. Merged into main the same day (Mike: "please
  merge it into main"; fast-forward, nothing shared changed); the README
  says it has not run on a real PCW yet. **Booted from a disc of its own, no CP/M, no
  ROM**: our boot sector (track 0 sector 1, its 512 bytes summing to &FF
  -- mkdisk.py sets byte 15 --, entered at &F010 with blocks 0-3 mapped)
  reads track 0's sectors 2-9: the loader (at &2000, block 0) and the
  resident part; the loader reads LISP.IMG (the six images, pages A and
  B: 128 KB) through CP/M's directory into blocks 8-15 and the resident
  part into block 4, measures the RAM (block 16 aliases block 0 on an
  8256), then blocks 4-6 at &0000-&BFFF and RS_BOOT. Images and machine
  pages take turns at &C000 (`mfar` maps a page there and the image back
  after -- so a machine routine can never read the caller's image: the
  library hands floats only its RAM V_FA-V_FD, luckily); the WINDOW
  (&4000) shows the screen, block 3's keyboard or a RAM disc block for a
  moment (RS_P1 first, then the OUT). 6499 cells (MACH_BLOCKS a quarter:
  three eighths left 3640 after a classic against the 464's 4664).
  Built and tested only in **ZEsarUX 13** (`--machine PCW8256/8512`,
  `tools/pcw/pcw.py`, test.sh: 43 of 43, hwtest 10 yes on both); MAME's
  pcw needs the printer and keyboard MCUs' ROMs (40026, 40027: Amstrad's,
  not here). Lessons:
  * **ZEsarUX's PCW has no hardware debug ports** (its out handler
    decodes only the PCW's): the transcript is a 4 KB ring in page A
    (T_BUF, word indices T_IN/T_OUT, read twice by the harness: a torn
    word). At 256 bytes it throttled the Lisp at ten times the speed (50
    lines 12.6 s, 3.6 at real speed), and **the harness waiting for the
    paste buffer while the ring was full deadlocked** (drain in every
    wait).
  * **The harness's mark must not be RS_HOOK**: the disc's resident part
    had it 1, the loader copied it in before rs_boot cleared it, and the
    harness took it for a prompt -- the first line typed early, the end
    seen at the real first prompt. RS_HARN (mkdisk.py --hook) now.
  * **read-line calls EDHOOK too** (edit_line): with keys still to give
    after the last line, the end is the prompt after them (or 3 s).
  * ZEsarUX's reboot (port &F8 command 1) puts its boot program into
    block 0 and jumps to &0000 with the mapping as it was: the resident
    part's &0000 is `out (&F0),a` with A = &80 (RS_QUIT). A real PCW
    reboots.
  * ZEsarUX's `send-keys-event` takes its own numbers (ENTER 129, the
    cursor keys 142-145, ESC 165 = STOP, SHIFT 133); `send-keys-ascii`
    maps letters and digits only. Hold a key under 50 ms real at ten times
    the speed or it repeats. The keyboard map's bytes 9 and 10 below bit
    7 are swapped between MAME and ZEsarUX/John Elliott: both taken.
  * **f_flush lost the sector number** (a `pop hl` after f_lsn): every
    sector after a block's first went nowhere; one-sector files worked.
  * Graphics a unit a pixel across (640 of the 720): at 9/8 the circle's
    unit steps left holes that flood-fill leaked through. The rows are
    25/16 units: M_NEXTY (the Model 4's) for disc and fill-box. Lines
    with both ends on the screen step the byte and bit (fl_draw, 150 T a
    pixel; g_set's per-pixel 700+ made `lines` 0.27 -- 1.62 now).
  * Floats with no ROM: the Spectrum's fparith.asm and our own series
    (fpfun.asm, tools/pcw/mkfpconst.py) -- float.out as the CPC's.
  * rasm again: `LD_DIR` (equ) and `ld_dir` (label) collide; global
    labels inside a routine move its locals' scope (fl_plot1...).
  * **ZEsarUX runs its PCW at 3.49 MHz** (no PCW timing of its own: the
    Spectrum's 224 T-states a line, cpu.c), the real one at 4: its
    benchmark figures are some 14% low.
  * The interrupt: reading &F4 answers it and gives the ticks since
    (missed ones while a disc transfer had them off); the FDC polled
    (&F8 command 4), its terminal count &F8 5/6; seeks wait with the
    interrupts on.
  * **MiSTer's PCW core** (Stephen Eddy's, on Mike's MiSTer, 2026-11-25:
    the first run outside ZEsarUX, "works well!"): it boots our disc
    after the menu's Reset; `(hwtest)` passed there (Mike: "worked fine"). Its DKTronics AY is off until *DKTronics
    I/F* is switched on, and then the beeper buzzed over the tune ("awful,
    very loud"): `ay_init` writes register 0 twice and reads it back
    through &A9 (&FF without the card), and `ay_have` keeps the beeper
    out of the notes; the card can be switched on while Lisp runs, so
    `ay_pcw` reads back every write of registers 0, 2, 4, 7 too. Its AY is a 2 MHz YM with SEL low -- a 1 MHz AY,
    ZEsarUX's 1.77 (AY_MUL): tunes some seven semitones lower there; the
    real card's clock is unknown (John Elliott's guide has its joystick
    register only).
  * **A real PCW 8256** (Mike's, 2026-12-15: its drive repaired, CP/M
    3.0's disc boots, the other discs dead, no Gotek in it yet; Mike
    knows nothing about PCWs -- tell him every step). Real 3" discs come
    from a CPC with two drives: **PCWCOPY** (`tools/pcw/pcwcopy.asm`,
    `discs/pcw/pcwcopy.dsk`, made by post-build.sh), the image on a Gotek
    (drive B), the 3" disc in A. The CPC's 3" drive is the 8256's (one
    side, 40 tracks); AMSDOS takes sector 1 for its IBM format, so the
    copier works the uPD765 itself: READ ID for the format (1-9, &C1, &41
    in the low nibble's base), then per track read, FORMAT (interleave 1 6
    2 7 3 8 4 9 5, gap &52, filler &E5), write, read back, compare -- some
    1.6 s a track in MAME. Tested in MAME's 6128 with `-upd765:1 3ssdd
    -flop2` (both ways, the PCW's and a CPC's format, two discs in one
    session) and the 464's DDI-1 (one drive: the "no disc in B" path).
    **It worked on the real machines** (2026-12-15, Mike: "it worked!
    great program"): his 464 with its DDI-1 and a Gotek, for his 8256.
    **CPC Lisp on the real 8256** (the same evening, from a disc PCWCOPY
    wrote): it boots, but `(dir)` gave nothing and `load` failed --
    **fd_motor's spin-up wait was none**: `add a,150` to RS_FRAMES's low
    byte, then a signed compare (150 > 127: done at once). The boot ROM
    leaves the motor running, the loader never stops it, and the
    emulators' drives are ready at once; Lisp stops it after 2 s, and the
    real drive was not ready for the next command (three tries in
    microseconds). Now `fd_wait` (unsigned ticks), a second's spin-up,
    15 ms of head settling after a seek, half a second before a retry
    after "not ready"; `(dir)` says "Drive A: the disc cannot be read".
    Then `(hwtest)` 9 yes, **check 3 "cannot open"**: the motors' 2 s
    were counted from a transfer's *start*, and a real one outlasted
    them -- a second's spin-up plus a 30-track seek (HWTEST.LSP is on
    tracks 29-30, the directory on 1) at **the boot program's SPECIFY:
    &0F &FF** (32 ms a step, a head load of ~0.5 s; Lisp sends none);
    the motors stopped as the head arrived, and the retries never
    started them again. Only after a pause with the head far out: a
    `save` after `(dir)` worked. Now (fd_motor, fd_keep) 5 s as AMSDOS,
    set again before every try and after every transfer; five tries,
    a failed seek one of them; fd_go senses whatever was pending and
    passes by interrupts that are not its seek's end; fd_in waits out a
    transfer; and **a disc failure says itself** (fd_err: "Drive A:
    write fail, track 31 sector 7 (40 10 00)", "disc missing", "disc is
    write protected"). ZEsarUX's pcw_boot.rom is the real boot program
    (275 bytes) -- read it for what the PCW leaves set. **Passed on
    Mike's 8256** (2026-12-16, build 31199, now `discs/pcw/cpclisp-pcw.dsk`):
    `(hwtest)` 10 yes; `(quit)` reboots it, `(tune)` beeps, ESC breaks,
    every key Mike tried works. No drive B there (a Gotek some day). The 1.3 release's PCW disc has both motor faults.
    Check 3's "HWTEST  .TMP not found" is probe-file after the delete
    (AMSDOS's message on the CPC; Mike asked) -- expected.
    ZEsarUX lost libSDL-1.2 in an OS upgrade the same day: Ubuntu's
    libsdl1.2debian is unpacked in ~/claude/spectrum/zesarux/lib, which
    zx.py and pcw.py put on LD_LIBRARY_PATH.
    Mike's CPC Gotek stick (/run/media/mike/7351-B6A6, not the 6128's
    D831-1ECE) has the images at its root (ours, LocoScript 1.00, 1.02,
    2.03 from his own PCW collection -- LocoScript is not free: never in
    the repo), and Discology 5.1.
* **The TI-84 Plus** (`mach/ti84/`, branch `ti84`, 2026-11-29; Mike:
  "TI-84 Plus. Yes, I have the cable. Go ahead."; his runs OS 2.55MP,
  boot 1.03, hardware 2, and has **48 KB**). Its README has the user's
  side, the map and the steps. A nine-page Flash app (the loader page,
  the six images, machine pages A and B), signed with key 0104 by
  `tools/ti84/mkapp.py` (a Rabin signature as RabbitSign makes it; the
  key file stays in ~/claude/ti84/src/rabbitsign/keys -- building
  RabbitSign from source was refused by the auto-mode classifier: don't
  retry), sent by `tools/ti84/send.py` (TiLP's libraries by ctypes).
  Memory mode 1 gives the CPC's layout: the images at &C000, `src/` and
  `lib/` unchanged. **Passed on Mike's calculator**: the REPL, the demos,
  `(quit)` with TI-OS's RAM intact ("yes that worked"), the classics and
  ELIZA from archived AppVars, `(hwtest)` 6 yes (saving came after), 2ND QUIT, ON, the pager,
  `(dir)`, the function editor (2026-11-29: "all works well"); sound only
  in TilEm (he has no adapter for the link port).
  **Run `(hwtest)` first**: after ELIZA a 48 KB calculator's string
  space (4.4 KB at start, 2.3 after ELIZA) is too little for its lazy
  load -- "out of string space", and on the calculator a seeming hang;
  TilEm showed the same once the session was replayed. Lessons:
  * **Only RAM page &81 may run code** on the real calculator (TilEm let
    every odd page: "RAM cleared" at once). Lisp's RAM is TI-OS's own
    &80 (&4000) and &81 (&8000), the resident part at &B400.
  * **48 KB units alias &82-&87 to one page** (`ramtest.asm` read `80 81
    87 87 87 87 87 87`): the loader keeps only what TI-OS uses --
    &8000-(FPS) and (OPS)-&FFFF, 16 KB at most -- in &82 with a sum,
    tells 48 from 128 KB by writing &84 after &82, and gives `M:`
    (&84-&87) to 128 KB only. `(quit)` compares the sum: a black bar and
    a halt (port 3 = 8 keeps the LCD on) rather than a damaged TI-OS. The
    sum must use no stack (SUMR/SUMTIOS macros: the stack's page is
    being copied) and survive in I and A' (an `exx` clobbered it).
  * TI-OS leaves the USB controller's interrupts on: Lisp masks them
    (ports &57, &5B) and answers any that come (`r_usb`: &55, &56, &82,
    &84, &86), and `(quit)` puts TI-OS's masks back -- a guess at the
    first reset (it was the RAM page), kept. A bcall maps TI-OS's page at
    &4000, so `_PutS` cannot read an app page's text.
  * The machine pages are flash: their variables are declared in RAM
    by `PVARS`/`PCODE` (firmware.asm, rasm's `nocode`), also around the
    shared files' (fparith, fpfun, fppcw, rdisc) -- empty macros on the
    PCW, Spectrum and MSX, which build byte for byte the same.
  * **Files are AppVars, read from TI-OS's kept RAM**: the program table
    runs down from progPtr (&9830) to pTemp (&982E), an entry downwards
    type, T2, version, address low, high, page, name length, the name
    reversed. Archived: the address is the flash entry's head -- &FC,
    size, type, T2, version, address, page, name length, name: **ten
    bytes and the name**, then the AppVar's size and data (nine read the
    size's high byte as the low: 6739 bytes of &FF). **Read nothing
    below an entry**: a 15-byte read at the table's last entry ran under
    OPS, outside the kept copy, and hung (tv_look reads seven bytes,
    then the name).
  * **Text and graphics share the 96 x 64 screen**: the REPL's printing
    scrolls a drawing, so a `test` on the next line reads another pixel
    -- draw and test in one expression (the hwtest does).
  * **TilEm 2.0's bugs**, patched by build-harness.sh: 16-bit ADC/SBC's
    overflow in H, not P/V; `JP (HL)`, `JP (IX)`, `LD SP,HL` copying
    32-bit pairs (the VM's dispatch reset the calculator); the RAM
    execute mask; and no 48 KB model (`TI84_RAM48`, set at all: &82-&87
    show &83). `ti84run --lisp` plays the PCW's harness protocol; `-f
    X.8xv` sends a variable by TilEm's link emulation, TiLP's silent
    protocol -- TI-OS does not ACK the EOT. `peek`/`flash` dump RAM and
    flash. It needs Mike's ROM dump (~/claude/ti84/ti84p.rom: TI's, never
    commit; Ubuntu's libticalcs has the dumpers stripped -- tilibs'
    rom84p.h was sent as a program).
  * Replacing the app makes the calculator delete the old one and tidy
    its flash longer than the link waits: 60 s timeouts and retries;
    "Garbage collect?" must be answered Yes on the calculator. Deleting
    apps over USB timed out: Mike did it there (2ND MEM, Reset, Apps).
  * Sound: one square wave on the link port (`r_tone`, timed by the CPU;
    the key scan off while a note plays: 2% flat with it).
  * 24 columns: fixed text is 23 characters a line at most.
  * **Saving without TI-OS** (2026-11-29, Mike: "if saving files is
    possible we should try it"): `files.asm` makes the AppVar in the kept
    copy as TI-OS makes one -- watched first in TilEm (an AppVar received
    into RAM, the copy before and after, `ti84run`'s `ram`): the data
    goes in at **newDataPtr** (&9832), not at the end -- the 31 Y=
    equations' data above it and every table pointer at or above it
    move up, in the symbol table (&FE66 down to progPtr, 9 bytes an
    entry) and the program table; newDataPtr, tempMem, fpBase, FPS go up;
    the entry goes in at pTemp (bytes up from the new OPS: a free 0, the
    name backwards, its length, page 0, address high, low, version 0, T2
    0, &15), pTemp, OPBase, OPS go down. Then the header and the sum
    (sp_seal) for `(quit)`'s check. While writing, the copy above
    newDataPtr waits at the top of &82 (tw_g; tr_addr adds it, so a file
    can be read meanwhile: compile-file). Room: 16 KB less TI-OS's ~8.6.
    An archived AppVar cannot be changed (no flash writes from an app).
    Checked through TI-OS: its memory menu lists the file at the right
    size, it archives it, the next Lisp reads that from flash; save and
    delete leave TI-OS's pointers byte for byte as they were. The home
    screen's pointers are useless for such checks: its entry line takes
    all free RAM as an edit buffer (FPS against OPS) -- look at the copy
    an app finds. `ti84run`: after `(quit)`, `!tios CMD` runs script
    commands in TI-OS, `!lisp` starts Lisp again (wait for the loader:
    the old RS_QUITF is still in RAM until it copies the resident part).
    **Passed on Mike's calculator** the same evening: `(hwtest)` 7 yes;
    MINE saved, listed by TI-OS (39), archived there, loaded again from
    flash ("all worked! great!").
* **Pocket Lisp** (`pocket/`, 2026-11-19; Mike: "pocket lisp ... a
  board with microcontroller and oled and keys", then colour and a
  bigger screen, the RP2350 chosen; the proposal is a private artifact,
  https://claude.ai/artifact/GC2g3BDfHjAXfrAT23j4xd; the module, Mike
  2026-11-19: "the RP2350b with 8 MB ... waveshare it is" -- a Waveshare
  Core2350B as LambdaSpeak 4's, he has two spares; no USB socket or
  buttons, a perfboard carrier first; PSRAM CS GP47, its LED GP39 --
  the plain Pico 2 he ordered is the Talker/80's): CPC Lisp's design
  in C on 32-bit words, step 1 on Linux. Objects are 32-bit heap offsets
  (fixnums 31 bits, low bit 1; cons ...000, typed cell ...010, symbol
  ...100, char/marker ...0110/...1110), the GC CPC Lisp's (the C stack
  scanned conservatively after a setjmp; block space compacted), the
  library's Lisp text unchanged, the natives anew in C, the compiler
  `lib/compiler.lsp` run interpreted with `src/vm.c` -- CPC Lisp's 85
  operations and frame (byte offsets halved): `disassemble` and
  compile-file's hex come out byte for byte the CPC's. `pocket/tools/
  test.sh` runs test/*.lsp against test/NAME.pocket.out where Pocket
  Lisp rightly differs (31-bit integers, doubles printed shortest,
  :POCKET, save in definition order, 4-byte far elements): 36 of 36. In
  batch mode it plays the CPC harness: every typed line with a blank
  before it, the reader's continuation lines echoed two in, a beep at an
  unmatched ), !esc (break, uncatchable as on the CPC) and !type (keys
  for read-char) from a read-ahead of the input. Lessons: making the
  "out of memory" message needs memory (made at start); a local named
  `syms` shadowed the symbol table; a slice by `s.index` of a name that
  also appears in a declaration duplicated a file (look before
  slicing); `(room)` varies by a few cells run to run (conservative
  scan) -- compared blanked.
* **The classics disc** (Mike, 2026-11-17: "another disk of demo
  programs ... ELIZA or symbolic differentiation"): `examples/eliza.lsp`
  (Norvig's PAIP rules, answers rotated in turn -- deterministic tests,
  as Weizenbaum's), `deriv`, `animals` (learns, `save`s ZOO), `meval`
  (SICP's eval), `life`, `tictac` (minimax with alpha-beta, a win
  checked only along the last move's lines, compiled on a CPC with
  `compile`: the hardest move 1870 -> 239 frames; the Model I ran out
  of memory compiling it -- interpreted on the TRS-80s), `huffman` (SICP
  2.3.4, and exercise 2.70's song: 84 bits), and `classics.lsp`, a
  40-column menu
  (`hanoi` and `queens` were written too, then dropped: lib/demo.lsp has
  had both since 0.9 -- check `(demo)` before writing a demo). Text only: every machine. `build/cpclisp-classics.dsk`
  (mach/cpc/post-build.sh), `build/trs80/classics-m1/m3/m4.dsk` and
  .hfe (`tools/trs80/mkclassics.py`: the LDOS/LS-DOS system discs with
  every file but BOOT/SYS and DIR/SYS deleted -- a data disc for drive
  1); copies in `discs/`. Tests: `test/classic*.lsp` (test.sh gives a
  `classic*` test a disc of examples/); `tools/trs80m4/run.sh` takes
  `M4DISC1=` for drive 1, the Model I's TRS80_BUILD a dir with
  lisp-b.dsk. Lessons: the harness types every line with a leading space
  (trim what read-line gives); y-or-n-p takes a key, not a line (`!type`;
  on the Model I's runner, the key at the start of the next line); with
  every program loaded at once string space runs out -- one at a time; a
  Model 4 with ELIZA has ~300 cells left.
* **Benchmarks** (`docs/benchmarks.md`, `tools/bench/`, 2026-11-17, Mike:
  "UOLisp ... who wins?"): fib 20, tak 18 12 6, Gabriel's deriv x100,
  interpreted and compiled, on MAME's 464, trs80gp's Model I (UOLisp
  V1.5b and CPC Lisp, `tools/bench/bench80.py`: a screen dump every
  25-400 frames, ~60 a second) and SBCL 2.2.9 (Mike's, read-only:
  ~/claude/homepage/tools/sbcl/usr/bin/sbcl, SBCL_HOME .../usr/lib/sbcl
  -- the homepage session's; don't modify it). UOLisp: its images and
  manual from the Computer History Museum's SPG in ~/claude/trs80/uolisp
  (not ours; Mike imaged the disc); TRSDOS 2.3, LISP48, `(FLOAD "COMP ")`
  -- the trailing space --, PLUS2 in compiled code (an FEXPR cannot see
  compiled locals), MAPCAR list first, 13-bit integers that wrap
  ((fib 20) = -1427), `!*FAST` crashed deriv to DOS; trs80gp's `-iw`
  cannot match the Model I's 1-26 letter codes (use `-id`). Gabriel's
  book: ~/claude/refs/gabriel-timrep.pdf. CP/M on the CPC:
  `tools/bench/cpm.lua` (MAME 6128, |CPM; CONOUT from the BIOS jump
  table at (1)-3+12, logged with frames; muLISP calls CONIN only once a
  key waits: CPM_PROMPT='$ '; a line ending in \ runs on), `cpmtime.py`.
  The CP/M Lisps (2026-11-17; Mike's 2018 discs were in ~/Downloads/CPC
  LISP, copies in ~/claude/cpc/lisps/thread-discs with the manuals):
  muLISP-80 1980 and 2.15 (CPC-Power's "HiSoft LISP Interpreter",
  damaged: no library, `(TIMES 12 12)` = 180), LinguaSoft/HiSoft Lisp
  1.57B, LISP/80 1.1, XLisp 1.1 -- `vintage/` has their discs and
  UOLisp's (Mike: "nobody cares for 40 year old software copyrights";
  the manuals are too big, links in vintage/README.md), and
  docs/benchmarks.md a guide to defining a function in each. Lessons:
  LinguaSoft writes through the firmware (CPM_TXT taps &BB5A), its echo
  is not logged (`cpmtime.py --typed`), `'-)` hangs its reader, EQ fails
  on numbers; it and LISP/80 lose keys typed while they read a line --
  type definitions a line at a time at the continuation prompt
  (CPM_PROMPT_PAT='%d>$' for LISP/80, whose `>` before an answer is
  printed before evaluating: `--skip '>'`); LISP/80 defines with
  DEFPROP (its DEFINE is broken in 1.1), CTRL-C leaves it (a `^C` line);
  muLISP's RDS loads UTILITY.LIB (DEFUN, MAPCAR); XLisp 1.1 has no if,
  not, mapcar, caddr.
* **The ports compared** (2026-11-22, Mike: "CPC should have index
  1.0"): `tools/bench/ports.py [port...]` types `tools/bench/ports.lsp`
  (with `examples/torus.lsp` put in) at each port's harness and prints
  the table in docs/benchmarks.md; `--table DIR` again from a run's
  results.json. Timed by `(time)` (checked against MAME's frames: 0.15%);
  it wraps every 54.6 s, so each timed run stays shorter than that on the
  Model I. **The Model 4 has no compiler** (novm, like the plain 6128):
  its `compile` is undefined. Findings: the plain 6128's 0.80 is its
  small heap's extra collections (fib between `(gc)`s is the 464's
  speed); FutureOS native draws lines at 0.20 of the firmware (not looked
  into); its floats 0.58 (the maths' RAM swapped per call).
* **Against BASIC** (2026-11-22, someone asked Mike): `examples/torus.lsp`,
  Madram's "John Dot Donut" (64nops, Rosetta Sugar; his BASIC is theirs:
  not in the repo). One pass, as 1488 floats do not fit in block space.
  MAME 464: BASIC's original 45.0 s (6128 BASIC 1.1: 42.6, the post's
  42), BASIC one pass 19.4, Lisp 52.2 interpreted, 51.1 compiled: each
  float op makes an object and crosses ROMs twice; the GC is a fifth.
  BASIC is typed at EDIT by emu/repl.lua (LISP_EDIT &BD3A, 6128 &BD5E)
  on MAME's own romsets.
* **Still to come**: `docs/checklist.md` has the list, in Mike's order.

**Upper ROM caveat:** code running in an upper ROM sits at &C000-&FFFF, the
same addresses as screen RAM. Screen access from ROM code goes through the
firmware (or careful ROM/RAM banking). Likewise a ROM at another number
cannot be read while ROM 0's code runs: crossing ROMs needs RAM trampolines
or the firmware's FAR CALL.

## Hardware on Mike's bench

**CPC Lisp runs on the real 464** (2026-11-07, build 6078 from the card):
banner, speech and singing through the card, PlayCity, disc through
Parados, ESC, `(fib 17)` in about 13 s -- MAME's timing holds. "Disc
full" there was the card's drive holding a full disc (flash disc 29):
`tools/dskloader.py --list` names the drive's disc, `--get 0` copies it
off for a look (iDSK), and a blank `iDSK x.dsk -n` loaded into the drive
fixed it (the drive is PSRAM: lost at power-off; store it in a free slot,
8, with the CPC off, to keep it).

* **CPC 464, BASIC 1.0**, with **LambdaSpeak 4** (board 1). The card serves
  up to eight expansion ROMs from flash, uploaded over USB with no EPROM
  burning -- the reason this project is cheap to iterate. It also emulates
  the disc drive (54 flash discs) with **Parados as ROM 7**, and does speech,
  PlayCity (six more AY channels), MIDI, PCM drums and an RTC.
* **The 464 with BASIC 1.1 firmware** (an unofficial 1.1 ROM) **and a RAM
  expansion** (2026-11-07, build 22482): everything checked there --
  floats through the 664/6128 maths package, the line editor, ESC, the
  compiler, Parados; the RAM disc `M:` on the expansion under 1.0 and
  1.1 alike.
* **CPC 6128** with a Gotek on its own drive. **The card needs its 664/6128 firmware build
  there, flashed before it goes in** (lambdaspeak4 docs/two-firmwares.md:
  never answers ROM 7, its drive is the Vortex controller at &FBF6 --
  FutureOS's drive E -- from power-up, no flash discs, the fast ROM
  select read from the 464's settings; a PC upload into its drive is
  lost when the card loses power). Under FutureOS it passed on
  2026-11-17 (mach/futureos); the ROM Lisp from the card's slots is
  untried on it.
* **The 464 set up for FutureOS** (2026-11-20, the card session):
  Revaldinho's card in configuration 8 (ON OFF OFF OFF), the card's 464
  build (lambdaspeak4 40b0fc3) with FOS A = ROM 1, B 3, C 4, D 5, TOOL
  6, LS AI 2, Parados 7, VDOS (for &FBF6) silent until `|VORTEX,7`. The
  card's drive at &FB7E is FutureOS's drive A; `|VORTEX,7`, `|OS`, SPACE
  E for drive E; `|DDI1,4` goes back. **If the card hangs, don't press
  its reset button**: its hang recorder restarts it within ~3 s and
  console `x` shows what it caught (the button wipes it). Back to the
  6128: flash the 6128 build first, reload drive E from
  ~/claude/cpc/card-backup/drive-e-before-464-2026-11-20.dsk, restore
  the FutureOS ROM numbers (the card session's notes).
* The 664 is untried.

Mike tests on the real machines. Tell him exactly what to type, and what he
should see.

## Toolchain (already on this machine)

| | |
|---|---|
| rasm 3.2.7 | `~/claude/midi80/toolchain/rasm/rasm` |
| iDSK | `~/claude/midi80/toolchain/idsk/iDSK` |
| hxcfe (HFE images) | `~/claude/midi80/toolchain/hxc/build/hxcfe` (with `LD_LIBRARY_PATH` that directory: `libhxcfe.so`; the Model 4's build makes its .hfe with it) |
| MAME | `/usr/games/mame`; CPC ROMs in `~/claude/cpc/mame-roms` (`-rompath`) |
| 464 OS/BASIC 1.0 ROM image | `~/claude/cpc/mame-roms/cpc464/cpc464.rom`; firmware jumpblock table at &08AC, two bytes an entry |

**rasm reports a failed assembly on stdout and still exits 0.** Check for
`Write binary file` in its output.

## Testing in MAME

    tools/build.sh                      assemble, splice into build/mame
    tools/run.sh [-m 464|6128] [-s shot.png] [-p prof.txt] file.lsp   type it, print the transcript
    LISP_DUMP="BC77-BC9F,B0C0-B0FF" tools/run.sh ...   and RAM in hex at the end
    tools/test.sh [-m 6128] [-u]        regression: test/*.lsp against test/*.out
    tools/mame.sh [-m 6128] [disc.mfi]  a MAME window to play in, with a disc

* **MAME 0.285 segfaults writing a CPC 3" drive's .mfi back** at exit
  (2026-12-15; Ubuntu then shows Mike a crash dialog -- don't): a target
  disc for a test is a .dsk, whose writes MAME keeps for the session (a
  program's own read-back is the check). tools/mame.sh's work.mfi has
  the same trouble.
* **MAME writes .mfi floppy images back, not .dsk** (its CPC DSK format is
  read-only: a SAVE vanishes with the session). `tools/mame.sh` makes and
  uses `work.mfi`; `floptool flopconvert dsk mfi` converts (name the input
  format: `auto` takes a CPC .dsk for an Acorn one). Tests use a fresh .dsk,
  which is fine within one run; `run.sh -d` puts it in the 6128's drive, or
  a DDI-1's on the 464 with the ROM box behind it.

* **MAME's ROM box cannot answer ROM 0**: it numbers its *filled* sockets
  1, 2, 3... in order (rom1, rom2, rom8 became ROMs 1, 2, 3). So
  `tools/build.sh` builds private romsets in `build/mame` with BASIC's 16 KB
  replaced by LISP.ROM -- what ROMDIS does on the real machine. MAME warns
  about the checksum and runs it.
* `emu/repl.lua` catches output by tapping opcode fetches at &BB5A (TXT
  OUTPUT; A is the character) and types a line each time the ROM enters the
  EDIT vector. EDIT's own echo does not go through &BB5A, so the harness
  writes the typed line into the transcript itself.
* The first keys typed after power-up are lost: the harness waits 50
  frames before the first line, and posts every line with a leading space.
* Lines starting with `!` in a test are timed actions while the line before
  runs: `!press KEY[+KEY] N` holds CPC keys through the matrix (COPY is 9,
  ESC 66, CTRL 23, cursor up/right/down/left 0/1/2/8), `!type N text`,
  `!shot N`. natkeyboard has no `{RIGHT}` for the CPC, and a second
  `post_coded` too soon cuts the first one short.
* `screen:snapshot(path)` works with `-video none`; `-nothrottle` runs at
  about 14x. Long tests outlast a 2-minute tool timeout -- run in background.
* The LambdaSpeak 4 patterns (`~/git/lambdaspeak4/tools/run_rom.sh`,
  `emu/romtest.lua`, `emu/midipiano.lua`) are the reference for anything
  new: tap tokens in globals, the key matrix through `:kbrow.N` fields.

## CPC facts that cost time before

* **A foreground ROM is entered** (464 and 6128 alike) with DE = &0040,
  HL = &ABFF, BC = &B0FF, SP = &BFF8. After KL ROM WALK, HL is &ABFF on a
  bare 464 and &A6F7 on a 6128 (AMSDOS takes ~1.3 KB, and every background
  ROM 4 bytes more). &AC00-&B0FF is the foreground's own area on both.
* **The jumpblocks differ past &BD37.** The 664/6128 insert twelve entries
  at &BD3A, so EDIT (the line editor -- firmware ROM, not BASIC) is &BD3A on
  a 464 and &BD5E on a 664/6128, and the maths package starts at &BD3D
  (464, 49 entries) or &BD61 (6128, 32 entries). The real-number routines
  are at the same offsets in both (6128 = 464 + &24), except that only the
  464 has REAL SUBTRACTION (use REVERSE SUBTRACTION) and only the 6128 RND.
  A 464 is recognised by &EF (FIRM JUMP) at &BD3D; the 6128 has &CF.
* **The firmware maths routines** return carry set when all went well
  (clear on overflow), work only on RAM outside &0000-&3FFF (the lower ROM
  is in), use nothing of BASIC's, and clobber IX and IY. MOVE REAL returns
  HL = the destination. REAL FIX, INT and REAL TO BINARY say nothing about
  overflow: check the exponent first. The Firmware Guide's text is in
  `The_Amstrad_CPC_Firmware_Guide.pdf` (amstrad.eu), pages 76-81.
* **RST 3 (FAR CALL) in a jumpblock entry returns past its far address --
  into the next vector.** The routine it calls must take that return
  address off (AMSDOS does: one routine for all its CAS vectors, which
  tells it which one was called) or point it at a RET; `rd_fix` in
  `mach/cpc/ramdisc.asm` does the latter. Missing this ran CAS OUT DIRECT after
  every CAS OUT CHAR, and left AMSDOS writing broken files. The far call
  does hand the routine's flags back (it keeps them in AF').
* **Library code: the CORE macro takes IX** (it passes the routine in it).
  A routine keeping a frame in IX calls the core with SCORE, and saves IX
  around any helper of its own that calls the core (lq_tolist did). And
  **LDHLI takes A**: a flag kept in A does not survive it. Both cost a
  debugging round each.
* **A builtin symbol's name is in the core ROM**, which library code cannot
  read (it sees its own ROM at those addresses). Compare a builtin by
  address (`S_KW_KEY`...), and get a name through `CORE subr_string`
  (which may allocate). Library symbols' names are in RAM.
* **A macro call keeps its expansion**: the first evaluation rewrites the
  call to `(%EXPANDED (macro . expansion) op . args)` (mx_displace,
  sf_expanded); the printers show `(op . args)`. Redefining the macro
  makes the call expand afresh.
* **ROMCALL hands BC back as the callee left it.** A core routine that
  calls the library and needs B or C afterwards must save them itself
  (the reader's token length did not survive `lnum_read` at first).
* **The 464's ROM walk** went 3, 2, 1 in MAME. The docs say it only looks
  at ROMs 0-7 (the 664/6128 at 0-15): give library ROMs numbers 1-6.
* **rasm labels are case-insensitive**: `s_quote` and `S_QUOTE` collide.
  A label in front of a macro that starts with `align` is not aligned.
* **Reading screen memory from ROM code reads the ROM.** A ROM at &C000
  sees itself at &C000-&FFFF; only writes reach the screen RAM. The function
  editor draws straight into the screen (`mach/cpc/fr.asm`, ten times the
  firmware's speed) but never reads it back: its cursor is the character
  drawn again in inverse. (XORing the cell put the ROM's code on screen.)
* **A line of exactly 40 characters (mode 1) is one too many**: after
  the 40th the cursor is on the next line, and the newline then leaves a
  blank one. Fixed text for 40 columns is 39 characters a line at most
  (the classics menu, ELIZA's greeting -- Mike's 464, 2026-11-27).
* **The firmware's text output manages ~5 characters a frame** (TXT WR
  CHAR): fine for a line, far too slow to redraw a screen per key.
* **MAME's CPC keys** (emulated keyboard): COPY is End, DEL is Insert, CLR
  is Backspace, ESC is backquote, CTRL is Right Alt; Left Ctrl and Left Alt
  are joystick fire buttons (Left Ctrl + S typed an X). In natural mode, End
  is COPY too -- Mike's confirmed way to finish the function editor.
* **ROMDIS**: BASIC's ROM obeys it on all three machines, so a card ROM at 0
  replaces BASIC on the 464, 664 and 6128. **The 664/6128's internal AMSDOS
  ignores ROMDIS** -- never put anything at ROM 7 there (on a 6128, both
  drove the bus).
* **ROM 7** on the 464 with the card is the card's disc ROM (Parados now).
  Don't use 7 for Lisp.
* **Background ROMs reserve workspace at init**, near the top of RAM, and
  `MEMORY`/HIMEM does not move it. Every ROM the card serves lowers the free
  RAM -- measure HIMEM rather than trusting the arithmetic.
* **ESC / break**: the firmware's own key scan raises the break event from
  the interrupt, whatever the program reads (KM_BREAK_EVENT &1C90 queues an
  &EF marker after the ESC key). BASIC handles it; **our OS must handle the
  break event itself**. Don't "cancel" it with KM DISARM BREAK (&BB48). Drain
  the key buffer before returning to the REPL.
* **&F8FF** (the generic peripheral reset) is written by the firmware at boot
  **and** when `RUN"` starts machine code (&05E9, &061C on the 464). It
  resets the card's PlayCity chips, not its speech or MIDI mode.
* **BASIC 1.0 vs 1.1** differ in more than syntax; a `|` in a BASIC comment
  breaks 1.0. Any BASIC loader shipped with this must run on a 464.
* **An ASCII BASIC file loads through BASIC's editor** and is slow (172 lines
  is about 20 s); keys typed meanwhile are swallowed into the load.

## The LambdaSpeak 4 card, as a development tool

Everything is in `~/git/lambdaspeak4` (README: *The USB console*,
*Building and flashing*; `docs/rom-emulation.md`; `rom/README.md`).

* **Upload a ROM with `tools/romloader.py`** (GUI). **Never hand-roll an
  uploader**: on 2026-11-03 one that skipped the idle wait desynced, and the
  console executed 16 KB of ROM as keystrokes -- renumbering slots, one to
  ROM 0. If a command-line upload is wanted, reuse romloader's `wait_idle()`
  and `send_rom()` exactly (`ROM<slot><num>`, 16384 bytes in 256-byte chunks
  12 ms apart, wait for `stored`).
* **`N<slot><number>`** on the console renumbers a slot without re-uploading
  (255 = silent). `n` lists the slots. **Giving a slot ROM 0 means the CPC
  boots into it every time** -- to get BASIC back, set it to 255. Check `n`
  before Mike powers on after any change.
* **Two cards since 2026-11-27** (Mike's decision): board 1 (rev 2) is
  the CPC Lisp card; board A (rev 3) is the main LambdaSpeak 4, the
  hardware session's -- never write to it. Both enumerate as 2e8a:0009:
  tell them apart by the port's ID_SERIAL_SHORT (memory: card-boards)
  and name the port (`card.py -p`, `dskloader.py --port`); one USB
  cable, so one card at a time. **Board 1 boots CPC Lisp again**
  (2026-11-27, Mike: "make sure cpc lisp boots straight away and has the
  latest version and also has the classic lisp disk installed"): 1.2.1,
  build 1210, by `card.py --force lisp` over FutureOS (slots 0, 1, 2, 3,
  5, 7; Parados in 4 and LS AI in 6 kept), each slot's sum32 read back
  equal to `roms/`; flash discs 3, 8, 14, 54 are the 1.2.1 discs and 53
  the classics, read back equal to `discs/`, and the drive holds 53.
  The ROM Lisp ran from it in the 464 under the card's fast ROM select
  (QS, build 40b0fc3) the same day: the banner, `(load "classics")`
  (Mike found the menu's 40-character lines there). Before that (below),
  board 1 served FutureOS.
* **`tools/install-card.py`** (2026-11-27, Mike: "a simple 'all in one'
  installer script") is the users' way onto a card. `card.py` stays the
  development tool. The installer uses romloader.Card, dskloader and
  kitloader only, and checks at import that the functions it calls
  exist. It writes only to empty slots (header ff ff ff ff *and* sum32
  &3FC000) and to slots whose sum32 is a known CPC Lisp ROM: KNOWN_LISP,
  the git history of roms/, and the images being installed. Anything
  else, LS AI included, stays unless the user says y or names it in
  `--replace`. What the hardware session explained (2026-11-27):
  * **LS AI has no stable fingerprint**: its name table moved (c0a5 to
    c0ea) as RSXs were added, and its header 01 00 01 00 is any
    background ROM v1.0. Its sum32s from lambdaspeak4's git history are
    used for the plan's wording only.
  * **Storing a flash disc leaves the drive alone**: the drive keeps the
    old image, homed to that slot, changed flag and all. Loading the
    *same* slot is safe (it writes back only when home != n). Anything
    else first -- loading another slot, |LOADFLASHDISC, a save -- writes
    the old copy back over the new store. So the installer loads the
    drive's home slot again straight after storing into it, and asks
    first if the CPC changed it.
  * **The 664/6128 firmware has no flash disc library**: the listing says
    "fd: library disabled" and every LS/LG/LL/LW/LX answers 8. It also
    never answers ROM 7. The installer puts the ROMs on and skips the
    discs there.
  * Silent but non-empty slots are often deliberate (board 1's old VDOS,
    a Parados kept silent for a ROMDIS test).
  Tested 2026-11-27 on board 1: a dry run, "nothing to do", slot 3 made
  silent and the drive swapped then repaired by `--yes`, `--basic` and
  back. The planning was tested offline on a stock card, a FutureOS
  card, an older Lisp, and a moved LS AI and Parados.
  **Board A (rev 3), the board for public release** (Mike: "the
  installer needs to run with it"), was installed by it the same day,
  timed with the hardware session, which loads that card too. Rev 3 runs
  rev 2's firmware byte for byte; only the state differs (QS off). Board
  A had LS AI in slot 6, a silent Parados in slot 4 and one non-Lisp disc
  in flash disc 1. The installer put Lisp in slots 0-3, 5 and 7, the
  discs in flash discs 2-4 (the drive: 4), and left the rest alone; a
  second run found nothing to do. With Parados silent nothing answers
  ROM 7, and `(load "classics")` said "Press PLAY then any key" (tape).
  With Parados at 7 again, **Lisp ran on board A** (Mike, 2026-11-27:
  "works now"): the banner, `(load "classics")` from the card's drive.
  So the ROM Lisp has run under both ROM selects: board 1's QS, board A's
  bus interrupt. Before the DDI-3
  goes in, Parados goes silent again (the hardware session's job).
  **The same evening board A became a FutureOS card** (the hardware
  session, at Mike's request), for a 464 with a real DDI-1 (drive A
  under FutureOS; the card's drive is E, on the Vortex ports): FOS A-D
  in slots 1, 7, 5, 0 as ROMs 1, 3, 4, 5, LS AI as ROM 2, the Lisp core
  silent in slot 2, a Vortex VDOS (silent) over LISPDEMO in slot 3,
  Parados silent, QS on. It carries no CPC Lisp now. To install Lisp
  there again, answer y for each FOS slot (they count as other ROMs).
* **Since 2026-11-17 the card runs FutureOS from its own slots** (the
  card session's firmware, lambdaspeak4 branch `fast-rom-select`: the ROM
  select in PIO + DMA, console `QS`; the LS3 clock getters answered in
  the bus ISR; a DMA feeder keeping the drive's status FIFO full -- its
  regression passed): slot 0 FOS-A (ROM 1), 1 FOS-B (3), 3 FOS-C (4), 5
  FOS-D (5), the official, unpatched ROMs; 6 LS AI (2), 4 Parados (7), 2
  FutureOS's TOOL-DEU.ROM XROM (Konfig OS, numbered by TFM's
  -XROM-DE.BAS) as ROM 6, 7 the card session's VDOS 2.0 for the Vortex
  ports (vdos_fbf6.py, sum32 00206b73; silent until |VORTEX,7). No slot
  holds Lisp any more (2026-11-17, with Mike's OK). **Tell the card session
  before flashing anything**: `tools/card.py upload`/`lisp` refuse a slot
  that holds no CPC Lisp ROM (header version 0.9x) without `--force`.
  The ROM Lisp and FutureOS do not both fit in eight slots (FutureOS 4,
  Parados, LS AI, the Lisp 6): CPC Lisp beside FutureOS is a disc
  version (Mike: this "opens the path for CPC Lisp, with Revaldinho's RAM
  card and the card"). FutureOS on a LambdaSpeak 4 is documented in
  lambdaspeak4's docs/futureos.md. What this session learned on the way
  (2026-11-16/17):
  * FutureOS needs a RAM expansion doing C3 as a 6128 does: the X-MEM's
    RAM has "the famous C3 bug"; Revaldinho's card in config 8 (ON OFF
    OFF OFF, 448 KB, bank 3 shadowing) works -- our 512K disc version
    wants config 4. On a 464 its ROM A must be at 1-7 (the ROM walk).
    Its installer renumbers the ROMs by poking fixed addresses;
    `tools/futureos/fosroms.py` does the same, byte for byte, and
    `--card` patches FutureOS for the card's older firmware (the
    docstring has every byte and why).
  * Its cross-ROM jumps (`out (c),c : jp (hl)` at &FF00/06/0C/12) fetch
    from the new ROM 1.5-2 us after the OUT: a ROM board must switch
    faster (the card's old ISR select took 2.5-4 us -- a garbled
    desktop, a freeze). Its disc loop jumps on the FDC's status byte
    (ROM B, page &FE: `in l,(c) : jp (hl)`): an illegal status (a starved
    &7E, a floating &78) derails it.
  * MAME runs FutureOS headless: the ROMs renumbered to 1-4 in the ROM
    box (`-exp ddi1 -flop D -exp:ddi1:exp rom -rom1 A ... -rom4 D`,
    cpc464 `-ramsize 576K`), `|OS` typed at EDIT (LISP_EDIT=0xBD3A), then
    `!press 47`, `!press 69`, `!press 61` -- SPACE, A, D: drive A's DIR.
    I/O taps in copies of emu/repl.lua (this session's scratchpad:
    repl-io, -fault, -low). A Z80 disassembler: ~/claude/cpc/tools/z80d.py.
  * The FlashGordon (PulkoMandy's; flashed with ROMAN 2 from disc,
    ~/claude/cpc/flashgordon, `RUN"DISC`, never under FutureOS) answers
    every ROM number 0-31, 0 and 7 only by its DIP switches, whatever a
    position holds: with it in, the card may serve nothing at 1-6.
  FutureOS's files are TFM's (~/claude/cpc/futureos): never in this
  repo. The ROM Lisp back: `tools/card.py lisp --force`, only after
  agreeing (it overwrites FutureOS).
* The Lisp's slots (2026-11-13 to -16): 0 LISPLIB2 (ROM 5), 1 LISPVM (ROM 1), 2
  LISP core (ROM 0), 3 LISPDEMO (ROM 3), 4 Parados (ROM 7), 5 LISPLIB
  (ROM 4), 6 LS AI (ROM 2), 7 LISPLIB3 (ROM 6). Another Claude session
  (the card's own work, Vortex) moved Parados from slot 2 into slot 4,
  over the core; Mike, 2026-11-13: "core in slot 2" (over a silenced
  VDOS that session can rebuild). **Agree with that session before
  using the card's port**: two on the console interleave bytes. Before:
  2 Parados, 4 the core -- the README's installation section has the
  table. All six Lisp ROMs must come from
  one build: re-flash them together. Flashed: build 14193 (0.98, the release, 2026-11-15: every slot "written", headers 09 08 read back; console 'n' sums read back equal to roms/, slots 4 and 6 unchanged -- Mike: "it works fine"; flash discs 8 and 14 hold 0.98's disc versions, read back equal to discs/; 3 and 54 keep their 0.97 labels, their files are the same); build 19680 (2026-11-14, Mike: "go ahead and flash the cpc card": 0.97 still, with the compile-file fix -- `roms/` and the release stay 1471; console 'n' read back equal to build/, slots 4 and 6 unchanged, the other session agreed first); build 1471 (0.97, the release, 2026-11-13: the core into slot 2; every slot's sum32 read back equal to `roms/`; Mike: "yes that worked" -- the 464 boots it, the demo disc's `(apfel)`); build 1944 (0.96, the release; build 31443 before it,
  the same but for the version -- 2026-11-12, evening:
  dropping library functions, lazy loading, far arrays, the fixes found
  on the hardware -- load's environment, M:'s 512-byte buffer, the RAM
  disc's errors giving the buffer back; checked on the 464 with the
  Revaldinho card: flash disc 54's HWTEST.LSP, 8 yes and 2 after a
  reset); build 28423 before it; build 1797
  before it, 0.95: the incf and 512-639 read fixes, MIDI, (basic), the
  machine layer); `roms/` is still 25063 (2026-11-07 night: version 0.9, the banner's subtitle; build 22482
  before it, checked on the 464: the compiler -- the VM ROM in slot 1 as
  ROM 1, the .FAS junk fixed,
  compile, compile-file, disassemble -- on top of build 8423's catchable
  errors, format, types, file streams (checked on the 464 through
  Parados), the extended loop, the editor's fixes, string streams,
  |symbols|, ~<). Mike keeps the CPC off: flash each build that passes
  the tests on both machines, no need to ask -- **until 2026-11-16:
  FutureOS holds the card's slots now, so ask first**. Slot 1 held the vector
  head: Mike, 2026-11-07, "the vector head can go ... use the space
  instead for common lisp". Everything may be replaced **except
  Parados and the LS AI ROM**. `tools/card.py lisp` re-flashes the six
  Lisp ROMs (it checks the CPC is off and refuses slots 4 and 6);
  `tools/card.py basic` silences the core. From the CPC (2026-11-12,
  Mike): `(basic [slot])` silences it and resets, `|BOOTLISP[,slot]`
  (library ROM 2's RSX, entry 1 of its name table) makes it ROM 0 and
  resets -- the card's `&D0 slot number` (|ROMNUM), sent from code
  copied to &4000 (mach/cpc/card.asm). MAME checks the bytes; for BASIC,
  run MAME by hand on the stock romset with LISP_EDIT=0xBD3A.
  `docs/hardware-test.txt` is the sheet of what to type on the real
  machine (and what was checked).
* **Before flash writes or a firmware flash, the CPC should be off.** Check
  with `kitloader.cpc_is_off()` (`~/git/lambdaspeak4/tools/kitloader.py`):
  two `d` readings with `/IORQ /RD /WR` all zero. Counters standing still do
  NOT mean it is off.
  **Chain writes behind `tools/card.py off &&`**: a `python -c` that
  prints cpc_is_off exits 0 either way (2026-11-16 it let a --get run
  with the CPC on). `card.py number`/`basic` check it themselves now.
* **Discs**: `tools/mkcpcdisk.py` builds a DSK and an HFE; `tools/dskloader.py`
  puts a `.dsk` in a flash slot or the drive (`--list`, `--slot N`,
  `--load N`, `--get N`). Flash disc 3 is the demo disc (`cpclisp-demo.dsk`: APFEL; Oh Mummy, there before, is in ~/claude/cpc/card-backup/slot3-ohmummy.dsk), 8 the 512K disc version, 14 the plain
  6128's, 54 the ROM version's test disc -- each byte for byte the
  one in `discs/` (2026-11-13, 0.97, read back) -- (HWTEST.LSP; 54 was a
  slideshow, Mike's to give: ~/claude/cpc/card-backup/
  slot54-slideshow-35.dsk). No slot is free. To test the disc versions
  the six Lisp ROM slots are silenced (`tools/card.py number SLOT 255`:
  2, 5, 0, 7, 3, 1 -- the core's slot was 4 before 2026-11-13) -- too many background ROMs leave the disc version's
  resident part no room ("Too many ROMs") -- and `tools/card.py lisp`
  puts them back (|BOOTLISP cannot: it is in a silenced ROM). The drive
  saves itself back into its slot when another disc is loaded: what a
  test wrote stays on that disc.
* **The Gotek serves a cached image**: after copying a disc to its stick,
  Mike must re-select it. **AMSDOS caches the catalogue** too.

## Working rules with Mike

* Concise reports; say what was verified and how.
* **Never crawl the NAS**: no `find`/`grep -r` from `/` or over all of
  `~`. Look in known places; `find <dir> -xdev` with a timeout if needed.
* GitHub: repo `lambdamikel/cpc-lisp-machine-os`, **public** since
  2026-11-07 (Mike: "make it public!"; private before). Push when work is
  committed. `roms/` holds our six ROM images, ready to use (Mike: "not
  everybody wants to make their own"): copy them from `build/` -- one
  tested build -- when a release changes, and say the build in
  `roms/README.md`. Never commit Amstrad's ROMs (the MAME romsets in
  `build/mame`) or disc images -- except `vintage/`, the Lisps of the
  day we measured against (Mike, 2026-11-17), and the two LDOS system discs the
  TRS-80 build starts from (`tools/trs80/ldos-m1.dsk`, `ldos-m3.dsk`:
  Mike, 2026-11-12, "publish them"), LS-DOS 6.3.1's (`discs/ld4-631.dsk`,
  and the FreHD base `tools/trs80m4/ls631-frehd.hdv.gz`: Mike, 2026-11-13,
  "put ldos under discs"), and our own discs in `discs/` (the
  disc versions and the hardware test discs: Mike, 2026-11-12, "add the
  hw test disks to the repo"; copy them from one tested build, and say
  the build in `discs/README.md`); `build/` is ignored. **GPL-3.0** since 2026-11-07 (`LICENSE`, Mike's
  choice, as LambdaSpeak 4), with a section 7 permission: programs
  written in CPC Lisp, and what `save`/`compile-file` make, are their
  authors' own (README, *Licence*). **Releases**: GitHub release `v0.9`
  = build 25063, the six ROMs and `cpc-lisp-0.9.zip` (the ROMs,
  `roms/README.md`, `LICENSE`); `v0.95` (2026-11-12) = build 1797, the
  same files, and the TRS-80 discs (`cpc-lisp-0.95-trs80-model1/3`,
  `.dsk` and `.hfe`, TRS-80 build 1685, replaced the same day by build 9066:
  the editor's SHIFT down-arrow S/C, `(reset)` to LDOS); `v0.96`
  (2026-11-12, evening) = ROMs build 1944, the disc versions
  `cpclisp512.dsk` (1975) and `cpclisp6128.dsk` (2538), the ROMs' test
  disc `cpclisp-hwtest.dsk`, `cpc-lisp-0.96.zip`, and the TRS-80 discs
  (`cpc-lisp-0.96-trs80-model1/3`, `.dsk` and `.hfe`, build 3059) --
  the same files as `roms/` and `discs/`; `v0.97` (2026-11-13: the
  Model 4) = ROMs build 1471 (the 464's suite 37, the 6128's file tests
  6; `(basic)` and `|BOOTLISP` default to slot 2 now), the disc
  versions `cpclisp512.dsk`, `cpclisp6128.dsk`, the TRS-80 discs
  (`cpc-lisp-0.97-trs80-model1/3`, `.dsk` and `.hfe`) and the Model 4's
  (`-model4.dsk`, `.hfe`, `-model4-frehd`) all build 475 (512K 37,
  6128 35, Model 4 30, the Model I's hwtest 8), the ROMs' test disc, the
  demo disc `cpclisp-demo.dsk` (APFEL.LSP), `cpc-lisp-0.97.zip`; `v0.98`
  (2026-11-15: fixes from the real machines -- compile-file's symbols,
  the TRS-80 editor's key line, (ed 'name) and string space, 3/8 of the
  Model I/III heap for strings, APFEL on the Model I's disc) = ROMs
  build 14193 (the 464's suite 37, the 6128's file tests 6, the same
  build by BUILD_ID), the 512K's disc 14340, the 6128's 14943 (512K 37,
  6128 35), the TRS-80 discs 14193 (the Model I's hwtest 8 yes), the
  Model 4's 14431 (30 ok), the same file names as 0.97's; `v0.99` (2026-11-18:
  FutureOS, string space on the 512K/FutureOS, the classics discs) = every
  build 990 (`BUILD_ID=990` exported through all the suites, so one
  number everywhere): the ROMs (0.98's but for the version), the disc
  versions and `cpclispfos.dsk`, the classics discs (CPC and TRS-80,
  `cpc-lisp-0.99-trs80-classics-model1/3/4`, `.dsk` and `.hfe`), the
  TRS-80 and Model 4 discs; 464 42 ok, 6128 file tests 6, 512K 42,
  plain 6128 40, Model 4 35, FutureOS 464/6128 sessions, Model I hwtest
  8; `v1.0` (2026-11-20, Mike chose the number: FutureOS itself
  `cpclispfos-n.dsk`, `cd` everywhere, the reader's `#S`, the image
  checks) = every build 1000, the same files plus `cpclispfos-n.dsk`;
  464 44 ok, 6128 file tests 8, 512K 44, plain 6128 42, Model 4 37,
  FutureOS native and island hwtest 7 yes on 464 and 6128, Model I
  hwtest 8; `v1.1` (2026-11-21: the ZX Spectrum; `(demo)` lists only
  what the machine has, in 40 columns -- the speech lines wrapped on the
  CPC) = every build 1100, 1.0's files plus `cpc-lisp-1.1-spectrum.zip`
  (the SD card's files, as `discs/spectrum/`); 464 44 ok, 6128 file
  tests 8, 512K 44, plain 6128 42, Spectrum 43 and esxtest 10+2 yes,
  Model 4 37, FutureOS native and island 7 yes on 464 and 6128, Model I
  hwtest 8, Pocket Lisp 37; `v1.2` (2026-11-23: the MSX and the PCW, Mike:
  "yes work in the release") = every build 1200, 1.1's files plus
  `cpc-lisp-1.2-msx.zip` (`discs/msx/` with LISP/ and LICENSE, as the
  Spectrum's) and `cpc-lisp-1.2-pcw.dsk`, `-pcw-classics.dsk` (31 files;
  `discs/spectrum/` gained TORUS.LSP); 464 44 ok, 6128 file tests 8,
  512K 44, plain 6128 42, Spectrum 43 and esxtest 10+2 yes, MSX 43 and
  hwtest 10 yes, PCW 43 and hwtest 10 yes on 8256 and 8512, Model 4 37,
  FutureOS native and island 7 yes on 464 and 6128, Model I hwtest 8,
  Pocket Lisp 37 -- the PCW in ZEsarUX only, said so in the notes;
  `v1.2.1` (2026-11-25: the PCW's DKTronics AY plays the notes without
  the beeper -- found in MiSTer's PCW core; Mike: "do you want to cut a
  new release fro this bugfix?") = every build 1210, 1.2's 31 files
  named 1.2.1 (the ROM headers' modification byte: `db 1,2,1`), the
  same results as 1.2's, and the MSX's hwtest (`tools/msx/msx.py -t 240
  hw.lsp`: not in the release driver) 10 yes;
  `v1.3` (2026-11-29: the TI-84 Plus -- Mike: "yes, make 1.3") = every
  build 1300, 1.2.1's 31 files named 1.3 and `cpc-lisp-1.3-ti84.zip`
  (`discs/ti84/`: the app and the AppVars, with LICENSE); in the
  emulators, by `tools/release-checks.sh` (BUILD_ID=1300): the 464's suite 44 ok, the 6128's file tests 44, the 512K 44, the
  plain 6128 42, the Spectrum 43 (with the real esxDOS: `(hwtest)` 10
  yes, `(hwtest2)` 2 yes), the MSX 43 and `(hwtest)` 10 yes, the PCW 43
  and `(hwtest)` 10 yes on an 8256 and an 8512, the Model 4 37, the TI-84
  Plus 43 and `(hwtest)` 9 yes (7 as a 48 KB calculator); on FutureOS on
  a 464 and a 6128, natively and as the firmware island, `(hwtest)` 7 yes;
  the Model I's `(hwtest)` 8 yes; Pocket Lisp 37.
  `v1.3.1` (2026-12-16: the PCW's disc on a real 8256 -- Mike: "yes
  release please") = every build 1310 (the PCW's is 31199 but for the
  version, which passed on his 8256), 1.3's 32 files named 1.3.1 and
  `pcwcopy.dsk`; the same results as 1.3's (the Spectrum's `disc`
  expectation changed: in ZEsarUX `(dir)` lists the PC's folder in its
  order, and tmpfs lists newest first since the OS upgrade of
  2026-11-30). **The Model I/III HFEs of 0.99, 1.0 and 1.2-1.3 were
  0.98's**: nothing rebuilt build/trs80/lisp-a.hfe and lisp-m3.hfe, and
  the release copied them; mach/trs80/post-build.sh makes them now.
  The PCW boot discs of 1.2, 1.2.1 and 1.3 were taken off those
  releases (Mike: they do not read a real PCW's drive).
  `v1.3.2` (2026-12-16: FutureOS itself on a real 3" drive, the
  cursors -- Mike: "make a new release when ready") = every build 1320,
  1.3.1's 32 files named 1.3.2; the same results as 1.3.1's. The drive
  fixes passed on Mike's 464 with a build before 1320, the FutureOS
  cursor with 1320 itself (from the Gotek as B: "everything checks
  out"); the TRS-80 copy cursor only in trs80gp so far.
  `tools/card.py`'s `is_ours` takes headers 00 09, 01 00, 01 01, 01 02
  and 01 03.
  A new one: `tools/release-checks.sh` runs every check above in the
  emulators (the suites, the hardware tests, Pocket Lisp; ~40 minutes,
  nothing else meanwhile); add the outgoing `roms/` images' byte sums to
  `tools/install-card.py`'s KNOWN_LISP (users without git need them to
  replace the old ROMs), refresh `roms/` from one
  tested build, bump the version (banner, ROM headers, document
  titles), tag, `gh release create` with the same files.
* Commit with the attribution lines the session gives you.
