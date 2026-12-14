#!/bin/bash
# Deploy the port to the RG DS+ over SSH.
#
# Usage:
#   port/scripts/deploy.sh            # program, libs, resources, configs
#   port/scripts/deploy.sh --game     # also copy the 1.8 GB Data Files
set -euo pipefail

DEV="${DEV:-root@192.168.0.49}"
DEST="${DEST:-/mnt/sdcard/Ports/morrowind}"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"

if [ ! -x "$ROOT/port/build/openmw/openmw" ]; then
    echo "openmw binary missing - build first (port/build.sh openmw)" >&2
    exit 1
fi

ssh "$DEV" "mkdir -p '$DEST/game' '$DEST/libs' '$DEST/resources' \
    '$DEST/config/openmw' '$DEST/userdata/openmw/screenshots' '$DEST/logs'"

echo "==> binary and resources"
scp -q "$ROOT/port/build/openmw/openmw" "$DEV:$DEST/openmw"
scp -q "$ROOT/port/build/openmw/defaults.bin" "$DEV:$DEST/defaults.bin"
tar -C "$ROOT/port/build/openmw" -cf - resources | ssh "$DEV" "tar -C '$DEST' -xf -"

echo "==> configs"
scp -q "$ROOT/port/build/openmw/openmw.cfg" "$DEV:$DEST/openmw.cfg"
ssh "$DEV" "mkdir -p '$DEST/config-defaults'"
scp -q "$ROOT/port/app/settings.cfg" "$ROOT/port/app/input_v3.xml" "$DEV:$DEST/config-defaults/"
# Development deploys reset the live config too (a package install only seeds it).
scp -q "$ROOT/port/app/settings.cfg" "$DEV:$DEST/config/openmw/settings.cfg"
scp -q "$ROOT/port/app/input_v3.xml" "$DEV:$DEST/config/openmw/input_v3.xml"
scp -q "$ROOT/port/app/alsoft.conf" "$DEV:$DEST/alsoft.conf"
scp -q "$ROOT/port/app/gamecontrollerdb.txt" "$DEV:$DEST/gamecontrollerdb.txt"
scp -q "$ROOT/port/app/Morrowind.sh" "$DEV:$DEST/Morrowind.sh"
if [ -x "$ROOT/port/build/tools/volkeys" ] && [ -x "$ROOT/port/build/tools/showimage" ]; then
    scp -q "$ROOT/port/build/tools/volkeys" "$ROOT/port/build/tools/showimage" \
        "$ROOT/port/app/missing-data.bmp" "$DEV:$DEST/"
else
    echo "warning: launcher helpers missing (port/build.sh test)" >&2
fi
ssh "$DEV" "chmod +x '$DEST/openmw' '$DEST/Morrowind.sh' '$DEST/volkeys' '$DEST/showimage' 2>/dev/null; true"

if [ -d "$ROOT/port/build/deploy/libs" ]; then
    echo "==> shared libraries"
    tar -C "$ROOT/port/build/deploy/libs" -cf - . | ssh "$DEV" "tar -C '$DEST/libs' -xf -"
else
    echo "warning: no port/build/deploy/libs yet; skipping libraries" >&2
fi

# Test tools and bench start scripts (port/scripts/bench.sh, gui-session.sh)
# live in dev/, out of the way of the game files.
if [ -x "$ROOT/port/build/tools/keyinject" ]; then
    echo "==> test tools (dev/)"
    ssh "$DEV" "mkdir -p '$DEST/dev'"
    scp -q "$ROOT/port/build/tools/keyinject" "$ROOT/port/build/tools/inputinject" \
        "$ROOT"/port/app/test-startup*.txt "$DEV:$DEST/dev/"
    ssh "$DEV" "chmod +x '$DEST/dev/keyinject' '$DEST/dev/inputinject'"
fi

if [ "${1:-}" = "--game" ]; then
    echo "==> game data (Data Files, ~1.8 GB)"
    tar -C "$ROOT/game" -cf - "Data Files" | ssh "$DEV" "tar -C '$DEST/game' -xf -"
fi

echo "==> Apps-menu entry"
ssh "$DEV" "mkdir -p /mnt/mmc/Roms/APPS/Imgs"
scp -q "$ROOT/port/app/Morrowind-app.sh" "$DEV:/mnt/mmc/Roms/APPS/Morrowind.sh"
scp -q "$ROOT/port/app/Imgs/Morrowind.png" "$DEV:/mnt/mmc/Roms/APPS/Imgs/Morrowind.png"
ssh "$DEV" "chmod +x /mnt/mmc/Roms/APPS/Morrowind.sh"

echo "==> done"
