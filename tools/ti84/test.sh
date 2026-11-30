#!/bin/bash
# The regression tests on the emulated TI-84 Plus (TilEm's core, headless:
# tools/ti84/ti84run --lisp, the app installed for each test): test/NAME.lsp typed at the Lisp
# (ti84run), the transcript from the first prompt on compared with
# test/NAME.ti84.out, or test/NAME.out where the TI-84 Plus says the same as the
# CPC.
#
#     tools/ti84/test.sh [-u] [-j N] [name...]
#
# -u writes the transcripts as the new expectations (as NAME.ti84.out where
# they differ from NAME.out) -- read them before committing. Each test gets
# a disc of its own (LISP.IMG and nothing else, or the example programs too
# -- the example programs as AppVars for classic*: mk8xv.py, ti84run -f).
# test/skip.ti84 lists the tests left
# out (the CPC's own hardware); N run at once (4). Build elsewhere
# meanwhile with OUT=build/ti84-dev and run with TI84_BUILD=...: the images
# are read as each test starts.
cd "$(dirname "$0")/../.."
UPDATE= JOBS=4
while getopts "uj:" o; do
    case $o in
        u) UPDATE=1 ;;
        j) JOBS=$OPTARG ;;
        *) exit 2 ;;
    esac
done
shift $((OPTIND - 1))
names=("$@")
if [ ${#names[@]} = 0 ]; then
    for f in test/*.lsp; do
        n=$(basename "$f" .lsp)
        grep -qx "$n" test/skip.ti84 2>/dev/null || names+=("$n")
    done
fi
if [ -z "$TI84_BUILD" ]; then
    MACH=ti84 tools/build.sh >/dev/null || exit 1
fi
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
# the example programs as AppVars (archived), for the classic* tests:
# sent to TI-OS before each starts, as TiLP would send them -- the classics
# (the dump's archive, Mike's calculator's, has room for some 24 KB: APFEL
# and TORUS, which no classic loads, stay out)
mkdir -p "$tmp/8xv"
python3 tools/ti84/mk8xv.py -o "$tmp/8xv" $(ls examples/*.lsp | grep -v -e apfel -e torus) > /dev/null
run_one() {
    local n=$1
    local files=()
    if [[ $n == classic* ]]; then
        for f in "$tmp"/8xv/*.8xv; do
            files+=(-f "$f")
        done
    fi
    build/ti84/ti84run --lisp "${TI84_BUILD:-build/ti84}" -t "${TIMEOUT:-300}" \
        "${files[@]}" "test/$n.lsp" 2>"$tmp/$n.err" > "$tmp/$n.raw"
    # from the first prompt on, as the CPC harness's transcripts are
    python3 -c '
import sys
d = open(sys.argv[1], encoding="latin-1").read()
i = d.find("LISP> ")
sys.stdout.write(d[i:] if i >= 0 else "")' "$tmp/$n.raw" > "$tmp/$n.got"
}
for n in "${names[@]}"; do
    while [ "$(jobs -r | wc -l)" -ge "$JOBS" ]; do wait -n; done
    run_one "$n" &
done
wait
fail=0
for n in "${names[@]}"; do
    if grep -q "TIMEOUT" "$tmp/$n.err"; then
        echo "TIMEOUT $n"; sed 's/^/    /' "$tmp/$n.err" | grep -v '^    |  *|$' | tail -30; fail=1
        continue
    fi
    exp=test/$n.out
    [ -f "test/$n.ti84.out" ] && exp=test/$n.ti84.out
    if [ -n "$UPDATE" ]; then
        if [ "$exp" = "test/$n.out" ] && cmp -s "$exp" "$tmp/$n.got"; then
            echo "same    $n"
        else
            cp "$tmp/$n.got" "test/$n.ti84.out"; echo "wrote test/$n.ti84.out"
        fi
    elif diff -u "$exp" "$tmp/$n.got" > "$tmp/$n.diff"; then
        echo "ok      $n"
    else
        echo "FAIL    $n"; cat "$tmp/$n.diff"; fail=1
    fi
done
exit $fail
