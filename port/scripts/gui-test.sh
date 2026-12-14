#!/bin/bash
# GUI smoke test on the device: start in Seyda Neen, open the game menu (Esc),
# screenshot, close it, screenshot again. Shots go to port/build/bench/NAME/.
# Usage: port/scripts/gui-test.sh NAME   (BENCH_ENV works as in bench.sh)
set -euo pipefail
DEV="${DEV:-root@192.168.0.49}"
DEST="${DEST:-/mnt/sdcard/Ports/morrowind}"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
. "$ROOT/port/scripts/device-guard.sh"
device_idle || exit 1
OUT="$ROOT/port/build/bench/$1"; mkdir -p "$OUT"
ssh "$DEV" "pkill -x openmw 2>/dev/null; for i in \$(seq 30); do pgrep -x muos2.bin >/dev/null && break; sleep 1; done; sleep 3
cd '$DEST'
nohup sh -c 'sleep 120; pkill -x openmw' >/dev/null 2>&1 &
TIMER=\$!
${BENCH_ENV:-} OPENMW_DEBUG_LEVEL=INFO ./Morrowind.sh --skip-menu --new-game --script-run dev/test-startup-exterior.txt >/dev/null 2>&1 &
sleep 3; LOG=\$(ls -t logs/*.log | head -1)
for i in \$(seq 60); do grep -q 'Starting a new game' \"\$LOG\" && break; sleep 1; done
sleep 3; ./dev/keyinject 1 >/dev/null; sleep 2; ./dev/keyinject 1 >/dev/null
for i in \$(seq 120); do grep -q 'Loading cell Seyda Neen' \"\$LOG\" && break; sleep 1; done
sleep 8
./dev/keyinject 1 >/dev/null; sleep 3; ./dev/keyinject 88 >/dev/null; sleep 2
./dev/keyinject 1 >/dev/null; sleep 3; ./dev/keyinject 88 >/dev/null; sleep 2
pkill -x openmw; sleep 2; kill \$TIMER 2>/dev/null
ls -t $DEST/userdata/openmw/screenshots/*.png | head -2 > /tmp/gui-shots.txt"
i=0; for f in $(ssh "$DEV" cat /tmp/gui-shots.txt); do scp -q "$DEV:$f" "$OUT/gui-$i.png"; i=$((i+1)); done
ls "$OUT"
