#!/bin/sh
# Morrowind (OpenMW + GL4ES) on the Anbernic RG DS+.
# Launched from the muOS Apps menu or over SSH for testing.
set -u

# The port folder is wherever this script is (normally /mnt/sdcard/Ports/morrowind).
GAMEDIR="$(cd "$(dirname "$0")" && pwd)"
cd "$GAMEDIR" || exit 1

# Weston / Wayland
export XDG_RUNTIME_DIR=/run
export WAYLAND_DISPLAY=wayland-0
export SDL_VIDEODRIVER=wayland
export SDL_VIDEO_WAYLAND_ALLOW_LIBDECOR=0

# Keep config, saves and screenshots inside the port folder.
export XDG_CONFIG_HOME="$GAMEDIR/config"
export XDG_DATA_HOME="$GAMEDIR/userdata"

# Port libraries first, then the firmware's own.
# MW_EXTRA_LIBS: a folder searched first (A/B tests of single libraries).
export LD_LIBRARY_PATH="${MW_EXTRA_LIBS:+$MW_EXTRA_LIBS:}$GAMEDIR/libs:/usr/lib:/lib"
# OpenMW is a desktop-GL program; this lets OSG resolve GL entry points from
# the GL4ES libGL that SDL/GL4ES set up.
export LD_PRELOAD="$GAMEDIR/libs/libglxshim.so"

# GL4ES: GLES2 backend presented as OpenGL 2.1.
export LIBGL_ES=2
export LIBGL_GL=21
export LIBGL_NOBANNER="${LIBGL_NOBANNER:-1}"
# Streaming texture uploads; friendlier to the handheld's memory bandwidth.
export LIBGL_STREAM=1
# Prefix for gl4es' precompiled shader archive (this fork appends the suffix).
export OPENMW_USER_FILE_STORAGE="$GAMEDIR/userdata/openmw"

# The Mali driver has no S3TC hardware decompression; let OpenMW expand them.
export OPENMW_DECOMPRESS_TEXTURES=1

# SDL creates a GLES context; OpenMW then initialises GL4ES with it.
export OPENMW_GLES_VERSION=2

# Main (update/cull) thread on core 2, OSG draw thread on core 3, everything else on
# 0-1: both busy threads keep a core to themselves (+5-10% FPS). Set to "" to disable.
export OPENMW_AFFINITY="${OPENMW_AFFINITY-2;3;0-1}"

# OSG plugins shipped with the port.
export OSG_LIBRARY_PATH="$GAMEDIR/libs/osgPlugins-3.6.5"
export OSG_NOTIFY_LEVEL="${OSG_NOTIFY_LEVEL:-WARN}"
export OPENMW_DEBUG_LEVEL="${OPENMW_DEBUG_LEVEL:-ERROR}"

mkdir -p "$GAMEDIR/logs" "$GAMEDIR/config/openmw" \
         "$GAMEDIR/userdata/openmw/screenshots"
# First start: the port's default settings and controls. Never overwritten
# afterwards (OpenMW saves both when it quits).
for f in settings.cfg input_v3.xml; do
    [ -f "$GAMEDIR/config/openmw/$f" ] || cp "$GAMEDIR/config-defaults/$f" "$GAMEDIR/config/openmw/$f" 2>/dev/null
done
# Keep the 20 newest logs (this run's included).
ls -t "$GAMEDIR"/logs/morrowind-*.log 2>/dev/null | tail -n +20 | while read -r f; do rm -f "$f"; done
LOG="$GAMEDIR/logs/morrowind-$(date +%Y%m%d-%H%M%S).log"
exec > "$LOG" 2>&1

echo "=== Morrowind start $(date) ==="
echo "lcdswap=$(cat /sys/class/anbernic_misc/lcdswap 2>/dev/null)"

# The muOS frontend exclusively grabs the gamepad. Stop its parent loops and
# the frontend itself before starting; they restart the menu on exit.
frontend_stopped=0
loadapp_pid=$(pgrep -f '/mnt/vendor/ctrl/loadapp.sh' | head -1 || true)
dmenu_pid=$(pgrep -f '/mnt/vendor/ctrl/dmenu_ln' | head -1 || true)
muos_pid=$(pgrep -x muos2.bin | head -1 || true)
if [ -n "$muos_pid" ]; then
    [ -n "$loadapp_pid" ] && kill -STOP "$loadapp_pid" 2>/dev/null || true
    [ -n "$dmenu_pid" ] && kill -STOP "$dmenu_pid" 2>/dev/null || true
    kill -9 "$muos_pid" 2>/dev/null || true
    frontend_stopped=1
fi

# zram swap, as documented in RG_DS_PLUS.md.
zram_on=0
if [ "$(cat /sys/block/zram0/disksize 2>/dev/null)" = 0 ]; then
    echo zstd > /sys/block/zram0/comp_algorithm 2>/dev/null
    echo 512M > /sys/block/zram0/disksize 2>/dev/null
    mkswap /dev/zram0 >/dev/null 2>&1 && swapon /dev/zram0 2>/dev/null && zram_on=1
fi
# Volume buttons: the firmware leaves them to the running app (the menu
# does it itself), so a small helper handles them while the game runs.
volkeys_pid=
if [ -x "$GAMEDIR/volkeys" ]; then
    "$GAMEDIR/volkeys" &
    volkeys_pid=$!
fi

# Touch panel: the menu leaves tpctrl at 1 when it starts an app, and then
# touch fails in parts of the GUI (the Options window); 0 makes it work
# everywhere. Restored on exit (rgds-desktop does the same).
old_tp=$(cat /sys/class/anbernic_misc/tpctrl 2>/dev/null || true)
echo "tpctrl=$old_tp"
[ -n "$old_tp" ] && echo 0 > /sys/class/anbernic_misc/tpctrl 2>/dev/null

cleanup() {
    [ -n "$old_tp" ] && echo "$old_tp" > /sys/class/anbernic_misc/tpctrl 2>/dev/null &&
        echo "tpctrl restored to $old_tp"
    [ -n "$volkeys_pid" ] && kill "$volkeys_pid" 2>/dev/null
    if [ "$zram_on" = 1 ]; then
        swapoff /dev/zram0 2>/dev/null
        echo 1 > /sys/block/zram0/reset
    fi
    if [ "$frontend_stopped" = 1 ]; then
        [ -n "$loadapp_pid" ] && kill -CONT "$loadapp_pid" 2>/dev/null || true
        [ -n "$dmenu_pid" ] && kill -CONT "$dmenu_pid" 2>/dev/null || true
    fi
}
trap cleanup EXIT INT TERM

# The game data is not part of the package. Without it, explain on screen
# instead of letting OpenMW fail silently (file names are case-insensitive).
missing=
for esm in Morrowind.esm Tribunal.esm Bloodmoon.esm; do
    ls "$GAMEDIR/game/Data Files" 2>/dev/null | grep -qix "$esm" || missing="$missing $esm"
done
if [ -n "$missing" ]; then
    echo "game data missing:$missing (expected in $GAMEDIR/game/Data Files)"
    [ -x "$GAMEDIR/showimage" ] && "$GAMEDIR/showimage" "$GAMEDIR/missing-data.bmp" 60
    exit 1
fi

# MW_BIN: another openmw binary (A/B tests); default is the shipped one.
"${MW_BIN:-./openmw}" \
    --config "$GAMEDIR/config/openmw" \
    --resources "$GAMEDIR/resources" \
    --user-data "$GAMEDIR/userdata/openmw/" \
    --data "$GAMEDIR/game" \
    --data "$GAMEDIR/game/Data Files" \
    --fallback-archive Morrowind.bsa \
    --fallback-archive Tribunal.bsa \
    --fallback-archive Bloodmoon.bsa \
    --content Morrowind.esm \
    --content Tribunal.esm \
    --content Bloodmoon.esm \
    "$@"

echo "=== Morrowind exit $(date) status $? ==="
