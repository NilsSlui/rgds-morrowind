#!/bin/bash
# Interactive play over SSH: the game keeps running between commands.
#   port/scripts/live.sh start [title|none|STARTUP.txt]   start (default: a real new game)
#   port/scripts/live.sh do 'cmd' ['cmd' ...]              inputinject commands (see port/tests/inputinject.c)
#   port/scripts/live.sh shot NAME                          both screens -> port/build/live/NAME-{top,bottom}.png
#   port/scripts/live.sh log [N]                            last N lines of the game log
#   port/scripts/live.sh stop
# A safety timer ends the game after 40 minutes. LIVE_ENV='VAR=value ...' adds game environment.
set -euo pipefail
DEV="${DEV:-root@192.168.0.49}"
DEST="${DEST:-/mnt/sdcard/Ports/morrowind}"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
. "$ROOT/port/scripts/device-guard.sh"
OUT="$ROOT/port/build/live"; mkdir -p "$OUT"
cmd="${1:-}"; shift || true

case "$cmd" in
start)
    mode="${1:-none}"
    device_idle || exit 1
    ssh "$DEV" "pkill -x openmw 2>/dev/null; for f in /tmp/live-*.pid; do [ -f \$f ] && kill \$(cat \$f) 2>/dev/null; done; rm -f /tmp/live-*.pid; pkill -x inputinject 2>/dev/null
for i in \$(seq 30); do pgrep -x muos2.bin >/dev/null && break; sleep 1; done; sleep 3
cd '$DEST'
rm -f /tmp/openmw-bottom.request /tmp/openmw-bottom.ppm /tmp/live-fifo
nohup sh -c 'sleep 2400; pkill -x openmw' >/dev/null 2>&1 &
echo \$! > /tmp/live-timer.pid
case '$mode' in
    title) args='' ;;
    none) args='--skip-menu --new-game' ;;
    *) args='--skip-menu --new-game --script-run dev/$mode' ;;
esac
${LIVE_ENV:-} OPENMW_BOTTOM_SHOT=1 OPENMW_DEBUG_LEVEL=INFO nohup ./Morrowind.sh \$args >/dev/null 2>&1 &
sleep 3; LOG=$DEST/\$(ls -t logs/*.log | head -1); echo \$LOG > /tmp/live-log
mkfifo /tmp/live-fifo
nohup sh -c 'exec 3<>/tmp/live-fifo; exec ./dev/inputinject <&3 >> /tmp/live-inject.log 2>&1' >/dev/null 2>&1 &
if [ '$mode' = title ]; then sleep 14; else
    for i in \$(seq 60); do grep -q 'Starting a new game' \$LOG && break; sleep 1; done
    # the intro video: skip it once it plays
    for i in \$(seq 30); do grep -q 'Stream #0' \$LOG && break; sleep 1; done; sleep 2
fi
./dev/keyinject 1 >/dev/null
echo started"
    ;;
do)
    # send all commands, then wait until inputinject reports each one done
    # never type into the muOS menu
    ssh "$DEV" 'pgrep -x openmw >/dev/null' || { echo "openmw is not running; input not sent" >&2; exit 1; }
    printf '%s\n' "$@" > /tmp/live-cmds.$$
    scp -q /tmp/live-cmds.$$ "$DEV:/tmp/live-cmds"; rm -f /tmp/live-cmds.$$
    ssh "$DEV" "n0=\$(grep -c '^done:' /tmp/live-inject.log 2>/dev/null); n0=\${n0:-0}; n=\$(grep -c . /tmp/live-cmds)
cat /tmp/live-cmds > /tmp/live-fifo
for i in \$(seq 1200); do [ \$(grep -c '^done:' /tmp/live-inject.log) -ge \$((n0 + n)) ] && break; sleep 0.1; done"
    ;;
shot)
    name="$1"
    ssh "$DEV" "rm -f /tmp/openmw-bottom.ppm; touch /tmp/openmw-bottom.request
L=\$(cat /tmp/live-log); n0=\$(grep -c 'has been saved' \$L); echo 'key 88' > /tmp/live-fifo
for i in \$(seq 50); do [ -f /tmp/openmw-bottom.request ] || break; sleep 0.1; done
for i in \$(seq 80); do [ \$(grep -c 'has been saved' \$L) -gt \$n0 ] && break; sleep 0.1; done
ls -t $DEST/userdata/openmw/screenshots/*.png | head -1 > /tmp/live-shot"
    scp -q "$DEV:$(ssh "$DEV" cat /tmp/live-shot)" "$OUT/$name-top.png"
    if scp -q "$DEV:/tmp/openmw-bottom.ppm" "$OUT/$name-bottom.ppm" 2>/dev/null; then
        python3 - "$OUT/$name" <<'EOF'
import sys
from PIL import Image
n = sys.argv[1]
t = Image.open(n + '-top.png').convert('RGB')
b = Image.open(n + '-bottom.ppm').convert('RGB')
b.save(n + '-bottom.png')
out = Image.new('RGB', (1024, 768 * 2 + 16), (60, 60, 60))
out.paste(t, (0, 0)); out.paste(b, (0, 768 + 16))
out.resize((640, (768 * 2 + 16) * 640 // 1024)).save(n + '.png')
EOF
        rm -f "$OUT/$name-bottom.ppm"
    else
        cp "$OUT/$name-top.png" "$OUT/$name.png"
    fi
    echo "$OUT/$name.png"
    ;;
log)
    ssh "$DEV" "tail -n ${1:-20} \$(cat /tmp/live-log)"
    ;;
stop)
    ssh "$DEV" "pkill -x inputinject; sleep 0.5; pkill -x openmw; for i in 1 2 3 4 5 6 7 8 9 10; do pgrep -x openmw >/dev/null || break; sleep 1; done; for f in /tmp/live-*.pid; do [ -f \$f ] && kill \$(cat \$f) 2>/dev/null; done; rm -f /tmp/live-fifo /tmp/live-*.pid; true"
    ;;
*)
    sed -n 2,8p "$0"; exit 1 ;;
esac
