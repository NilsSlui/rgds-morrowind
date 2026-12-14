#!/bin/bash
# Builds the aarch64 binaries inside the Debian bookworm container.
# Invoked by port/build.sh; all paths are relative to the mounted workspace.
set -euo pipefail

ROOT=/src
VENDOR="$ROOT/port/vendor"
BUILD="$ROOT/port/build"
PREFIX="$BUILD/prefix"

mkdir -p "$PREFIX/lib" "$PREFIX/include/gl4es"

# Tuned for the RK3568's in-order Cortex-A55 cores.
OPT="${OPT_FLAGS:--O3 -mcpu=cortex-a55}"

log() { echo "==> $*"; }

apply_patches() {
    local repo="$1"
    shift
    local patch
    for patch in "$@"; do
        [ -f "$patch" ] || continue
        if git -C "$repo" apply --reverse --check "$patch" >/dev/null 2>&1; then
            log "patch already applied: $(basename "$patch")"
        else
            log "applying patch: $(basename "$patch")"
            git -C "$repo" apply "$patch"
        fi
    done
}

build_gl4es() {
    log "GL4ES (manual init, GLES2, no X11)"
    apply_patches "$VENDOR/gl4es" "$ROOT"/port/patches/gl4es/*.patch
    cmake -G Ninja -S "$VENDOR/gl4es" -B "$BUILD/gl4es" \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_C_FLAGS_RELEASE="$OPT -g -DNDEBUG" \
        -DNOX11=ON \
        -DNOEGL=ON \
        -DNO_LOADER=ON \
        -DNO_INIT_CONSTRUCTOR=ON \
        -DGLX_STUBS=ON \
        -DDEFAULT_ES=2 \
        -DCMAKE_INSTALL_PREFIX="$PREFIX"
    ninja -C "$BUILD/gl4es"

    # gl4es' CMakeLists forces its output directory to <source>/lib.
    local lib="$VENDOR/gl4es/lib/libGL.so.1"
    test -f "$lib" || { echo "libGL.so.1 not built" >&2; exit 1; }
    install -m 755 "$lib" "$PREFIX/lib/libGL.so.1"
    ln -sf libGL.so.1 "$PREFIX/lib/libGL.so"
    install -m 644 "$VENDOR/gl4es/include/gl4esinit.h" "$PREFIX/include/gl4es/"
    install -m 644 "$VENDOR/gl4es/include/gl4eshint.h" "$PREFIX/include/gl4es/"

    log "glXGetProcAddress shim"
    cc -shared -fPIC $OPT -o "$PREFIX/lib/libglxshim.so" "$ROOT/port/src/glxshim.c" -ldl
}

build_test() {
    log "GL smoke test"
    mkdir -p "$BUILD/glinfo"
    cc -O2 -g -rdynamic -o "$BUILD/glinfo/glinfo" "$ROOT/port/tests/glinfo.c" \
        -I"$PREFIX/include" \
        $(pkg-config --cflags sdl2) \
        -L"$PREFIX/lib" -lGL -lSDL2 \
        -Wl,-rpath-link,"$PREFIX/lib" \
        -Wl,-rpath,'$ORIGIN/../../lib'

    log "key injector"
    mkdir -p "$BUILD/tools"
    cc -O2 -o "$BUILD/tools/keyinject" "$ROOT/port/tests/keyinject.c"
    cc -O2 -o "$BUILD/tools/inputinject" "$ROOT/port/tests/inputinject.c"

    log "launcher helpers (shipped with the game)"
    cc -O2 -Wall -o "$BUILD/tools/volkeys" "$ROOT/port/src/volkeys.c"
    cc -O2 -Wall -o "$BUILD/tools/showimage" "$ROOT/port/src/showimage.c" $(pkg-config --cflags --libs sdl2)
}

# FFmpeg with only what OpenMW plays: the game's Bink videos (intro, logos, Bloodmoon),
# WebM/Ogg/Matroska videos from mods, and MP3/WAV/Ogg/FLAC sound and music.
# LGPL-2.1+ (no --enable-gpl, no external libraries), same library versions as
# Ubuntu's 6.1.1, so the OpenMW binary links against either.
build_ffmpeg() {
    log "FFmpeg 6.1.1 (decoders only)"
    mkdir -p "$BUILD/ffmpeg"
    (cd "$BUILD/ffmpeg" && "$VENDOR/ffmpeg/configure" \
        --prefix="$PREFIX" \
        --enable-shared --disable-static \
        --disable-programs --disable-doc \
        --disable-autodetect --disable-network \
        --disable-avdevice --disable-avfilter --disable-postproc \
        --disable-everything \
        --enable-protocol=file \
        --enable-demuxer=bink,matroska,ogg,mov,avi,wav,mp3,flac,aiff \
        --enable-decoder=bink,binkaudio_dct,binkaudio_rdft,vp8,vp9,theora,av1,mpeg4,h264 \
        --enable-decoder=mp3,mp3float,mp2,mp2float,vorbis,opus,flac,aac \
        --enable-decoder=pcm_s16le,pcm_s24le,pcm_s32le,pcm_u8,pcm_f32le,pcm_alaw,pcm_mulaw \
        --enable-decoder=adpcm_ms,adpcm_ima_wav \
        --enable-parser=vp8,vp9,av1,mpeg4video,h264,vorbis,opus,flac,mpegaudio,aac \
        --enable-bsf=vp9_superframe_split \
        --extra-cflags="$OPT")
    make -C "$BUILD/ffmpeg" -j"$(nproc)"
    make -C "$BUILD/ffmpeg" install
}

build_osg() {
    log "OpenSceneGraph (OpenMW fork, 3.6 branch)"
    apply_patches "$VENDOR/osg-openmw" "$ROOT"/port/patches/osg/*.patch
    cmake -G Ninja -S "$VENDOR/osg-openmw" -B "$BUILD/osg" \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_C_FLAGS_RELEASE="$OPT -DNDEBUG" \
        -DCMAKE_CXX_FLAGS_RELEASE="$OPT -DNDEBUG" \
        -DOSG_WINDOWING_SYSTEM=None \
        -DOPENGL_PROFILE=GL2 \
        -DOpenGL_GL_PREFERENCE=LEGACY \
        -DOPENGL_gl_LIBRARY="$PREFIX/lib/libGL.so" \
        -DOPENGL_INCLUDE_DIR=/usr/include \
        -DBUILD_OSG_APPLICATIONS=OFF \
        -DBUILD_OSG_EXAMPLES=OFF \
        -DBUILD_OSG_DEPRECATED_SERIALIZERS=OFF \
        -DBUILD_OSG_PLUGINS_BY_DEFAULT=OFF \
        -DBUILD_OSG_PLUGIN_BMP=ON \
        -DBUILD_OSG_PLUGIN_DAE=ON \
        -DBUILD_OSG_PLUGIN_DDS=ON \
        -DBUILD_OSG_PLUGIN_FREETYPE=ON \
        -DBUILD_OSG_PLUGIN_JPEG=ON \
        -DBUILD_OSG_PLUGIN_OSG=ON \
        -DBUILD_OSG_PLUGIN_PNG=ON \
        -DBUILD_OSG_PLUGIN_TGA=ON \
        -DOSG_TEXT_USE_FONTCONFIG=OFF \
        -DCMAKE_INSTALL_PREFIX="$PREFIX" \
        -DCMAKE_INSTALL_RPATH="$PREFIX/lib"
    ninja -C "$BUILD/osg"
    ninja -C "$BUILD/osg" install
}

build_mygui() {
    log "MyGUI 3.4.3"
    apply_patches "$VENDOR/mygui" "$ROOT"/port/patches/mygui/*.patch
    cmake -G Ninja -S "$VENDOR/mygui" -B "$BUILD/mygui" \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_CXX_FLAGS_RELEASE="$OPT -DNDEBUG" \
        -DMYGUI_RENDERSYSTEM=1 \
        -DMYGUI_BUILD_DEMOS=OFF \
        -DMYGUI_BUILD_TOOLS=OFF \
        -DMYGUI_BUILD_PLUGINS=OFF \
        -DMYGUI_DONT_USE_OBSOLETE=ON \
        -DMYGUI_STATIC=OFF \
        -DCMAKE_INSTALL_PREFIX="$PREFIX"
    ninja -C "$BUILD/mygui"
    ninja -C "$BUILD/mygui" install
}

build_openmw() {
    log "OpenMW 0.51.0"
    apply_patches "$VENDOR/openmw" "$ROOT"/port/patches/openmw/*.patch
    cmake -G Ninja -S "$VENDOR/openmw" -B "$BUILD/openmw" \
        -DCMAKE_BUILD_TYPE=Release \
        -DBUILD_LAUNCHER=OFF \
        -DBUILD_WIZARD=OFF \
        -DBUILD_OPENCS=OFF \
        -DBUILD_OPENCS_TESTS=OFF \
        -DBUILD_ESSIMPORTER=OFF \
        -DBUILD_MWINIIMPORTER=OFF \
        -DBUILD_BSATOOL=OFF \
        -DBUILD_ESMTOOL=OFF \
        -DBUILD_NIFTEST=OFF \
        -DBUILD_NAVMESHTOOL=OFF \
        -DBUILD_BULLETOBJECTTOOL=OFF \
        -DBUILD_DOCS=OFF \
        -DBUILD_NAVMESHTOOL=OFF \
        -DBUILD_OPENMW_TESTS=OFF \
        -DBUILD_COMPONENTS_TESTS=OFF \
        -DOPENMW_GL4ES_MANUAL_INIT=ON \
        -DOPENMW_USE_SYSTEM_OSG=ON \
        -DOPENMW_USE_SYSTEM_MYGUI=ON \
        -DOPENMW_USE_SYSTEM_BULLET=ON \
        -DOPENMW_USE_SYSTEM_ICU=ON \
        -DOPENMW_USE_SYSTEM_YAML_CPP=ON \
        -DOPENMW_USE_SYSTEM_SQLITE3=OFF \
        -DUSE_LUAJIT=ON \
        -DCMAKE_PREFIX_PATH="$PREFIX" \
        -DCMAKE_INSTALL_PREFIX="$PREFIX" \
        -DCMAKE_CXX_FLAGS="-I$PREFIX/include" \
        -DCMAKE_C_FLAGS_RELEASE="$OPT -DNDEBUG" \
        -DCMAKE_CXX_FLAGS_RELEASE="$OPT -DNDEBUG" \
        -DOSG_DIR="$PREFIX" \
        -DCMAKE_EXE_LINKER_FLAGS="-Wl,--allow-shlib-undefined -Wl,--export-dynamic" \
        -DOPENGL_gl_LIBRARY="$PREFIX/lib/libGL.so" \
        -DOPENGL_INCLUDE_DIR=/usr/include \
        -DCMAKE_BUILD_RPATH="$PREFIX/lib" \
        -DCMAKE_INSTALL_RPATH="$PREFIX/lib"
    # GLES2 rejects uniform initializers, which OpenMW's shaders use.
    python3 "$ROOT/port/scripts/fix-gles-shaders.py" "$BUILD/openmw/resources"
    # A few Lua binding translation units need several GB each; cap jobs.
    ninja -C "$BUILD/openmw" -j"${OPENMW_JOBS:-4}" openmw
}

case "${1:-all}" in
    gl4es) build_gl4es ;;
    test) build_test ;;
    osg) build_osg ;;
    ffmpeg) build_ffmpeg ;;
    collect) bash "$ROOT/port/scripts/collect-libs.sh" ;;
    mygui) build_mygui ;;
    openmw) build_openmw ;;
    all)
        build_gl4es
        build_test
        build_ffmpeg
        build_osg
        build_mygui
        build_openmw
        bash "$ROOT/port/scripts/collect-libs.sh"
        ;;
    *)
        echo "usage: $0 [gl4es|test|ffmpeg|osg|mygui|openmw|collect|all]" >&2
        exit 1
        ;;
esac

log "done: $1"
