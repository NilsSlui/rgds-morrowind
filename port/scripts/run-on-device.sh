#!/bin/bash
# Run the port over SSH for testing, pausing the muOS menu while it runs.
#
# Usage: port/scripts/run-on-device.sh [seconds]
set -euo pipefail

DEV="${DEV:-root@192.168.0.49}"
DEST="${DEST:-/mnt/sdcard/Ports/morrowind}"
SECS="${1:-90}"

ssh "$DEV" "
    set -e
    MENU_PID=\$(pgrep -x muos2.bin | head -1 || true)
    if [ -n \"\$MENU_PID\" ]; then
        kill -STOP \"\$MENU_PID\"
        echo \"paused menu pid \$MENU_PID\"
    fi
    cleanup_menu() {
        if [ -n \"\$MENU_PID\" ]; then kill -CONT \"\$MENU_PID\" 2>/dev/null || true; fi
    }
    trap cleanup_menu EXIT INT TERM
    cd '$DEST'
    nohup sh -c 'sleep $SECS; pkill -x openmw' >/dev/null 2>&1 &
    ./Morrowind.sh || true
    cleanup_menu
    trap - EXIT
"

echo "==> newest log:"
ssh "$DEV" "ls -t '$DEST/logs'/*.log 2>/dev/null | head -1" | while read -r f; do
    [ -n "$f" ] || continue
    ssh "$DEV" "tail -60 '$f'"
done
