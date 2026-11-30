# sourced by tools/build.sh once the six images are in $OUT: the machine
# pages (LISPM.ROM: page A, then page B), RESIDENT.BIN (the resident part),
# LOADER.BIN (the app's first page: its header, the loader, the resident
# part's image), and the app (tools/ti84/mkapp.py): cpclisp.app, the flash
# image for tools/ti84/ti84run, and -- signed, with TI's freeware key
# 0104 ($TI84_KEY, or RabbitSign's key file in ~/claude/ti84) --
# cpclisp.8xk, which TiLP (tools/ti84/send.py) sends to the calculator.
# Its pages: the loader, the core, the five library images, page A, B.
# And 8xv/: the examples and the hardware test as AppVars.

asm_any() {  # source output [rasm options]
    local src=$1 out=$2; shift 2
    local log
    log=$("$RASM" "$src" -I "mach/$MACH" -I "$OUT" -ob "$out" "$@" 2>&1) || true
    log=$(sed 's/\x1b\[[0-9;]*m//g' <<<"$log")
    if ! grep -q "Write binary file" <<<"$log"; then
        echo "$log" >&2
        echo "build: $src FAILED" >&2
        exit 1
    fi
    grep -i -E "warning|machine page|resident part|loader|RAM to" <<<"$log" || true
}

python3 tools/pcw/mkfpconst.py > "$OUT/fpconst.inc"
# the core's ESC countdown, which page A's keys make 1 at once (k_queue)
vbrk=$(awk '$1 == "V_BRK" { print substr($2, 2) }' "$OUT/lisp.sym")
asm_any mach/ti84/page.asm "$OUT/LISPM.ROM" -s -sa -os "$OUT/lispm.sym" -DV_BRK=$((16#$vbrk))
[ "$(stat -c %s "$OUT/LISPM.ROM")" = 32768 ] || { echo "build: LISPM.ROM is not 32 KB" >&2; exit 1; }
asm_any mach/ti84/resident.asm "$OUT/RESIDENT.BIN" -s -sa -os "$OUT/resident.sym"
asm_any mach/ti84/loader.asm "$OUT/LOADER.BIN" -s -sa -os "$OUT/loader.sym"
[ "$(stat -c %s "$OUT/LOADER.BIN")" = 16384 ] || { echo "build: LOADER.BIN is not 16 KB" >&2; exit 1; }
head -c 16384 "$OUT/LISPM.ROM" > "$OUT/LISPMA.ROM"
tail -c 16384 "$OUT/LISPM.ROM" > "$OUT/LISPMB.ROM"
key=${TI84_KEY:-$HOME/claude/ti84/src/rabbitsign/keys/0104.key}
[ -f "$key" ] && keyarg=(--key "$key") || keyarg=()
python3 tools/ti84/mkapp.py "${keyarg[@]}" "$OUT/cpclisp" "$OUT/LOADER.BIN" \
    "$OUT/LISP.ROM" "$OUT/LISPLIB.ROM" "$OUT/LISPLIB2.ROM" "$OUT/LISPLIB3.ROM" \
    "$OUT/LISPDEMO.ROM" "$OUT/LISPVM.ROM" "$OUT/LISPMA.ROM" "$OUT/LISPMB.ROM"
# the files for the calculator, as AppVars (tools/ti84/mk8xv.py): the
# examples (the classics, the Apfelmaennchen, the torus) and the hardware
# test, in $OUT/8xv
mkdir -p "$OUT/8xv"
python3 tools/ti84/mk8xv.py -o "$OUT/8xv" examples/*.lsp mach/ti84/hwtest.lsp > /dev/null
