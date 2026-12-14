#!/bin/bash
# Sourced by the test scripts (bench.sh, gui-session.sh, gui-test.sh, live.sh).
# device_idle: fails if the muOS menu has launched an app (an emulator, a port) or
# Morrowind is already running, so tests never run alongside something else.
# Scripted input must only go to a running game: injected keys reaching the muOS menu
# can launch whatever is selected there (that once started a DS game in the background).
device_idle() {
    local out
    out=$(ssh "$DEV" 'D=$(pgrep -f "^/bin/bash /mnt/vendor/ctrl/dmenu_ln" | head -1)
        [ -n "$D" ] && ps -o pid,ppid,args | awk -v d="$D" "\$2==d && \$3 !~ /muos2.bin/ && \$3 != \"sleep\" {print}"
        pgrep -a -x openmw' || true)
    if [ -n "$out" ]; then
        echo "device busy, not starting a test:" >&2
        echo "$out" >&2
        return 1
    fi
}
