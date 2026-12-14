#!/bin/bash
# Collect the runtime shared libraries and OSG plugins into
# port/build/deploy/libs. Runs inside the build container after OpenMW is built.
#
# Only direct DT_NEEDED entries are followed. Libraries the device already
# provides (glibc, libstdc++, SDL2, OpenAL, zlib, libmali/GL) are not shipped,
# and their dependency trees are not traversed.
set -euo pipefail

ROOT=/src
PREFIX="$ROOT/port/build/prefix"
BIN="$ROOT/port/build/openmw/openmw"
OUT="$ROOT/port/build/deploy/libs"
OSG_PLUGIN_SRC="$PREFIX/lib/osgPlugins-3.6.5"

rm -rf "$OUT"
mkdir -p "$OUT/osgPlugins-3.6.5"

# Our own libraries: gl4es, the glX shim and MyGUI.
cp -L "$PREFIX"/lib/libGL.so.1 "$OUT"/
cp -L "$PREFIX"/lib/libglxshim.so "$OUT"/
cp -L "$PREFIX"/lib/libMyGUIEngine.so.3.4.3 "$OUT"/
# Our decoders-only FFmpeg (build_ffmpeg), not Ubuntu's full build with its
# ~100 encoder/network/X11 dependencies. Same sonames, so OpenMW uses either.
for lib in libavcodec.so.60 libavformat.so.60 libavutil.so.58 libswscale.so.7 libswresample.so.4; do
    cp -L "$PREFIX/lib/$lib" "$OUT"/
done

# OpenSceneGraph itself.
for lib in "$PREFIX"/lib/libosg*.so.16[0-9] \
           "$PREFIX"/lib/libOpenThreads.so.21; do
    cp -L "$lib" "$OUT"/
done

# The OSG plugins OpenMW insists on at startup.
for plugin in bmp dae dds freetype jpeg osg png tga; do
    cp -L "$OSG_PLUGIN_SRC/osgdb_${plugin}.so" "$OUT/osgPlugins-3.6.5/"
done
cp -L "$OSG_PLUGIN_SRC/osgdb_serializers_osg.so" "$OUT/osgPlugins-3.6.5/"

# Provided by the device/firmware or by gl4es/libmali itself.
BLOCKLIST="^(linux-vdso|ld-linux|libc\.so|libm\.so|libdl\.so|libpthread\.so|librt\.so|libgcc_s\.so|libstdc\+\+\.so|libz\.so\.1|libSDL2|libopenal\.so|libGL\.so|libGLESv1_CM|libGLESv2|libEGL\.so|libresolv\.so|libnsl\.so|libutil\.so|libcrypt\.so|libanl\.so|libthread_db\.so|libmvec\.so|libwayland|libpulse|libasound|libdecor|libxkbcommon|libgbm\.so|libdrm\.so|libsystemd|libudev\.so)"

needed() {
    readelf -d "$1" 2>/dev/null | awk '/NEEDED/ {gsub(/\[|\]/, "", $5); print $5}'
}

resolve() {
    ldconfig -p | awk -v n="$1" '$1 == n {print $NF; exit}'
}

declare -A seen
queue=("$BIN")
for f in "$OUT"/*.so* "$OUT"/osgPlugins-3.6.5/*.so; do queue+=("$f"); done

while [ ${#queue[@]} -gt 0 ]; do
    f="${queue[0]}"
    queue=("${queue[@]:1}")
    while read -r name; do
        [ -n "$name" ] || continue
        if [[ "$name" =~ $BLOCKLIST ]]; then
            continue
        fi
        [ -n "${seen[$name]:-}" ] && continue
        seen[$name]=1
        # Already shipped (our own builds in the prefix).
        [ -f "$OUT/$name" ] && continue
        path="$(resolve "$name")"
        if [ -z "$path" ] || [ ! -f "$path" ]; then
            echo "warning: cannot resolve $name (needed by $(basename "$f"))" >&2
            continue
        fi
        cp -L "$path" "$OUT/$name"
        queue+=("$OUT/$name")
    done < <(needed "$f")
done

# Licences: one folder per component, plus the Ubuntu packages the remaining
# libraries come from (name, version, copyright file). The source of those exact
# versions is what port/scripts/ubuntu-sources.sh downloads for a release.
LIC="$ROOT/port/build/deploy/licenses"
rm -rf "$LIC"
mkdir -p "$LIC"
V="$ROOT/port/vendor"
mkdir -p "$LIC/openmw" "$LIC/openscenegraph" "$LIC/mygui" "$LIC/gl4es" "$LIC/ffmpeg"
cp "$V/openmw/LICENSE" "$V/openmw/AUTHORS.md" "$LIC/openmw/"
cp "$V/osg-openmw/LICENSE.txt" "$LIC/openscenegraph/"
cp "$V/mygui/COPYING.MIT" "$LIC/mygui/"
cp "$V/gl4es/LICENSE" "$LIC/gl4es/"
cp "$V/ffmpeg/LICENSE.md" "$V/ffmpeg/COPYING.LGPLv2.1" "$LIC/ffmpeg/"
: > "$LIC/ubuntu-packages.txt"
for f in "$OUT"/*.so*; do
    name="$(basename "$f")"
    # Our own builds have no package.
    [ -e "$PREFIX/lib/$name" ] && continue
    path="$(resolve "$name")"
    pkg="$(dpkg -S "$(readlink -f "$path")" 2>/dev/null | head -1 | cut -d: -f1,2 | cut -d: -f1)"
    [ -n "$pkg" ] || pkg="$(dpkg -S "$path" 2>/dev/null | head -1 | cut -d: -f1)"
    if [ -z "$pkg" ]; then
        echo "warning: no package for $name" >&2
        continue
    fi
    ver="$(dpkg-query -W -f='${Version}' "$pkg")"
    src="$(dpkg-query -W -f='${source:Package}' "$pkg")"
    echo "$name $pkg $ver $src" >> "$LIC/ubuntu-packages.txt"
    mkdir -p "$LIC/ubuntu/$pkg"
    cp "/usr/share/doc/$pkg/copyright" "$LIC/ubuntu/$pkg/" 2>/dev/null \
        || echo "warning: no copyright file for $pkg" >&2
done
sort -o "$LIC/ubuntu-packages.txt" "$LIC/ubuntu-packages.txt"

echo "==> collected $(find "$OUT" -type f | wc -l) files, $(du -sh "$OUT" | cut -f1)"
ls "$OUT" | sort
