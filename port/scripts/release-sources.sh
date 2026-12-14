#!/bin/bash
# Build the source archives that go next to a release zip (GPL/LGPL
# "corresponding source"):
#
#   NAME-source.tar.xz          this repository (scripts, patches, our code) plus
#                               the pinned upstream trees in port/vendor/
#                               (OpenMW, OSG, MyGUI, gl4es, FFmpeg) at the exact
#                               commits port/scripts/fetch-sources.sh fetches.
#                               The RG DS changes are the files in port/patches/.
#   NAME-ubuntu-sources.tar     the Debian/Ubuntu source packages of the shipped
#                               system libraries, at the versions listed in
#                               port/build/deploy/licenses/ubuntu-packages.txt
#                               (written by collect-libs.sh).
#
# Usage: port/scripts/release-sources.sh NAME     (NAME as used by package.sh)
# Needs: git, xz, and the build container (docker or podman) for the Ubuntu part.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
NAME="${1:?usage: $0 NAME}"
OUT="$ROOT/port/build/package"
WORK="$ROOT/port/build/release-sources"
LIST="$ROOT/port/build/deploy/licenses/ubuntu-packages.txt"
ENGINE="${CONTAINER_ENGINE:-$(command -v podman >/dev/null && echo podman || echo docker)}"

[ -f "$LIST" ] || { echo "missing $LIST - run port/build.sh collect first" >&2; exit 1; }
git -C "$ROOT" rev-parse --git-dir >/dev/null 2>&1 \
    || { echo "$ROOT is not a git repository" >&2; exit 1; }
if [ -n "$(git -C "$ROOT" status --porcelain)" ]; then
    echo "warning: uncommitted changes are NOT in the source archive" >&2
fi

rm -rf "$WORK"
mkdir -p "$WORK/$NAME-source/port/vendor" "$OUT"

echo "==> repository @ $(git -C "$ROOT" rev-parse --short HEAD)"
git -C "$ROOT" archive HEAD | tar -C "$WORK/$NAME-source" -xf -

for v in openmw osg-openmw mygui gl4es ffmpeg; do
    repo="$ROOT/port/vendor/$v"
    commit="$(git -C "$repo" rev-parse HEAD)"
    echo "==> $v @ $commit (pristine upstream; patches are in port/patches/)"
    mkdir -p "$WORK/$NAME-source/port/vendor/$v"
    git -C "$repo" archive HEAD | tar -C "$WORK/$NAME-source/port/vendor/$v" -xf -
    echo "$v $commit" >> "$WORK/$NAME-source/port/vendor/COMMITS.txt"
done

tar -C "$WORK" -cf - "$NAME-source" | xz -T0 -6 > "$OUT/$NAME-source.tar.xz"
echo "==> $OUT/$NAME-source.tar.xz ($(du -h "$OUT/$NAME-source.tar.xz" | cut -f1))"

echo "==> Ubuntu source packages"
# "source version" pairs, one per source package.
awk '{print $4, $3}' "$LIST" | sort -u > "$WORK/ubuntu-sources.txt"
mkdir -p "$WORK/$NAME-ubuntu-sources"
cp "$LIST" "$WORK/$NAME-ubuntu-sources/"
"$ENGINE" run --rm --platform linux/arm64 --user 0 \
    -v "$WORK":/work -w /work \
    docker.io/library/ubuntu:24.04 bash -euc '
        sed -i "s/^Types: deb$/Types: deb deb-src/" /etc/apt/sources.list.d/ubuntu.sources
        apt-get update -qq
        apt-get install -y -qq --no-install-recommends dpkg-dev ca-certificates >/dev/null
        cd "/work/'"$NAME"'-ubuntu-sources"
        while read -r src ver; do
            # Binary package versions can carry a binNMU suffix; the source
            # version is the same without it.
            echo "  $src $ver"
            apt-get source -qq --download-only "$src=$ver" \
                || apt-get source -qq --download-only "$src=${ver%build*}" \
                || echo "MISSING $src $ver" | tee -a MISSING.txt
        done < /work/ubuntu-sources.txt
        chown -R '"$(id -u):$(id -g)"' .
    '
if [ -f "$WORK/$NAME-ubuntu-sources/MISSING.txt" ]; then
    echo "warning: some source packages could not be downloaded (see MISSING.txt)" >&2
fi
tar -C "$WORK" -cf "$OUT/$NAME-ubuntu-sources.tar" "$NAME-ubuntu-sources"
echo "==> $OUT/$NAME-ubuntu-sources.tar ($(du -h "$OUT/$NAME-ubuntu-sources.tar" | cut -f1))"
