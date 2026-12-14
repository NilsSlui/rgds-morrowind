#!/bin/bash
# Repeatable performance run on the device: new game, jump to Seyda Neen
# (fixed position and view), no frame cap, then record FPS, OSG frame timings,
# per-thread CPU, GPU load and a screenshot.
#
# Usage: port/scripts/bench.sh NAME [Section/key=value ...]
#   e.g. port/scripts/bench.sh vd6000 "Camera/viewing distance=6000"
# STARTUP=test-startup-balmora.txt WAITCELL=Balmora picks another start spot.
# PERF=1 also records a perf profile (needs /userdata/perf, see RG_DS_PLUS.md).
# Extra environment for the game: BENCH_ENV="LIBGL_BATCH=1 ...".
# PIN="2 3 0-1" pins main thread / draw thread (busiest other thread) / all
# others with taskset before sampling (the launcher already pins via
# OPENMW_AFFINITY; disable that with BENCH_ENV="OPENMW_AFFINITY=").
# A/B against another build: BENCH_ENV="MW_BIN=<dir>/openmw MW_EXTRA_LIBS=<dir>".
# Results go to port/build/bench/NAME/. The device's settings.cfg is restored
# from port/app/settings.cfg afterwards.
set -euo pipefail

DEV="${DEV:-root@192.168.0.49}"
DEST="${DEST:-/mnt/sdcard/Ports/morrowind}"
SETTLE="${SETTLE:-8}"     # seconds after the exterior loads before sampling
SAMPLE="${SAMPLE:-25}"    # seconds of sampling
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
. "$ROOT/port/scripts/device-guard.sh"
device_idle || exit 1
NAME="$1"; shift
OUT="$ROOT/port/build/bench/$NAME"
mkdir -p "$OUT"

# settings.cfg = port defaults + uncapped frame rate + overrides
python3 - "$ROOT/port/app/settings.cfg" "$OUT/settings.cfg" "Video/framerate limit=0" "$@" <<'EOF'
import sys, re
src, dst, *overrides = sys.argv[1:]
lines = open(src).read().splitlines()
for ov in overrides:
    sec_key, val = ov.split("=", 1)
    sec, key = sec_key.split("/", 1)
    sec_i = next((i for i, l in enumerate(lines) if l.strip() == f"[{sec}]"), None)
    if sec_i is None:
        lines += ["", f"[{sec}]", f"{key} = {val}"]
        continue
    end = next((i for i in range(sec_i + 1, len(lines)) if lines[i].startswith("[")), len(lines))
    hit = next((i for i in range(sec_i + 1, end) if re.match(rf"\s*{re.escape(key)}\s*=", lines[i])), None)
    if hit is None:
        lines.insert(end if lines[end - 1].strip() else end - 1, f"{key} = {val}")
    else:
        lines[hit] = f"{key} = {val}"
open(dst, "w").write("\n".join(lines) + "\n")
EOF

restore() { scp -q "$ROOT/port/app/settings.cfg" "$DEV:$DEST/config/openmw/settings.cfg" || true; }
trap restore EXIT

ssh "$DEV" "pkill -x openmw 2>/dev/null; for i in 1 2 3 4 5 6 7 8 9 10; do pgrep -x openmw >/dev/null || break; sleep 1; done; true
# Wait for the menu to be back up, so Morrowind.sh stops it instead of the
# menu starting up during the run (150 MB + a busy core, which skews results).
for i in \$(seq 30); do pgrep -x muos2.bin >/dev/null && break; sleep 1; done; sleep 3"
scp -q "$OUT/settings.cfg" "$DEV:$DEST/config/openmw/settings.cfg"

ssh "$DEV" "
cd '$DEST'
rm -f /tmp/osgstats.txt /tmp/bench-[a-z]*.txt
before=\$(ls userdata/openmw/screenshots | wc -l)
[ -f /tmp/bench-timer.pid ] && kill \$(cat /tmp/bench-timer.pid) 2>/dev/null
nohup sh -c 'sleep 200; pkill -x openmw' >/dev/null 2>&1 &
echo \$! > /tmp/bench-timer.pid
${BENCH_ENV:-} OPENMW_DEBUG_LEVEL=INFO OPENMW_FPS_LOG=1 \
OPENMW_OSG_STATS_FILE=/tmp/osgstats.txt OPENMW_OSG_STATS_LIST='${STATS_LIST:-event;update;engine;rendering;frame_rate}' \
    ./Morrowind.sh --skip-menu --new-game --script-run dev/${STARTUP:-test-startup-exterior.txt} >/dev/null 2>&1 &
sleep 3
LOG=\$(ls -t logs/*.log | head -1)
# skip the new-game intro video (Escape)
for i in \$(seq 60); do grep -q 'Starting a new game' \"\$LOG\" && break; sleep 1; done
sleep 3; ./dev/keyinject 1 >/dev/null; sleep 2; ./dev/keyinject 1 >/dev/null
for i in \$(seq 120); do grep -q 'Loading cell ${WAITCELL:-Seyda Neen (-2, -9)}' \"\$LOG\" && break; sleep 1; done
sleep $SETTLE
P=\$(pgrep -x openmw)
if [ -n '${PIN:-}' ]; then
    # PIN='main draw rest': draw thread = busiest thread other than main over 2 s
    set -- ${PIN:-}
    for t in /proc/\$P/task/*; do echo \$(basename \$t) \$(awk '{print \$14+\$15}' \$t/stat); done > /tmp/bench-pin1.txt
    sleep 2
    for t in /proc/\$P/task/*; do echo \$(basename \$t) \$(awk '{print \$14+\$15}' \$t/stat); done > /tmp/bench-pin2.txt
    D=\$(awk 'NR==FNR{a[\$1]=\$2;next} \$1!='\$P' {print \$2-a[\$1], \$1}' /tmp/bench-pin1.txt /tmp/bench-pin2.txt | sort -rn | head -1 | cut -d' ' -f2)
    for t in /proc/\$P/task/*; do taskset -pc \$3 \$(basename \$t) >/dev/null; done
    taskset -pc \$1 \$P >/dev/null; taskset -pc \$2 \$D >/dev/null
    echo pinned main \$P on \$1 draw \$D on \$2 rest on \$3 > /tmp/bench-pin.txt
fi
date +%H:%M:%S > /tmp/bench-start.txt
( for i in \$(seq $SAMPLE); do cat /sys/class/devfreq/fde60000.gpu/load; sleep 1; done ) > /tmp/bench-gpu.txt &
if [ -n '${PERF:-}' ]; then LD_LIBRARY_PATH=/userdata/perf/lib /userdata/perf/perf record ${PERF_ARGS:--F 999} -p \$P -o /tmp/bench-perf.data -- sleep $SAMPLE >/dev/null 2>&1 & PERFPID=\$!; fi
top -H -b -n 2 -d $SAMPLE -p \$P > /tmp/bench-top.txt
[ -n \"\${PERFPID:-}\" ] && wait \$PERFPID
for t in /proc/\$P/task/*; do echo \"\$(basename \$t) \$(cat \$t/comm)\"; done > /tmp/bench-threads.txt
{ grep -E 'VmRSS|VmSwap' /proc/\$P/status; grep -E 'MemAvailable|SwapFree' /proc/meminfo; echo gpu_total \$(cat /sys/class/misc/mali0/device/total_gpu_mem); cat /sys/kernel/debug/mali0/gpu_memory; } > /tmp/bench-mem.txt
date +%H:%M:%S > /tmp/bench-end.txt
./dev/keyinject 88; sleep 3
pkill -x openmw; for i in 1 2 3 4 5 6 7 8 9 10; do pgrep -x openmw >/dev/null || break; sleep 1; done
kill \$(cat /tmp/bench-timer.pid) 2>/dev/null; rm -f /tmp/bench-timer.pid
cp \"\$LOG\" /tmp/bench-log.txt
ls -t $DEST/userdata/openmw/screenshots/*.png | head -1 > /tmp/bench-shot.txt
"
scp -q "$DEV:/tmp/bench-*.txt" "$OUT/"
scp -q "$DEV:/tmp/osgstats.txt" "$OUT/" 2>/dev/null || true
if [ -n "${PERF:-}" ]; then
    ssh "$DEV" "cd /userdata/perf && LD_LIBRARY_PATH=lib ./perf report -i /tmp/bench-perf.data --no-children --sort pid,dso,sym --stdio 2>/dev/null | head -400" > "$OUT/perf.txt"
fi
scp -q "$DEV:$(ssh "$DEV" cat /tmp/bench-shot.txt)" "$OUT/shot.png" 2>/dev/null || true

python3 "$ROOT/port/scripts/bench-report.py" "$OUT"
