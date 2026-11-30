#!/bin/bash
# Every check a release runs, in the emulators, one after the other:
# each port's regression suite, then each port's hardware test, then
# Pocket Lisp's suite. Each one's log goes to DIR (a fresh temporary
# folder if not given); a line a check here says how it went.
#
#     tools/release-checks.sh [DIR]
#
# Run nothing else in the emulators meanwhile: trs80gp falls behind under
# load, and a Model 4 test may come out STUCK (run it again alone). For a
# release, export BUILD_ID first, so that every build has one number. It
# takes about 40 minutes.
cd "$(dirname "$0")/.."
D=${1:-$(mktemp -d)}
mkdir -p "$D"
HW=$D/hw.lsp
printf '(load "hwtest")\n(hwtest)\n' > "$HW"
echo "logs in $D"
suite() {   # name command...
    local name=$1; shift
    "$@" > "$D/$name.log" 2>&1
    echo "$name: exit $? -- $(grep -a -c -E '^ok' "$D/$name.log") ok, $(grep -a -c -E '^(FAIL|TIMEOUT|STUCK)' "$D/$name.log") failed"
}
hw() {      # name command...
    local name=$1; shift
    "$@" > "$D/$name.log" 2>&1
    echo "$name: exit $? -- $(grep -a -E '[0-9]+ yes, [0-9]+ NO' "$D/$name.log" | tr '\n' ' ')"
}
suite cpc464 tools/test.sh
suite cpc6128 tools/test.sh -m 6128
suite cpc512 tools/cpc512/test.sh
suite plain6128 tools/cpc6128/test.sh
suite spectrum tools/spectrum/test.sh
suite msx tools/msx/test.sh
suite pcw tools/pcw/test.sh
suite trs80m4 tools/trs80m4/test.sh
suite ti84 tools/ti84/test.sh
for m in fos futureos trs80; do     # the ports no suite builds
    MACH=$m tools/build.sh > "$D/build-$m.log" 2>&1 || echo "build $m FAILED"
done
hw fos464 tools/fos/run.sh "$HW"
hw fos6128 tools/fos/run.sh -m 6128 "$HW"
hw island464 tools/futureos/run.sh "$HW"
hw island6128 tools/futureos/run.sh -m 6128 "$HW"
hw trs80 tools/trs80/run.sh "$HW"
hw esxtest tools/spectrum/esxtest.sh
hw msx-hw tools/msx/msx.py -t 240 "$HW"
hw pcw8256 tools/pcw/pcw.py -t 400 -f mach/pcw/hwtest.lsp:HWTEST.LSP "$HW"
hw pcw8512 tools/pcw/pcw.py -m 8512 -t 400 -f mach/pcw/hwtest.lsp:HWTEST.LSP "$HW"
mkdir -p "$D/ti84-8xv"
python3 tools/ti84/mk8xv.py -o "$D/ti84-8xv" mach/ti84/hwtest.lsp > /dev/null
hw ti84-128k build/ti84/ti84run --lisp build/ti84 -t 240 -f "$D/ti84-8xv/HWTEST.8xv" "$HW"
hw ti84-48k env TI84_RAM48=1 build/ti84/ti84run --lisp build/ti84 -t 240 -f "$D/ti84-8xv/HWTEST.8xv" "$HW"
suite pocket pocket/tools/test.sh
