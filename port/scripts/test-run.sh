#!/bin/bash
# Launch Morrowind on the device over SSH, take F12 screenshots, then stop it.
#
# Usage: port/scripts/test-run.sh [seconds-before-screenshot]
set -euo pipefail

DEV="${DEV:-root@192.168.0.49}"
DEST="${DEST:-/mnt/sdcard/Ports/morrowind}"
WAIT="${1:-45}"
shift || true
GAME_ARGS="$*"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
SHOTS="$ROOT/port/build/shots"
mkdir -p "$SHOTS"

ssh "$DEV" "
set -e
cd '$DEST'
# Morrowind.sh stops the frontend and releases its exclusive gamepad grab.

# hard stop in case this shell dies
nohup sh -c 'sleep 180; pkill -x openmw' >/dev/null 2>&1 &

OPENMW_DEBUG_LEVEL=INFO OPENMW_FPS_LOG=1 LIBGL_FPS=1 ./Morrowind.sh $GAME_ARGS >/dev/null 2>&1 &
GAME=\$!
echo \"openmw launcher pid: \$GAME\"
sleep $WAIT

if [ -x ./dev/keyinject ]; then
    ./dev/keyinject 88 || true
    sleep 4
    ./dev/keyinject 88 || true
    sleep 4
fi

pkill -x openmw 2>/dev/null || true
wait \$GAME 2>/dev/null || true
echo 'run finished'
"

echo "==> fetching logs and screenshots"
LOG=$(ssh "$DEV" "ls -t '$DEST/logs'/*.log 2>/dev/null | head -1")
if [ -n "$LOG" ]; then
    scp -q "$DEV:$LOG" "$SHOTS/"
    echo "--- log: $(basename "$LOG")"
    grep -a -E "openmw|OpenMW|Error|error|GL |OpenGL|Missing|Failed|failed|Screenshot" "$SHOTS/$(basename "$LOG")" | tail -80 || true
fi
ssh "$DEV" "ls -t '$DEST/userdata/openmw/screenshots'/*.png 2>/dev/null | head -3" | while read -r f; do
    [ -n "$f" ] || continue
    scp -q "$DEV:$f" "$SHOTS/"
done
ls -la "$SHOTS"
