#!/bin/sh
# build-harness.sh -- build TilEm 2.0's emulation core (no GUI) and
# tools/ti84/ti84run.c on it.
#
# TilEm's source is not in this repo: unpack tilem-2.0.tar.bz2 (from
# SourceForge's tilem project) into $TI84/src. TI84 defaults to
# ~/claude/ti84; the core goes to $TI84/build, ti84run to build/ti84.
set -e
TI84=${TI84:-$HOME/claude/ti84}
SRC=$TI84/src/tilem-2.0
LIB=$TI84/build
cd "$(dirname "$0")/../.."
[ -d "$SRC/emu" ] || { echo "no TilEm source in $SRC" >&2; exit 1; }
# TilEm 2.0's 16-bit ADC and SBC put the overflow into bit 4 (H) instead
# of bit 2 (P/V): "jp pe" after them never jumped, and CPC Lisp's
# (+ 16383 1) wrapped to -16384 instead of going to a float. Fixed here.
if grep -q '0x8000) >> 11)' "$SRC/emu/z80cmds.h"; then
    sed -i 's/0x8000) >> 11)/0x8000) >> 13)/' "$SRC/emu/z80cmds.h"
    rm -f "$LIB/libtilemcore.a"
fi
# It also keeps register pairs in 32 bits, and JP (HL), JP (IX/IY) and
# LD SP,HL copied all of them: a carry left above bit 15 by an ADD made
# the PC &FFFFC127 -- the page lookups for breakpoints went past their
# table, the "RAM" there was no-execute, and the calculator reset (CPC
# Lisp's compiler, whose VM dispatches by JP (HL)). Masked here.
if grep -q 'PC = HL;' "$SRC/emu/z80main.h"; then
    sed -i -e 's/PC = HL;/PC = HL \& 0xFFFF;/' -e 's/SP = HL;/SP = HL \& 0xFFFF;/' "$SRC/emu/z80main.h"
    sed -i -e 's/PC = RegHL;/PC = RegHL \& 0xFFFF;/' -e 's/SP = RegHL;/SP = RegHL \& 0xFFFF;/' "$SRC/emu/z80ddfd.h"
    rm -f "$LIB/libtilemcore.a"
fi
# And it folds RAM onto 32 KB for the execution check (&7C00), so every
# odd page ran code as page &81 does -- Mike's TI-84 Plus reset at once
# when CPC Lisp's first design ran its resident part in &83. Only &81 (as
# TI-OS sets ports &25/&26) is let run code here: the mask covers the
# 128 KB.
if grep -q '0x7C00;' "$SRC/emu/x4/x4_init.c"; then
    sed -i 's/NO_EXEC_RAM_MASK\] = 0x7C00;/NO_EXEC_RAM_MASK] = 0x1FC00;/' "$SRC/emu/x4/x4_init.c"
    sed -i 's/(0x8000 << t) - 0x400;/(0x20000 << t) - 0x400;/' "$SRC/emu/x4/x4_io.c"
    rm -f "$LIB/libtilemcore.a"
fi
# A later TI-84 Plus (Mike's) has 48 KB: &80, &81 and one page more,
# which every number from &82 to &87 shows. TilEm has 128 KB; with
# tilem_ram48 set (ti84run: TI84_RAM48=1) &82-&87 all show &83.
if ! grep -q 'tilem_ram48' "$SRC/emu/x4/x4_io.c"; then
    python3 - "$SRC/emu/x4/x4_io.c" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
s = s.replace("static void setup_mapping(TilemCalc* calc)\n{",
    "int tilem_ram48;\n\nstatic void setup_mapping(TilemCalc* calc)\n{", 1)
s = s.replace("""		calc->mempagemap[3] = pageC;
	}
}""", """		calc->mempagemap[3] = pageC;
	}
	if (tilem_ram48)
		for (int i = 1; i < 4; i++)
			if (calc->mempagemap[i] >= 0x42 && calc->mempagemap[i] <= 0x47)
				calc->mempagemap[i] = 0x43;
}""", 1)
open(p, "w").write(s)
PY
    rm -f "$LIB/libtilemcore.a"
fi
if [ ! -f "$LIB/libtilemcore.a" ]; then
    mkdir -p "$LIB"
    cat > "$SRC/config.h" <<'EOF'
#define HAVE_INTTYPES_H 1
#define HAVE_STDINT_H 1
#define HAVE_STDLIB_H 1
#define HAVE_STRING_H 1
#define HAVE_UINTPTR_T 1
#define HAVE_UNISTD_H 1
#define STDC_HEADERS 1
#define PACKAGE_VERSION "2.0"
EOF
    for f in "$SRC"/emu/*.c "$SRC"/emu/x?/*.c; do
        o=$(basename "${f%.c}").o
        gcc -O2 -w -DHAVE_CONFIG_H -I"$SRC" -I"$SRC/emu" -c "$f" -o "$LIB/$o"
    done
    ar cr "$LIB/libtilemcore.a" "$LIB"/*.o
    ranlib "$LIB/libtilemcore.a"
fi
mkdir -p build/ti84
gcc -O2 -Wall -I"$SRC/emu" -o build/ti84/ti84run tools/ti84/ti84run.c \
    "$LIB/libtilemcore.a"
echo "build/ti84/ti84run"
