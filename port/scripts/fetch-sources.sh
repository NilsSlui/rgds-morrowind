#!/bin/bash
# Fetch the pinned upstream sources into port/vendor/ (for a clean checkout).
# The RG DS changes are not committed there: port/build.sh applies
# port/patches/<component>/*.patch to these trees before building.
# Usage: port/scripts/fetch-sources.sh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
VENDOR="$ROOT/port/vendor"
mkdir -p "$VENDOR"

fetch() {
    local name="$1" url="$2" commit="$3" tag="${4:-}"
    if [ -d "$VENDOR/$name/.git" ]; then
        echo "==> $name: already present ($(git -C "$VENDOR/$name" rev-parse --short HEAD))"
        return
    fi
    echo "==> $name: $url @ $commit"
    git init -q "$VENDOR/$name"
    git -C "$VENDOR/$name" remote add origin "$url"
    git -C "$VENDOR/$name" fetch -q --depth 1 origin "$commit"
    git -C "$VENDOR/$name" checkout -q FETCH_HEAD
    if [ -n "$tag" ]; then
        # OpenMW's build records the latest tag's hash (shown on the title screen)
        git -C "$VENDOR/$name" fetch -q --depth 1 origin "refs/tags/$tag:refs/tags/$tag"
        [ "$(git -C "$VENDOR/$name" rev-parse "$tag^{commit}")" = "$commit" ] \
            || { echo "$name: tag $tag is not $commit" >&2; exit 1; }
    fi
}

# GL4ES fork with OpenMW manual-init support
fetch gl4es https://github.com/sisah2/gl4es.git 5ac069d82ad8ca2cc3c574484e4c5bad880db83e
# OpenSceneGraph, OpenMW's 3.6 fork
fetch osg-openmw https://github.com/OpenMW/osg.git 530d2ced01f07d49c76985e0c6b7de5c9883f0b2
# MyGUI 3.4.3
fetch mygui https://github.com/MyGUI/mygui.git dae9ac4be5a09e672bec509b1a8552b107c40214
# OpenMW 0.51.0
fetch openmw https://github.com/OpenMW/openmw.git f4bec41444214a7903bebd178389ca22ca13f646 openmw-0.51.0
# FFmpeg 6.1.1 (the version Ubuntu 24.04 builds OpenMW against), built with only
# the decoders and demuxers the game needs (see build_ffmpeg)
fetch ffmpeg https://github.com/FFmpeg/FFmpeg.git e38092ef9395d7049f871ef4d5411eb410e283e0 n6.1.1
