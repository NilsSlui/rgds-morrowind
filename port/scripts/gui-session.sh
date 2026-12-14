#!/bin/bash
# Scripted GUI session on the device: start a new game in Seyda Neen with the
# HUD enabled (test-startup-hud.txt), then feed input commands to
# port/tests/inputinject (tap X Y, drag X1 Y1 X2 Y2 [MS], rclick, lclick,
# key CODE, sleep S). The extra command "shot" captures both screens
# (top: F12 screenshot, bottom: OPENMW_BOTTOM_SHOT). Results go to
# port/build/bench/NAME/shot-N-top.png / shot-N-bottom.png.
# Usage: port/scripts/gui-session.sh NAME 'rclick
# sleep 2
# shot'
# STARTUP=... picks another start script (title: the title screen; none: a
# real new game, with
# WAITCELL="Imperial Prison Ship"), BENCH_ENV adds game environment.
# The game keeps running until the commands end (180 s cap; TIMEOUT=s to change).
set -euo pipefail
DEV="${DEV:-root@192.168.0.49}"
DEST="${DEST:-/mnt/sdcard/Ports/morrowind}"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
. "$ROOT/port/scripts/device-guard.sh"
device_idle || exit 1
NAME="$1"; CMDS="$2"
OUT="$ROOT/port/build/bench/$NAME"; mkdir -p "$OUT"
STARTUP="${STARTUP:-test-startup-hud.txt}"
WAITCELL="${WAITCELL:-Seyda Neen}"
printf '%s\n' "$CMDS" > "$OUT/commands.txt"
scp -q "$OUT/commands.txt" "$DEV:/tmp/gs-commands.txt"
ssh "$DEV" "pkill -x openmw 2>/dev/null; for i in \$(seq 30); do pgrep -x muos2.bin >/dev/null && break; sleep 1; done; sleep 3
cd '$DEST'
rm -f /tmp/gs-*.ppm /tmp/gs-shots.txt /tmp/openmw-bottom.request /tmp/openmw-bottom.ppm
nohup sh -c 'sleep ${TIMEOUT:-180}; pkill -x openmw' >/dev/null 2>&1 &
TIMER=\$!
if [ '$STARTUP' = title ]; then
    # the title screen: skip the logo video and stop there
    ${BENCH_ENV:-} OPENMW_BOTTOM_SHOT=1 OPENMW_DEBUG_LEVEL=INFO ./Morrowind.sh >/dev/null 2>&1 &
    sleep 3; LOG=\$(ls -t logs/*.log | head -1)
    sleep 12; ./dev/keyinject 1 >/dev/null; sleep 6
else
${BENCH_ENV:-} OPENMW_BOTTOM_SHOT=1 OPENMW_DEBUG_LEVEL=INFO ./Morrowind.sh --skip-menu --new-game \$( [ '$STARTUP' = none ] || echo --script-run dev/$STARTUP ) >/dev/null 2>&1 &
sleep 3; LOG=\$(ls -t logs/*.log | head -1)
for i in \$(seq 60); do grep -q 'Starting a new game' \"\$LOG\" && break; sleep 1; done
sleep 3; ./dev/keyinject 1 >/dev/null; sleep 2; ./dev/keyinject 1 >/dev/null
for i in \$(seq 120); do grep -q 'Loading cell $WAITCELL' \"\$LOG\" && break; sleep 1; done
sleep 8
fi
rm -f /tmp/gs-fifo; mkfifo /tmp/gs-fifo
./dev/inputinject < /tmp/gs-fifo > /tmp/gs-inject.log 2>&1 &
exec 3>/tmp/gs-fifo
sleep 1.5
n=0
while IFS= read -r line; do
    case \"\$line\" in
        shot)
            touch /tmp/openmw-bottom.request
            echo 'key 88' >&3
            for i in \$(seq 40); do [ -f /tmp/openmw-bottom.request ] || break; sleep 0.1; done
            sleep 2
            cp /tmp/openmw-bottom.ppm /tmp/gs-\$n.ppm 2>/dev/null || true
            ls -t $DEST/userdata/openmw/screenshots/*.png | head -1 >> /tmp/gs-shots.txt
            n=\$((n+1)) ;;
        sleep*) echo \"\$line\" >&3; sleep \${line#sleep } ;;
        '') ;;
        *) echo \"\$line\" >&3; sleep 0.5 ;;
    esac
done < /tmp/gs-commands.txt
exec 3>&-
sleep 1
pkill -x openmw; for i in 1 2 3 4 5 6 7 8 9 10; do pgrep -x openmw >/dev/null || break; sleep 1; done
kill \$TIMER 2>/dev/null || true
cp \"\$LOG\" /tmp/gs-log.txt"
scp -q "$DEV:/tmp/gs-log.txt" "$OUT/log.txt"
i=0
for f in $(ssh "$DEV" cat /tmp/gs-shots.txt 2>/dev/null); do
    scp -q "$DEV:$f" "$OUT/shot-$i-top.png"
    if scp -q "$DEV:/tmp/gs-$i.ppm" "$OUT/shot-$i-bottom.ppm" 2>/dev/null; then
        python3 -c "from PIL import Image; Image.open('$OUT/shot-$i-bottom.ppm').save('$OUT/shot-$i-bottom.png')"
        rm "$OUT/shot-$i-bottom.ppm"
    fi
    i=$((i+1))
done
ls "$OUT"
