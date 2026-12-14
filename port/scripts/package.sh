#!/bin/bash
# Build an installable zip of the port (without the game data) from the build
# outputs: port/build/package/morrowind-rgds-YYYYMMDD.zip, laid out like the
# two SD cards:
#   sdcard/Ports/morrowind/   -> second SD card (/mnt/sdcard), or the first one
#   mmc/Roms/APPS/            -> first SD card (/mnt/mmc): the Apps-menu entry
# Usage: port/scripts/package.sh   (after port/build.sh all)
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
B="$ROOT/port/build"
APP="$ROOT/port/app"
OUT="$B/package"
# VERSION: release name (the workflow passes the git tag); default: today.
NAME="morrowind-rgds-${VERSION:-$(date +%Y%m%d)}"
STAGE="$OUT/$NAME"

for f in "$B/openmw/openmw" "$B/openmw/defaults.bin" "$B/openmw/openmw.cfg" "$B/deploy/libs/libGL.so.1" "$B/tools/volkeys" "$B/tools/showimage" "$B/deploy/licenses/ubuntu-packages.txt"; do
    [ -e "$f" ] || { echo "missing $f - build first (port/build.sh all)" >&2; exit 1; }
done

rm -rf "$STAGE" "$OUT/$NAME.zip"
G="$STAGE/sdcard/Ports/morrowind"
mkdir -p "$G/config-defaults" "$G/game/Data Files" "$STAGE/mmc/Roms/APPS/Imgs"

cp "$B/openmw/openmw" "$B/openmw/defaults.bin" "$B/openmw/openmw.cfg" "$B/tools/volkeys" "$B/tools/showimage" "$G/"
cp "$APP/missing-data.bmp" "$G/"
cp "$APP/Morrowind.sh" "$APP/alsoft.conf" "$APP/gamecontrollerdb.txt" "$G/"
cp "$APP/settings.cfg" "$APP/input_v3.xml" "$G/config-defaults/"
cp -R "$B/deploy/libs" "$G/libs"
cp -R "$B/deploy/licenses" "$G/licenses"
cp "$ROOT/LICENSE" "$ROOT/THIRD-PARTY-NOTICES.md" "$G/licenses/"
cp "$ROOT/LICENSE" "$ROOT/THIRD-PARTY-NOTICES.md" "$STAGE/"
cp -R "$B/openmw/resources" "$G/resources"
chmod +x "$G/Morrowind.sh" "$G/openmw" "$G/volkeys" "$G/showimage"

cp "$APP/Morrowind-app.sh" "$STAGE/mmc/Roms/APPS/Morrowind.sh"
cp "$APP/Imgs/Morrowind.png" "$STAGE/mmc/Roms/APPS/Imgs/"
chmod +x "$STAGE/mmc/Roms/APPS/Morrowind.sh"

cat > "$G/game/Data Files/PUT THE GAME FILES HERE.txt" <<'EOF'
Copy the contents of Morrowind's "Data Files" folder (GOTY edition: Morrowind,
Tribunal and Bloodmoon) here:
  Morrowind.esm  Tribunal.esm  Bloodmoon.esm
  Morrowind.bsa  Tribunal.bsa  Bloodmoon.bsa
  BookArt/  Fonts/  Icons/  Meshes/  Music/  Sound/  Splash/  Textures/  Video/ ...
From a GOG install or a Steam/CD copy of the game. About 1.8 GB.
EOF

cat > "$STAGE/INSTALL.txt" <<'EOF'
Morrowind (OpenMW 0.51 + GL4ES) for the Anbernic RG DS+
=======================================================

Unofficial port. Not affiliated with Bethesda, ZeniMax, the OpenMW project or
Anbernic. This package contains the OpenMW engine and its libraries only:
you need your own copy of The Elder Scrolls III: Morrowind, Game of the Year
Edition (Morrowind + Tribunal + Bloodmoon), for example from GOG.com.

1. Copy sdcard/Ports/morrowind to the second SD card, so that it ends up as
   /mnt/sdcard/Ports/morrowind (the first card works too: /mnt/mmc/Ports/morrowind).
2. Copy mmc/Roms/APPS (Morrowind.sh and Imgs/Morrowind.png) into Roms/APPS on
   the first SD card (the firmware card, /mnt/mmc).
3. Copy the game's "Data Files" folder contents into
   Ports/morrowind/game/Data Files/ (about 1.8 GB):
   - GOG: install the game on a PC with GOG's offline installer (or GOG
     Galaxy) and copy "Data Files" from the install folder. Without Windows,
     extract the installer with innoextract (keep the .bin file next to it):
         innoextract setup_the_elder_scrolls_iii_morrowind_goty_*.exe
     and copy the "Data Files" folder it creates.
     The small GOG_Galaxy_...exe ("Download and install now") is only a
     downloader for the GOG Galaxy client, without game files. On gog.com
     choose "Download offline backup game installers" (Windows) instead.
   - Steam / original CD: copy "Data Files" from the install folder.
   Morrowind.esm, Tribunal.esm and Bloodmoon.esm must be directly inside
   game/Data Files/. If they are missing, the app shows a message instead
   of starting.
4. Start "Morrowind" from the main menu: Apps > Apps > Morrowind.

Your settings, controls, saves and screenshots are kept in Ports/morrowind
(config/, userdata/); logs go to logs/. Updating: copy the new files over the
old ones - config/ and userdata/ are never touched by the package.

Controls: left stick moves, X/B/Y/A look around, R1 activates, R2 attacks or
casts, L2 jumps, D-pad left/right open the inventory/journal, Start opens the
menu, Home quick-saves, volume buttons change the volume. The bottom screen
shows the local map; menus open there and can be used by touch.

Licences: OpenMW and this port are GPL-3.0 (LICENSE). The other components
and their licences are listed in THIRD-PARTY-NOTICES.md and in
Ports/morrowind/licenses/. The complete source code of this release is
published next to it (the -source.tar.xz and -ubuntu-sources.tar files).
EOF

(cd "$OUT" && COPYFILE_DISABLE=1 zip -qr -X "$NAME.zip" "$NAME")
echo "$OUT/$NAME.zip ($(du -h "$OUT/$NAME.zip" | cut -f1))"
