#!/bin/sh
# muOS Apps-menu entry for Morrowind: starts the port from the second SD card
# (/mnt/sdcard) or, if it is not there, from the first one (/mnt/mmc).
for dir in /mnt/sdcard/Ports/morrowind /mnt/mmc/Ports/morrowind; do
    [ -x "$dir/Morrowind.sh" ] && exec "$dir/Morrowind.sh"
done
echo "Morrowind: Ports/morrowind not found on either SD card" >&2
exit 1
