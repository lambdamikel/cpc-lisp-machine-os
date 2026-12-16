# CPC Lisp 1.3.2 -- what is done, what is to come

*A Lisp machine for the Amstrad CPC*

Version 1.1, 2026-11-21. Ticked items are built and covered by the regression
tests in MAME on a 464 and a 6128 (`tools/test.sh`) unless they say
otherwise. `docs/hardware-test.txt` is the sheet for trying it on a real
CPC; the README says how to install the ROMs.

## The machine

- [x] Core ROM at ROM 0 replaces BASIC: the CPC boots into `LISP>`
- [x] Calls the firmware only through its vectors; knows the 464 and the
      664/6128 jump blocks apart
- [x] Starts the background ROMs itself (KL ROM WALK), so the disc ROM
      (AMSDOS, Parados) works
- [x] Five library ROMs -- four parts (library 1-3 and the demo ROM) and
      the VM ROM -- at any ROM numbers 1-6, in any order, found by
      signature and build number. Any of them may be missing; their
      functions are then undefined, and the core alone still works.
- [x] Library names cost nothing until used; functions written in Lisp are
      read from the ROM on first use (autoload)
- [x] Runs on the 464 and the 6128 in MAME, with and without a disc drive;
      the disc tests run under AMSDOS (the 6128's own, a DDI-1 on the 464)
- [x] Flashed to the LambdaSpeak 4 card (`tools/card.py`), checksums verified
- [x] The real 464 (2026-11-07, build 6078 on the LambdaSpeak 4 card):
      boots to `LISP>`, speech and singing, PlayCity, disc through Parados,
      ESC, and `(fib 17)` in about 13 s -- as in MAME
- [ ] `|LISP` from BASIC, with the core at a ROM number other than 0: built
      in, not tried yet
- [x] The 664/6128 firmware (BASIC 1.1) on the real 464 (2026-11-07,
      build 22482): floats through its maths package, the line editor,
      ESC, the compiler, Parados -- and the RAM disc `M:` on a RAM
      expansion, under the 1.0 firmware too
- [x] A real 6128 (2026-11-17): the 512K version under FutureOS --
      `(hwtest)` 7 yes, the demos (`mach/futureos`). The ROMs and the
      other disc versions not yet tried there
- [ ] A real 664: not tried
- [x] Under FutureOS (`mach/futureos`, 2026-11-17): started from its
      desktop, `(reset)` back to it -- a firmware island running the 512K
      version, files through the disc ROM (AMSDOS, Parados, VDOS). MAME:
      hwtest 7 yes
- [x] Under FutureOS on the real 464 and 6128 (2026-11-17): FutureOS in
      the card's slots; on the 464 Revaldinho's card in configuration 8,
      Parados and the card's drive as A; on the 6128 configuration 0,
      the card on its 664/6128 firmware, the disc on the Gotek as A.
      `(hwtest)` 7 yes, `(rose)`, `(reset)` to the desktop. The lower
      ROMs of the 464, 664 and 6128 found (the 664's untried); the
      screen's geometry set and given back
- [ ] Under FutureOS with a Vortex-format disc on the 464's drive E
      (VDOS): FutureOS hung loading `LISP.64K` there (the card's side;
      its drive E fixes are in lambdaspeak4 40b0fc3, and on the 6128 the
      native version loads from E)
- [x] On FutureOS itself (`mach/fos`, 2026-11-19/20, in 1.0): no
      firmware -- the images loaded through FutureOS's own loader (LADE_N)
      from any FutureOS drive and checked, files through TEISI/SIDIR/EWEG,
      text through PR_2, our own keyboard scan, graphics and sound, the
      lower ROM's maths; Lisp's expansion blocks taken only where XRAM
      says free and marked there (`M:` outlasts the desktop). Passed on
      the real 6128 (from the Gotek's A and the card's E) and 464 (the
      card's drive as A)
- [ ] Under FutureOS as a task beside others (FutureOS has preemptive
      multitasking; TFM's description of the task interface)

## The language (Common Lisp syntax and semantics where they fit)

- [x] Lisp-2: functions and values apart, `#'`, `funcall`, `apply`
- [x] Lexical closures; special (dynamic) variables with `defvar`,
      `defparameter`, `defconstant`
- [x] Proper tail calls: tail-recursive loops run in constant stack
- [x] `defmacro`, backquote with `,` and `,@`, `macroexpand`, `macroexpand-1`
- [x] Lambda lists: `&optional` (defaults, supplied-p), `&rest`, `&body`,
      `&key` (defaults, `((:keyword var))`, unknown keys ignored), `&aux`,
      destructuring
- [x] `block`, `return-from`, `return`, `catch`, `throw`, `unwind-protect`
      (its cleanups run however the form is left: a throw, an error, ESC)
- [x] `flet`, `labels`
- [x] `setf` on `car` `cdr` `first` `rest` `second` `cadr` `nth`
      `symbol-value` `symbol-function` `symbol-plist` `get` `char` `aref`
      `svref`, and on variables; `incf`, `decf`, `push`, `pop` on places
- [x] Integers are 15 bits (-16384..16383); a result that overflows becomes a
      float, so `(* 200 200)` is `40000.0`; `round` takes halves to the
      even integer, as CL
- [x] Floats: the firmware's 5-byte reals, about nine digits
- [x] Errors print a message and the object and return to `LISP>`; the stack
      is checked for overflow
- [x] Errors can be caught: `ignore-errors`, `handler-case`; `error` with a
      format string, `warn`, `assert`
- [x] ESC breaks any running program, including loops over circular lists
- [x] Mark-and-sweep garbage collector; about 6400-6660 cells of 4 bytes, 512
      symbols, strings and vectors in a compacted block space
- [x] Multiple values: `values`, `multiple-value-list` (built in),
      `multiple-value-bind`, `nth-value`, `multiple-value-call`,
      `multiple-value-prog1`, `multiple-value-setq`, `values-list`; `floor`
      `truncate` `round` `ceiling` return the remainder too, and the REPL
      prints every value
- [x] `defstruct` (`:conc-name`, `:constructor`, `:predicate`, `:copier`,
      slot defaults; accessors work with `setf`; instances print as
      `#S(POINT 1 2)`), `copy-structure`, `type-of`, `typep`
- [x] Hash tables: `make-hash-table` (`:test` `eq` `eql` `equal`, `:size`),
      `gethash` (two values, `setf`), `remhash`, `clrhash`, `maphash`,
      `hash-table-count`, `hash-table-p`, `sxhash`
- [x] `defsetf`: `setf` on places the library or the user defines
- [ ] `*print-case*` (all output is upper case, as in CL)

### Data types

- [x] Integers, floats, symbols, keywords, conses and lists, strings,
      characters, vectors (one-dimensional), structures, hash tables,
      closures, compiled functions, built-in functions

### The reader and printer

- [x] `'` `` ` `` `,` `,@` `#'` `#(...)` `#\a` (and `#\Space` `#\Newline`
      `#\Tab` `#\Return` `#\Linefeed` `#\Page` `#\Backspace` `#\Escape`
      `#\Rubout` `#\Nul`), `#x` `#b`, strings with `\` escapes, `;` and
      `#| |#` comments, dotted pairs
- [x] Symbols are upcased; `prin1` writes what `read` reads back

### The REPL

- [x] `*`, `**`, `***`: the last three values printed
- [x] Line editor: `)` shows its `(`, an unmatched one beeps;
      continuation lines are indented Lisp-style; TAB; cursor up brings back
      the last line; SHIFT + arrows and COPY as on the CPC
- [x] Function editor: `(ed 'name)` shows a definition pretty-printed on a
      full screen; COPY or CTRL-S reads it back, ESC leaves it; `(ed)`
      reopens the last text. SHIFT + up/down a page, CTRL + up/down the
      top/bottom, CTRL + left/right the start/end of a line

## Built-in functions

### Core ROM: special forms

`quote` `function` `lambda` `if` `when` `unless` `cond` `case` `and` `or`
`progn` `prog1` `setq` `setf` `incf` `decf` `push` `pop` `let` `let*`
`flet` `labels` `defun` `defmacro` `defvar` `defparameter` `defconstant`
`block` `return-from` `return` `catch` `throw` `dolist` `dotimes` `%loop`
`declare` `the` `unwind-protect` `multiple-value-list`

### Core ROM: functions

- **Lists:** `car` `cdr` `first` `rest` `second` `third` `caar` `cadr` `cdar`
  `cddr` `caddr` `cdddr` `cons` `list` `list*` `append` `length` `nth`
  `nthcdr` `last` `rplaca` `rplacd`
- **Functions:** `mapcar` `mapc` `apply` `funcall`
- **Predicates:** `null` `not` `atom` `consp` `listp` `symbolp` `numberp`
  `integerp` `stringp` `characterp` `functionp` `keywordp` `vectorp` `eq`
  `eql` `equal`
- **Numbers:** `+` `-` `*` `1+` `1-` `truncate` `floor` `mod` `rem` `abs`
  `max` `min` `<` `>` `<=` `>=` `=` `/=` `zerop` `plusp` `minusp` `evenp`
  `oddp` `random`
- **Symbols:** `symbol-name` `symbol-value` `symbol-function` `symbol-plist`
  `set` `boundp` `fboundp` `makunbound` `fmakunbound` `get`
- **Characters, strings, vectors:** `char-code` `char` `string`
  `aref` `svref` `elt`
- **Evaluation:** `eval` `macroexpand` `macroexpand-1`
- **System:** `gc`, and the variables `*standard-output*`, `*` `**` `***`

### Library ROM 1

- **Text screen:** `cls` `mode` `locate` `pen` `paper` `ink` (with a second
  colour, flashing) `border` `reset` `window` (BASIC's WINDOW) `tag` (text
  at the graphics cursor) `transparent` `flash-speed` (SPEED INK)
  `text-cursor` (POS and VPOS)
- **Graphics:** `plot` `plotr` `draw` `drawr` `move` `mover` `test` `testr`
  `origin` `clg` `graphics-pen` `graphics-paper` `xpos` `ypos`, and
  `circle` `disc` (filled) `box` `fill-box` `ink-mode` (0 normal, 1 XOR,
  2 AND, 3 OR, as BASIC 1.1's) `flood-fill` `symbol` (user-defined
  characters 240-255)
- **Sound:** `sound` (channels, period, duration, volume, envelopes, noise:
  BASIC's SOUND), `envelope` (ENV) `tone-envelope` (ENT, negative number
  repeats) `release` `sound-check` (SQ) `sound-hold` `sound-continue`
- **Turtle graphics:** `forward` `back` `left` `right` `pen-up`
  `pen-down` `home` `set-position` `set-heading` `turtle-position`
  `heading` (native, a sine table, positions to 1/256)
- **Keys, time, the machine:** `inkey` `wait-key` `key-down-p` `joystick`
  `frame` `time` `peek` `poke` (all 64 KB of RAM: `#xC000` reads as a
  float, which addresses take)
- **Strings:** `string-upcase` `string-downcase` `string-capitalize`
  `char-upcase` `char-downcase` `string-trim` `string-left-trim`
  `string-right-trim` `make-string` `parse-integer` `nreconc`
- **String comparisons** (strings, symbols or characters; the index where
  they differ, as in CL): `string=` `string/=` `string<` `string>`
  `string<=` `string>=` `string-equal` `string-not-equal` `string-lessp`
  `string-greaterp` `string-not-greaterp` `string-not-lessp`
- **Characters:** `code-char` `char=` `char/=` `char<` `char>` `char<=` `char>=`
  `char-equal` `char-not-equal` `char-lessp` `char-greaterp`
  `char-not-greaterp` `char-not-lessp` (any number of arguments),
  `alpha-char-p` `upper-case-p` `lower-case-p` `both-case-p`
  `alphanumericp` `graphic-char-p` `digit-char-p` `digit-char`
- **Printing to and from strings:** `pprint` `prin1-to-string`
  `princ-to-string` `read-from-string`
- **Input and output, with a stream argument** (`lib/streams.asm`; the
  screen and keyboard, or a file): `print` `prin1` `princ` `terpri`
  `write-char` `write-string` `write-line` `fresh-line` `pprint`; `read`
  `read-line` `read-char` `read-char-no-hang` `peek-char` `unread-char`
  `listen`, with `eof-error-p` and `eof-value`; `write`
- **Function editor:** `ed`
- **Files** (through the firmware's cassette vectors, so with any disc ROM;
  tested with AMSDOS in MAME, tape not tried): `load`, `save` (what you
  defined, or the symbols named, pretty-printed), `dir`, `delete-file`
- **RAM disc** on a 6128: drive `M:` in the second 64 KB, for `load`,
  `save`, `(dir "m:")` and `delete-file`; it survives a reset, not a
  power-off. On a 464 an `M:` name says there is none.

### Library ROM 2

- **Floats:** `/` `round` `ceiling` `float` `floatp` `sqrt` `exp` `sin` `cos`
  `tan` `log` `atan` `expt` and the constant `pi`
- **Output:** `format` to `t`, `nil` or a stream, with CL's directives: `~A` `~S`
  `~D` `~B` `~O` `~X` `~R` (radix, words, ordinals, Roman) `~F` `~E` `~G`
  `~$` `~C` `~P` `~%` `~&` `~|` `~~` `~T` `~*` `~?` `~{~}` `~[~;~]` `~(~)`
  `~^` `~<~>` and `~` newline, with parameters (`V`, `#`, `'c`) and the
  `:` `@` modifiers. The CPC has no `~` key: it is **CTRL + 2**
  (the firmware's own key table; in MAME, Right Alt + 2)
- **Sorting:** `sort`, `stable-sort` (lists and vectors, `:key`)
- **Lists:** `member` `assoc` `rassoc` (with `:test`, `:test-not`, `:key`),
  `reverse` `nreverse` (lists, strings, vectors)
- **Sequences:** `find` `position` `count` `remove` `delete` `substitute`
  `nsubstitute`, each with `-if` and `-if-not`: lists, strings, vectors;
  `:test` `:test-not` `:key` `:start` `:end` `:from-end` `:count`
- **Conversion:** `coerce` (to `list`, `vector`, `string`, `character`,
  `float`)
- **Bits:** `logand` `logior` `logxor` `lognot` `ash`
- **Multiple values:** `values`
- **Vectors:** `make-array` (`:initial-element`) `vector`
- **Structures and hashing:** `copy-structure` `gethash` `remhash` `sxhash`
  (and the `%` functions `defstruct` and the hash tables use)
- **Symbols, system:** `gensym` `intern` `remprop` `room`
- **The LambdaSpeak card:** `say` (DECtalk; it sings too) `speech-stop`
  `speech-voice` `speech-rate` `speech-volume`; PlayCity: `playcity`
  `pc-tone` (six channels) `pc-off`

### Library ROM 3: written in Lisp

Read from the ROM the first time each is used. The sequence functions take
lists, strings and vectors, and `:test`, `:test-not`, `:key` (and
`:count` for the removes).

- **Sequences:** `remove-duplicates` `delete-duplicates` `search`
  `subseq` `copy-seq` `concatenate` `fill` `map` `reduce` (`:key`
  `:from-end` `:initial-value`) `every` `some` `notany` `notevery` (any
  number of sequences)
- **Lists:** `identity` `complement` `nconc` `copy-list` `make-list`
  `butlast` `acons` `pairlis` `subst` `member-if` `member-if-not`
  `assoc-if` `rassoc-if` `mapcan` `maplist` `adjoin` `union`
  `intersection` `set-difference` `subsetp`
- **Numbers:** `expt` `gcd` `signum`
- **Questions:** `y-or-n-p` `yes-or-no-p`
- **Errors:** `error` `warn` `assert` `ignore-errors` `handler-case`
- **Files as streams:** `open` `close` `with-open-file` `probe-file`
- **Music:** `note` (`'c4` is middle C, 239, `'a4` 440 Hz, 142 -- the AY
  runs at 1 MHz; `#` sharp, `B` flat), `play` (a list of notes, `R` a rest, `(G4 40)` a
  longer one)
- **Macros:** `pushnew` `psetq` `do` `do*`; the variable `*features*`
- **Multiple values:** `multiple-value-bind` `nth-value`
  `multiple-value-call` `multiple-value-prog1` `multiple-value-setq`
  `values-list`
- **Structures, hash tables, types:** `defstruct` `defsetf`
  `make-hash-table` `clrhash` `maphash` `hash-table-count`
  `hash-table-p` `hash-table-test` `type-of` `typep` (compound types:
  `or` `and` `not` `member` `eql` `satisfies` `mod`, ranges) `deftype`
  `check-type` `typecase` `etypecase`

### The demo ROM

- **`loop`**, simple and extended (its expander native), `loop-finish`,
  `endp`
- **String streams:** `with-output-to-string` `make-string-output-stream`
  `get-output-stream-string` `with-input-from-string`
  `make-string-input-stream` `streamp` `input-stream-p` `output-stream-p`
  `open-stream-p`
- What compiled code calls for `catch`, `throw`, `unwind-protect` and some
  `setf` places (`%catch`, `%set-aref`...)
- **The demos:** `(demo)` lists them: `shapes` `rose` `spiral` `moire`
  `bounce` `sierpinski` `sketch` `koch` (the Koch snowflake) `tree` `tune`
  `talk` `sing` `chords` (PlayCity) `hanoi` `queens` `primes` `fact` --
  each machine's list only what it has, in 40 columns (since 1.1: the
  speech lines wrapped on the CPC). They are Lisp text in the ROM, read when first called, so `(ed 'rose)`
  shows one.

### The VM ROM

`compile` `compile-file` `disassemble`, and the machine that runs
compiled code (`docs/design.md` describes both)

## Tools

- [x] `tools/build.sh`: the six ROMs, and MAME romsets with the core at ROM 0
- [x] `tools/bootstrap.py`: the compiler compiled by itself, for the VM ROM;
      `tools/mklib.py`: the library ROMs' symbol tables
- [x] `tools/test.sh`: 34 regression tests, on a 464 or a 6128
- [x] `tools/run.sh`: type a file at the REPL in MAME; screenshots,
      timings, an instruction profile (`tools/profile.py`)
- [x] `tools/mame.sh`: a MAME window to play in, with a disc
- [x] `tools/card.py`: the ROMs onto the LambdaSpeak 4 card
- [x] `BUILD_ID=n tools/build.sh`: a fixed build number, so two builds can
      be compared byte for byte; `MACH=<machine>` picks `mach/<machine>/`

## Still to come, in this order

1. [x] **The real 464**: it all checks out (2026-11-07)
2. [ ] **Speed**
   - [x] Arguments that are constants or variables skip `eval`; `+` `-`
         and comparisons have a fast path for two integers; ESC is checked
         once per function body; plain lambda lists are bound straight
         from the stack. Together: `(fib 17)` 1103 → 641 frames, `sort` ~7×
   - [x] ESC: a tap that falls inside a garbage collection is caught too
   - [x] `funcall` without building an argument list (28% faster on a
         built-in, 11% on a closure)
   - [x] `apply`, `mapcar`, `funcall` (as a function) and the library's
         calls (sort's predicate, `:test`, `:key`) lay calls out on the
         stack: no argument lists. Closures through `mapcar` a third
         faster, builtins twice, `apply` of a lambda 3.3x, `sort` 40%;
         a multiply that stops when the smaller factor runs out
   - [x] The compiler (below): 3-9x on compiled code
   - [ ] More from the profiler (the ROMs are nearly full: the core has
         10 bytes free, the VM ROM 574)
   - [x] `pprint` fills data -- a list that is not a call, and anything
         quoted -- as many to a line as fit: saved data a third the size
   - [x] `do` expands to special forms only (it used `psetq`, a macro,
         expanded again on every pass): loops with `do` 4-5x faster
   - [x] A macro call keeps its expansion (displacing macros): a user
         macro in a loop 2.4x faster
3. [x] **The 6128's extra 64 KB**: a RAM disc, drive `M:`
4. [ ] **More Common Lisp**
   - [x] `string<` `string>` `string-equal` and the other string comparisons;
         `char=` `char<` `char-equal` and the other character comparisons;
         the character predicates
   - [x] More strings: `string-trim` (left, right), `string-capitalize`,
         `make-string`; `search`, `position`, `find` on strings
   - [x] `coerce`
   - [x] `:test`, `:test-not` and `:key` on `member`, `assoc`, `rassoc`,
         `remove`, `find`, `position`, `count` and the rest; the sequence
         functions on lists, strings and vectors; `map`, `remove-duplicates`,
         `substitute`, `fill`
   - [x] `:start`, `:end`, `:from-end`, `:count` on find, position, count,
         remove, delete, substitute (native now: 4-14x faster)
   - [x] Multiple values
   - [x] `defstruct`, hash tables, `defsetf`, `type-of`, `typep`
   - [x] Errors can be caught (`ignore-errors`, `handler-case`);
         `unwind-protect`'s cleanups run on errors and ESC too
   - [x] `format`: all of CL's directives, `~<...~>` justification too
   - [x] Files as streams: `open`, `close`, `with-open-file`,
         `probe-file`; every printer and reader (and `format`) takes a
         stream; an input and an output file at once (block space is 11/64
         of the heap now, room for both buffers)
   - [x] The extended `loop`: `for` (in, on, across, from/to/below/
         downto/by, =/then, hash-keys), `with`, `repeat`, `while`,
         `until`, `collect` `append` `nconc` `sum` `count` `maximize`
         `minimize` (`into`), `do`, `when`/`if`/`unless`/`else`/`and`,
         `return`, `always` `never` `thereis`, `initially` `finally`,
         `named`, destructuring -- expanded by native code (the demo
         ROM) once
   - [x] String streams (`with-output-to-string`,
         `with-input-from-string`, `make-string-output-stream`...) and
         `*standard-output*` (printers without a stream, `format t`)
   - [x] `|...|` and `\` in symbols; `prin1` puts bars round a name that
         needs them (and `make-array` moved to library ROM 2 for room)
5. [x] **More graphics and sound**: circles, discs, boxes, XOR drawing,
       text windows, text at the graphics cursor, envelopes, the sound
       queue, notes and `play`, joystick, `peek`/`poke`
   - [x] Turtle graphics, native; the Koch snowflake and a tree in the
         demos
   - [x] PlayCity's six channels (on the card: `(playcity t)`), checked
         in MAME by recording and measuring the notes; LambdaSpeak speech
         and singing (`say`)
   - [x] User-defined characters (`symbol`, 240-255) and `flood-fill`
         (a paint bucket of its own: the 464's firmware has no fill)
6. [x] **A demo ROM** with example programs: `(demo)` lists them --
       pictures (shapes, a rose in floats, a spiral, XOR moire, a bouncing
       ball, the chaos game, a sketcher on the cursor keys), Ode to Joy,
       Hanoi, n queens, a sieve, 20!
7. [x] **A reference manual**: `docs/reference.md` -- every function, form
       and macro, the editors' keys, the differences from Common Lisp;
       a tutorial (`docs/tutorial.md`), the design (`docs/design.md`), and
       how to install the ROMs (the README)
8. [x] **A byte-code compiler**: `compile`, `compile-file`,
       `disassemble` -- the VM ROM (lib/vm.asm, the sixth ROM) runs the
       code; the compiler (lib/compiler.lsp) is compiled by itself at
       build time (tools/bootstrap.py) and runs from that ROM too
   - [ ] `save` of compiled functions; `ed` of them
9. [ ] Later, maybe: `*print-case*`
10. [ ] **Other Z80 machines** (Mike, 2026-11-11), in this order: the
        TRS-80 Model I and III with X-MEM/80, the ZX Spectrum
        128/+2/+3, the TRS-80 Model 4, MSX1, the TA alphatronic PC and
        the Sharp MZ-700 (these two need banked memory added), and the
        NABU PC (Mike, 2026-11-17: much like the MSX1 -- the same
        TMS9918A video and AY-3-8910 sound)
    - [x] The machine layer: everything CPC-specific in `mach/cpc/`
          behind an interface (`mach/README.md`); the CPC's ROMs byte for
          byte what they were (2026-11-11)
    - [x] TRS-80 Model I with X-MEM/80, in trs80gp (branch `trs80`,
          `mach/trs80/README.md`): the language, compiler, editors,
          floats (through the ROM), files and `dir` through LDOS,
          graphics in blocks, sound on the cassette port, the demos;
          speech through Talker/80; the RAM disc `M:` in X-MEM/80's
          spare pages, `delete-file`; `flood-fill`; the images
          compressed onto one Model I disc; `(time)` from LDOS's ticks;
          MIDI through MIDI/80 (2026-11-12)
    - [x] The Model III, real, with X-MEM/80, Talker/80 (speech and
          singing) and MIDI/80 (2026-11-12)
    - [x] The Model I, real, with X-MEM/80 (2026-11-12, from the HxC: it
          runs; the clock, (sleep 2) 675 the first time -- the definition
          read too)
    - [x] On the Model I: MIDI/80 and sound
    - [x] On the Model I: Talker/80, with its U1 reprogrammed
          (Talker80-decoder-xmem.jed: the original decoder answers
          X-MEM/80's ports 64-67 too)
11. [x] **MIDI** (Mike, 2026-11-12): `midi-note`, `midi-program`,
        `midi-control`, `midi-panic`, `midi-out`, `midi-off`, `sleep`,
        and the `(midi-tune)` demo -- the LambdaSpeak card's MIDI mode
        on a CPC, MIDI/80 on a TRS-80; the bytes checked in MAME
        (test/card.lsp) and trs80gp; `(midi-tune)` heard on the real 464
        through the card (2026-11-12); MIDI/80 not tried yet
12. [x] **CPC Lisp from disc** (Mike, 2026-11-12): with a **512K
        expansion** (`mach/cpc512`: the six images in the expansion's
        banks, the compiler, a RAM disc of 399 KB) and on a **plain
        6128** (`mach/cpc6128`: no compiler, no RAM disc); both checked
        on the real 464 with Revaldinho's 512K card in DIP configuration
        4 (`HWTEST.LSP` on their discs, all yes)
13. [x] **More memory for programs** (Mike, 2026-11-12: "can some of the
        extra memory ... be used for lisp programs?"):
    - [x] Library functions dropped when the cells run out, read in again
          when next called (every version)
    - [x] `(load "big" :lazy t)`: a program's functions read from the file
          when first called, dropped like the library's; CL's
          `file-position`
    - [x] Far arrays on the RAM disc: `make-far-array`, `far-array`,
          `far-ref`, `far-length` (ROMs, 512K, TRS-80)
    - [x] Checked on the real 464: the 512K disc version and the ROMs
          with Revaldinho's card (the test discs in `discs/`)
    - [x] TRS-80, real (the Model III with X-MEM/80, 2026-11-12): far
          arrays, lazy loading, the RAM disc past 256 KB -- with X-MEM/80
          in its 16 KB mode (in 32 KB mode it has 16 page numbers, and
          the RAM disc keeps to 112 KB since)
    - [ ] A write error inside `%catch-errors` (`ignore-errors`,
          `handler-case`) -- a full disc -- leaves the output file marked
          open until toplevel, so every later `open` in the same form
          fails; save's and putc's error paths could abandon it first
    - [x] More string space on the 512K version and under FutureOS
          (2026-11-18): a disc file's 2 KB buffer is in the expansion,
          not in string space (the RAM disc gives up 16 KB for it)
    - [ ] Maybe: a faster fill for `make-far-array` (each byte goes
          through the RAM disc's putc: 390 KB took minutes); the 512K
          card's shadow modes (skip the missing bank 3); far arrays
          beyond 65535 elements; more string space still -- symbols'
          names stay for good once read (a symbol nothing refers to,
          with no value, function or plist, could go)
14. [ ] **The TRS-80 Model 4, native** (Mike, 2026-11-12: next, before the
        Spectrum). Mike's machine: a Model 4 (not 4P/4D), 128 KB, LS-DOS
        6.3.1, a FreHD, Ian Mavric's "Improved Grafyx" board.
    - [x] In trs80gp (branch `trs80m4`, 2026-11-13,
          `mach/trs80m4/README.md`): six images in slots of the three
          32 KB banks (parts at &8000 or &C000: LIB_MIXED, liborgs), a
          resident part at &2600 (banks, the LS-DOS gate, the jumpblock,
          a clock task), the Lisp's RAM in the lower 32 KB beside
          LS-DOS -- about 1900 cells, 2.7 KB of strings; 80 x 24 text in
          map-2 windows; floats through the Model III ROM in map-0
          windows (a 4P without it says so); files through LS-DOS 6's
          SVCs; graphics on the hi-res board, 640 x 240 (`hires.asm`);
          the speaker; BREAK. The suite passes in trs80gp
          (`tools/trs80m4/test.sh`, `test/*.trs80m4.out`,
          `test/skip.trs80m4`); `mach/trs80m4/hwtest.lsp` 8 yes
    - [x] The discs (2026-11-13, Mike: "a FreHD version and a Gotek /
          HxC version"): `lisp-m4.dsk` and `.hfe`, and `lisp-m4.hdv`, a
          bootable LS-DOS 6.3.1 hard disc for the FreHD's menu
          (`tools/trs80m4/mkhdv.py`); hwtest 8 yes from both in trs80gp.
          In `discs/`, with LS-DOS 6.3.1's own disc (Mike: "put ldos
          under discs")
    - [x] On the real Model 4 (2026-11-13): the FreHD menu, LISP loads
          -- then a black screen: bit 1 of &83 is the Grafyx's "no
          text". Fixed (0); trs80gp -gt -gg -gc show the text
    - [x] On the real Model 4 (2026-11-13, Mike): hwtest 8 yes from the
          FreHD (build 25495) with the Improved Grafyx -- the text over
          the graphics; the editor works, F1 confirms. Asked for and
          added: F2 delete, F3 backspace, the SHIFT down-arrow table in
          the Model 4's docs (CTRL , is no `[` under LS-DOS)
    - [x] The classics disc (Mike, 2026-11-17: "ELIZA or symbolic
          differentiation, classic Lisp programs"): ELIZA, deriv, the
          animal game that learns, Lisp in Lisp, Life, tic-tac-toe
          (minimax, alpha-beta), SICP's Huffman codes -- `examples/`,
          `cpclisp-classics.dsk` and the TRS-80s' data discs; MAME's
          464 and 6128 (`test/classic*`), trs80gp's Model I and Model 4
    - [x] The Apfelmaennchen (Mike: "can you add an appleman program",
          and for the CPC in mode 2): `examples/apfel.lsp` on the CPC
          discs and the Model 4's -- fixnums times 64, coarse to fine,
          compiled where there is a compiler (11 min on a 464). On the
          way: fill-box on the Model 4 left every fifth pixel row out
          (it stepped 2 units, a CPC row): M_NEXTY steps there
    - [x] On the real Model 4 (2026-11-13, Mike): `(tune)` on the
          speaker, `(say)` through Talker/80, the graphics -- "the
          graphics are nice"
    - [x] On the real Model 4 from the HxC (2026-11-13, Mike: "all
          worked! from the hxc"): LS-DOS booted from a built-in floppy
          drive, `SYSTEM (DRIVE=2,ENABLE)`, `cpclisp4_JV3.hfe` as drive
          :2, `LISP` -- after the HxC's settings were back at their
          defaults (all "Auto")
    - [x] Build 31726 on the real Model 4 (2026-11-13, Mike: "all
          checks out"): the FreHD image with only drive :0, the HxC as
          :6 through the floppy driver
    - [x] `disc` on the Model 4 (2026-11-13): it drew only the CPC's
          even y rows, and every sixth pixel row stayed dark; a row is
          drawn once, at its lowest y (`M_NEXTY`). Build 2554, on Mike's
          Model 4: "check out round now"
    - [ ] On the real Model 4: MIDI through MIDI/80 -- the only thing
          not tried
    - [ ] More room: the heap in the upper 32 KB and the code in the
          lower (OPREG's bit 6 puts banks 1 and 2 there) would about
          double it -- the core's "a SUBR is at &C000 and up" tests,
          interrupts with LS-DOS's low memory out, the ROM's RAM at
          &4000
    - [ ] No compiler (no seventh slot), no RAM disc yet
15. [ ] **The ZX Spectrum +2A with DivMMC** (`mach/spectrum/`, branch
        `spectrum`; its README has the user's side; released in 1.1,
        2026-11-21). Mike's is a +2A or
        +2B (black, "128K ZX Spectrum +2", the tape keys' symbols on the
        case: his photo, 2026-11-21) -- the +3's design without the drive.
    - [x] The emulator: ZEsarUX 13.0, headless and scripted over its
          remote protocol (`tools/spectrum/zx.py`, `test.sh`); MAME has
          no DivMMC
    - [x] The six images in banks 0, 1, 3, 4, 6, 7 -- the compiler
          included; the machine layer in the DivMMC's RAM (pages 14, 15,
          seen at &2000 only while a routine runs); a resident part at
          &5D00; IM 2
    - [x] The console (40 columns, a font of our own), the keys (our own
          scan), graphics with colour pens (the attributes), sound on the
          AY (three channels, queues), files through esxDOS, floats (+ -
          * / rounded here, the functions by the ROM's calculator), the
          RAM disc `M:` and far arrays in the DivMMC's free pages
    - [x] `LISP.TAP` and its loader (esxDOS's tape emulation, or a tape);
          loads and starts in ZEsarUX through the +2A's Loader
    - [x] The suite in ZEsarUX: 43 ok (`test/*.spectrum.out` where the
          Spectrum differs: memory, AMSDOS's messages, the CPC's own
          natives); `(hwtest)` 10 yes
    - [x] With the real esxDOS 0.8.5 in ZEsarUX (`tools/spectrum/
          esxtest.sh`, an SD card image by `mkmmc.py`): LISP.TAP from the
          NMI browser (ENTER, from esxDOS's 48 BASIC), from a folder,
          `(hwtest)` 10 yes, `(quit)` a real reset, `(hwtest2)` 2 yes; no
          interrupt inside an esxDOS call (breakpoints). It found
          `(quit)` hanging (the page dropped under its own code) and the
          loader taking the +2A for a 128 under esxDOS; a 128 in ZEsarUX:
          `(hwtest)` 10 yes
    - [x] **On Mike's +2A** (2026-11-21, build 362, `discs/spectrum/`):
          a DivMMC with esxDOS 0.8.5; `LISP.TAP` from a folder on the SD
          card by the NMI browser, `(hwtest)` 10 yes, the keys,
          `(tune)`, `(rose)` -- "this all works"
    - [x] Sound: the FutureOS port's firmware sound manager on the AY
          (envelopes, rendezvous, holding), periods scaled 227/128
    - [x] MIDI out of the RS232/MIDI socket: bit 2 of the AY's port A,
          31250 baud, the +2A ROM's own way (ROM 1, &1DAD) -- untried on
          the machine: the socket is a 6-pin BT one at RS232 levels, so
          it needs an adapter (a transistor, resistors) to a MIDI DIN
          socket -- later (Mike, 2026-11-21)
    - [ ] Not yet: the joystick; `symbol`; a `(sketch)` for the Spectrum
          in the demos
    - [ ] More room: ~1800 cells and 5 KB of strings (the 128 KB holds
          the six images; the Lisp's RAM is what 32 KB leaves after the
          screen and the tables)
    - [ ] Untried: a 128 or grey +2 (the loader tells them apart: no
          &1FFD); esxDOS's own tape emulation (ZEsarUX's tape traps
          loaded it)

16. [ ] **The MSX1 with a memory mapper** (`mach/msx/`, branch `msx`,
        2026-11-22; merged into main the same day, released in 1.2,
        2026-11-23; its README has the user's side). Mike's Toshiba
        HX-10 and Philips VG-8020, an MSX SD Mapper & Megaram 512 KB
        (switches ON and MP) with Nextor 2.1.0.
    - [x] The emulator: openMSX, headless (`tools/msx/msx.py`, `test.sh`:
          a Tcl script in step with the emulation), the HX-10's own ROM
    - [x] `LISP.COM` from MSX-DOS 2 reads `LISP.IMG` into eight mapper
          segments; the images at &C000 in page 3, DOS's segment there
          only inside DOS and ROM calls; machine pages A and B at &8000;
          2899 cells
    - [x] Screen 2 (40 columns, colour graphics), our own key scan, sound
          on the PSG (the firmware's sound manager), floats by the
          Math-Pack (called with the interrupts on), files through DOS 2,
          the RAM disc `M:` and far arrays in the segments left
    - [x] The suite in openMSX: 43 ok; `(hwtest)` 10 yes
    - [x] **On Mike's HX-10** (2026-11-22): `(hwtest)` 10 yes, the keys,
          the demos, sound, `(quit)` to DOS; build 7971 with ESC seen
          during float code; **on his VG-8020** build 11262 (GRAPH as a
          second SHIFT)
    - [ ] `M:` lasts only while Lisp runs (DOS frees the segments): no
          `(hwtest2)`
17. [ ] **The Amstrad PCW 8256/8512** (`mach/pcw/`, branch `pcw`,
        2026-11-23; merged into main the same day, released in 1.2; its
        README has the user's side). Mike has no PCW yet (a Gotek is on
        his wish-list): emulator only.
    - [x] The emulator: ZEsarUX 13, `--machine PCW8256/8512`, headless
          (`tools/pcw/pcw.py`, `test.sh`); MAME's pcw needs MCU ROMs we
          do not have
    - [x] A boot disc of its own, no CP/M: our boot sector, loader and
          resident part on track 0, `LISP.IMG` (the six images, pages A
          and B) into blocks 8-15; 6499 cells
    - [x] 90 x 32 characters by the roller RAM, the keyboard at block 3's
          &3FF0, graphics on 720 x 256 (one unit a pixel across, rows by
          `M_NEXTY`, a fast line), our own uPD765 routines on CP/M's file
          system, floats by our own maths, sound on the beeper (and a
          DKTronics AY), the RAM disc `M:` (47 KB on an 8256, 303 on an
          8512)
    - [x] The suite in ZEsarUX: 43 ok; `(hwtest)` 10 yes on both
    - [x] MiSTer's PCW core (Mike's MiSTer, 2026-11-25): it boots and
          runs, `(hwtest)` passes; `(tune)` on its DKTronics AY (*DKTronics I/F* on in the
          menu) with the beeper buzzing over it -- since 1.2.1 the
          notes leave the beeper alone when the AY answers
    - [x] **On a real PCW** (Mike's 8256, 2026-12-15/16, from a 3" disc
          PCWCOPY wrote): the boot from the 3" drive, the FDC's polled
          transfers -- after two fixes (fdc.asm: the motor's spin-up, the
          motor kept on through a whole transfer) --, typing at the REPL;
          `(hwtest)` 10 yes (build 31199, `discs/pcw/`); `(quit)`'s
          reboot; `(tune)` on the beeper; ESC (STOP) breaks a program;
          the keys (every one Mike tried; the tables are MAME's UK
          layout)
    - [ ] Still to try on a real PCW: a drive B (ZEsarUX has one
          drive; Mike's 8256 has none -- a Gotek some day)
18. [x] **The TI-84 Plus** (`mach/ti84/`, branch `ti84`, 2026-11-29;
        released in 1.3; its README has the user's side). Mike's TI-84
        Plus: OS 2.55MP, 48 KB of RAM.
    - [x] The emulator: TilEm 2.0's core, headless (`tools/ti84/ti84run`,
          `test.sh`), with four of its bugs patched and a 48 KB model;
          it needs a dump of a TI-84 Plus (Mike's: TI's, never here)
    - [x] A signed nine-page Flash app (key 0104, `tools/ti84/mkapp.py`):
          memory mode 1 gives the CPC's layout, the images at &C000;
          Lisp's RAM is TI-OS's &80 and &81 (only &81 runs code), what
          TI-OS uses of it kept in a third page, checked at `(quit)`;
          3059 cells
    - [x] 24 x 10 characters (a 4 x 6 font), a pager, graphics on 96 x
          64, TI-OS's keys (2ND, ALPHA, ON breaks, 2ND QUIT leaves),
          floats by our own maths, sound on the link port (one voice)
    - [x] Files are TI-OS's AppVars: read from the archive or RAM, and
          written -- made in the kept copy as TI-OS makes one; `M:` and
          far arrays on a 128 KB calculator
    - [x] The suite in TilEm: 43 ok; `(hwtest)` 9 yes (7 with 48 KB)
    - [x] **On Mike's calculator** (2026-11-29): the REPL, the demos,
          the classics and ELIZA, saving (TI-OS lists and archives what
          Lisp wrote), the editor, the pager, 2ND QUIT, `(hwtest)` 7 yes
    - [ ] Sound on the real calculator (no earphone adapter yet); a 128
          KB calculator (`M:`); the Silver Edition
