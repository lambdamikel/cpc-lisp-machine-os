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
