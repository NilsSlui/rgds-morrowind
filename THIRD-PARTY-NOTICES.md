# Third-party software

The release package contains the following software. Their licence texts are
in the package under `Ports/morrowind/licenses/` (collected by
`port/scripts/collect-libs.sh`). The complete corresponding source for every
release is published next to the release zip:

- `…-source.tar.xz`: this repository plus the exact upstream trees below.
  The changes for the RG DS+ are the patch files in `port/patches/`.
- `…-ubuntu-sources.tar`: the Ubuntu source packages of the system libraries,
  at the versions listed in `licenses/ubuntu-packages.txt`.

Both archives are built by `port/scripts/release-sources.sh`.

| Component | Version | Licence | Modified |
|---|---|---|---|
| [OpenMW](https://openmw.org) | 0.51.0 (`f4bec41`) | GPL-3.0-or-later | yes, `port/patches/openmw/` |
| [OpenSceneGraph](https://github.com/OpenMW/osg) (OpenMW fork) | `530d2ce` | OSGPL (LGPL-2.1 with exceptions) | yes, `port/patches/osg/` |
| [MyGUI](https://github.com/MyGUI/mygui) | 3.4.3 (`dae9ac4`) | MIT | yes, `port/patches/mygui/` |
| [gl4es](https://github.com/sisah2/gl4es) (OpenMW-compatible fork) | `5ac069d` | MIT | yes, `port/patches/gl4es/` |
| [FFmpeg](https://ffmpeg.org) | 6.1.1 | LGPL-2.1-or-later (decoders only, no GPL parts) | no (configuration only) |
| Bullet, Boost, ICU, LuaJIT, FreeType, libpng, libjpeg-turbo, yaml-cpp, LZ4, xz, bzip2, brotli, zlib/minizip, libxml2, uriparser, COLLADA DOM | Ubuntu 24.04 builds | various permissive licences (zlib, BSL-1.0, Unicode, MIT, FTL, BSD-style) | no |

Provided by the device firmware and not shipped: glibc, libstdc++, SDL2,
OpenAL Soft, PulseAudio, Wayland, the Mali GPU driver.

## Not included

*The Elder Scrolls III: Morrowind*, *Tribunal* and *Bloodmoon* are © Bethesda
Softworks LLC / ZeniMax Media Inc. No game data of any kind is part of this
repository or its releases; you need your own copy of the game. This project
is not affiliated with or endorsed by Bethesda, ZeniMax, the OpenMW project or
Anbernic.
