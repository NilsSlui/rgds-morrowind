# Morrowind for the Anbernic RG DS+

Port of **The Elder Scrolls III: Morrowind (GOTY)** to the Anbernic RG DS+
(RK3568, Mali-G52, 2x 1024x768 screens, 953 MB RAM, GLES-only libmali,
Weston/Wayland). User-facing install notes are in the top-level `README.md`;
this file documents the build and the engine changes.

## Approach

The original engine is Windows/Direct3D; the port uses **OpenMW 0.51.0**, the
open-source reimplementation, with **GL4ES** translating its OpenGL 2.1
rendering to the Mali's GLES2. This is the same stack the PortMaster OpenMW
port uses on RG353-class handhelds.

A small smoke test (`port/tests/glinfo.c`) already runs on the device:
SDL2 Wayland -> GLES2 context through libmali -> GL4ES manual init -> GL 2.1
rendering and buffer swap.

Key integration details:

- SDL creates an OpenGL ES 2.0 context (`OPENMW_GLES_VERSION=2`).
- OpenMW is built with `OPENMW_GL4ES_MANUAL_INIT=ON`; GL4ES is built with
  `NOX11`, `NOEGL`, `NO_LOADER`, `NO_INIT_CONSTRUCTOR`, `DEFAULT_ES=2`.
- OpenMW calls `initialize_gl4es()` after SDL made the context current, passing
  SDL's GL proc loader and the window-size callback.
- OSG resolves GL entry points through `glXGetProcAddress[ARB]`, which the
  manual-init GL4ES build does not export; `port/src/glxshim.c` provides them
  and is preloaded on the device.
- Builds happen in an arm64 Ubuntu 24.04 container: OpenMW 0.51 needs GCC 13
  for `<format>`; glibc 2.39 is older than the device's 2.41.

## Layout

```
game/                  extracted GOG GOTY data (Data Files/, 1.8 GB)
port/
  Containerfile        Ubuntu 24.04 arm64 build image
  build.sh             host entry point (podman or docker build + run)
  scripts/             fetch, build, deploy, package, bench and test scripts
  patches/<component>/ all changes to gl4es, OSG, MyGUI and OpenMW
  src/glxshim.c        glXGetProcAddress shim for OSG
  tests/               glinfo (rendering smoke test), keyinject, inputinject
  app/                 device launcher, Apps entry, settings, controls, bench start scripts
  vendor/              upstream sources (port/scripts/fetch-sources.sh), patched by the build
  build/               build trees and output (not part of the port payload)
```

## Build

From a clean checkout, fetch the pinned upstream sources first (gl4es fork,
OpenMW's OSG fork, MyGUI 3.4.3, OpenMW 0.51.0, FFmpeg 6.1.1); the build applies
`port/patches/*/` to them:

```sh
./port/scripts/fetch-sources.sh
./port/build.sh all            # everything, in the container
./port/scripts/package.sh      # installable zip, see Install
./port/scripts/release-sources.sh NAME   # NAME-source.tar.xz + NAME-ubuntu-sources.tar
```

FFmpeg is built decoders-only (`build_ffmpeg`: Bink, VP8/VP9/Theora/AV1/H.264
video; MP3/Vorbis/Opus/FLAC/AAC/PCM/ADPCM audio; LGPL, no external libraries)
instead of shipping Ubuntu's full build, which pulled in ~100 encoder, network
and X11 libraries. That took the shipped `libs/` from 180 MB to 86 MB.
`collect-libs.sh` also writes `deploy/licenses/` (all licence texts, and
`ubuntu-packages.txt` with the Ubuntu package and version of every system
library shipped), which the package includes.

Releases: push a tag `v*` and `.github/workflows/release.yml` builds
everything on an arm64 runner and attaches the zip, both source archives and
`SHA256SUMS` to a draft GitHub release.

Single components:

```sh
./port/build.sh gl4es     # GL4ES + shim + smoke test
./port/build.sh test      # launcher helpers (volkeys, showimage) and test tools
./port/build.sh ffmpeg    # decoders-only FFmpeg 6.1.1
./port/build.sh mygui     # MyGUI 3.4.3
./port/build.sh openmw    # OpenMW 0.51.0
./port/scripts/collect-libs.sh   # inside the container (see build-in-container.sh)
```

`port/build.sh all` does the whole chain, including collecting the shared
libraries. Checked 2026-12-14: a fresh copy of `port/` (no `vendor/`, no
`build/`) with `fetch-sources.sh` + `build.sh all` + `package.sh` builds a
byte-identical `openmw` and identical OSG/MyGUI libraries and resources
(`libGL.so.1` differs only in its embedded build time). The container image
itself (`ubuntu:24.04` + apt) is not pinned to a digest, so a much later build
may pull newer system libraries.

## Install

`port/scripts/package.sh` writes `port/build/package/morrowind-rgds-DATE.zip`
(no game data), laid out like the two SD cards, with `INSTALL.txt`:

- `sdcard/Ports/morrowind/` goes to the second card (`/mnt/sdcard`); the
  launcher works from wherever it is, and the Apps entry also looks in
  `/mnt/mmc/Ports/morrowind`.
- `mmc/Roms/APPS/` (`Morrowind.sh`, `Imgs/Morrowind.png`) goes to the first
  (firmware) card: the Apps-menu entry.
- The game's `Data Files` go to `Ports/morrowind/game/Data Files/`.

Settings and controls ship in `config-defaults/`; the launcher copies them to
`config/openmw/` only when missing, so updating by copying a new package over
an install keeps your settings, saves (`userdata/`) and logs. The zip contains
no game data at all: the new-game intro is the player's own
`Video/mw_intro.bik` (patch `0012`), and the launcher shows
`missing-data.bmp` (`showimage`) when the `.esm` files are not installed.

## Device

Deploy to `/mnt/sdcard/Ports/morrowind/`:

```sh
port/scripts/deploy.sh --game   # first time (also copies 1.8 GB Data Files)
port/scripts/deploy.sh          # code/libs/config only
```

Run over SSH for testing (pauses the muOS menu while OpenMW runs):

```sh
port/scripts/run-on-device.sh 120
```

The launcher is `port/app/Morrowind.sh`; it sets up Wayland, GL4ES, zram, and
passes the data/content arguments. Logs go to `logs/` (the 20 newest are kept), screenshots to
`userdata/openmw/screenshots/`. `deploy.sh` also puts the test tools and bench
start scripts in `dev/` (used by `bench.sh`, `gui-session.sh`, `gui-test.sh`);
the package leaves them out.

## Controls

Set in `port/app/input_v3.xml` (deployed to `config/openmw/`); the pad mapping
is `port/app/gamecontrollerdb.txt`.

The RG DS has no right stick, so the face buttons are a look pad (Nintendo
layout: X top, A right, B bottom, Y left). In menus OpenMW still uses A to
confirm, B to go back and the D-pad to move, whatever these bindings say.

| RG DS | Morrowind |
|---|---|
| Left stick | Move |
| X / B / Y / A | Look up / down / left / right (`camera sensitivity` 0.45, y 0.7) |
| R1 | Activate |
| R2 / L2 | Use (attack, cast) / jump |
| L1 | Sneak |
| D-pad up / down | Ready weapon / ready spell |
| D-pad left / right | Inventory / journal |
| L3 | Rest |
| Start / Select | Menu / quick keys (also for switching weapons and spells) |
| Home (guide) | Quick save |
| Volume + / − | Sound volume, 5% steps (`volkeys` helper, see below) |

The firmware leaves the volume buttons to the running app, so the launcher
starts `volkeys` (`port/src/volkeys.c`, built by `port/build.sh test`) next to
the game. It sets the default PulseAudio sink with `pactl`; volume up also
unmutes.

## Status

Working on device: OpenMW 0.51.0 + GL4ES reaches the main menu and plays
Morrowind at native 1024x768 (view distance 5000 with distant terrain, no shadows or
water shader), capped at 30 FPS; uncapped it now runs at ~46 FPS in Seyda Neen and
~48 FPS in Balmora (see Performance). Startup console scripts in `port/app/test-startup*.txt` can
jump straight into the opening interior or into Seyda Neen for testing.

Notable compatibility fixes (in `port/patches/` and the build scripts):

- GL4ES manual init via SDL Wayland, plus the `glxshim` preload for OSG's GLX
  references (link uses `-Wl,--allow-shlib-undefined`).
- GL4ES: NULL-safe PSA storage and shader `main` lookup.
- OpenMW: crash backtrace without gdb, skip missing debug-draw program,
  disable normals MRT (glColorMaski is unavailable on gl4es).
- Shaders: strip uniform initializers, inline core vertex/fragment helpers,
  remove @link so no-main helper shaders aren't compiled separately.
- Controller: firmware SDL mapping, OpenMW's default controller layout
  (see Controls), default "Player" name in controller menus (no physical
  keyboard on this device).
- The new-game intro is the game's own `mw_intro.bik` (OpenMW's default
  config names `new_game.webm`; patch `0012`), played through FFmpeg's Bink decoder.
- OpenMW `0007`: the local map (minimap, map window) was black on Mali. The
  map camera sat above the whole scene's bounding sphere and "disabled" fog
  with start = end = 10000000; both overflow mediump floats in Mali fragment
  shaders, so the fog came out NaN (black). The camera now stays within
  z -10000..30000 (Morrowind's terrain spans about -2200..19000) and the "no
  fog" values are 50000/60000 (40000/60000 for meshes with fog disabled);
  NIF fog is left alone for orthographic projections. The same fog values made
  the character preview (the doll in the inventory) a black silhouette.

## Bottom screen

The bottom screen shows the local map, full screen and centred on the player,
with door markers and the player arrow (OpenMW `0008`). It is drawn with the
game's own GL context: a second fullscreen SDL window on the other display gets
an EGL surface, and a last OSG camera switches to it, draws the MyGUI layer
`BottomMap` (the `BottomMap` window, a `LocalMapBase` like the HUD minimap) and
swaps it without vsync. Interiors are zoomed in 3x. It is redrawn at most
every 3rd frame, and only when the map moved or the arrow turned (plus every
~2 s): standing in Seyda Neen it costs 0.2-0.9 FPS (noise level; redrawing every
3rd frame regardless cost ~3%). `OPENMW_BOTTOM_SCREEN=0` turns it off, `OPENMW_BOTTOM_EVERY=N` sets
the frame interval, `OPENMW_BOTTOM_SHOT=1` writes `/tmp/openmw-bottom.ppm`
whenever `/tmp/openmw-bottom.request` exists. `test-startup-hud.txt` starts in
Seyda Neen with the HUD (minimap) and player controls enabled, as after
character creation.

Menus: while an in-game menu is open (inventory/map/magic/stats, journal and
books, dialogue, containers, trading, message boxes...), the menu layers
(`Windows`, `Modal`, `JournalBooks`, `DragAndDrop`, `Popup`, `ControllerButtons`,
`Pointer`) are drawn on the bottom screen instead of the map, checked for
changes every frame; the top screen keeps the world and the HUD. Also the Esc
menu (save/load dialogs, options), the title screen's menu (its artwork stays
on top) and message boxes with buttons go down. The console and loading
screens stay on top. Touch needs no mapping: Weston sends
the bottom panel's touches to the game window at the same 1024x768
coordinates, and SDL turns them into mouse events, so tapping and dragging
work on the menus (drag items, tabs, buttons). After each touch the GUI
cursor is moved off-screen, so a tapped widget doesn't keep its hover state and
tooltip (item details: the controller's Info button). While playing, a finger
moving is ignored (it would turn the camera) and a tap on the bottom screen
opens the menus on the Map tab instead of attacking. A touch is only passed to the
menus once it is clear what it is: a tap (pressed and released on lift-off), a
drag (pressed once the finger moves sideways, e.g. an item onto the doll) or an
up/down swipe, which scrolls the list, text or item grid under the finger (as
mouse-wheel notches, one per 30 px) without selecting anything. On maps a drag
still pans.

Other RG DS conveniences (OpenMW `0010`, `0011`, `0013`, `port/app/settings.cfg`):
- The left stick let go inside a menu or dialogue reaches the movement
  bindings (`0013`). Stock OpenMW gives stick events in menus only to the
  menus, so walking into a dialogue and releasing the stick there kept the
  player walking after it closed, until the stick moved again.
- The character-creation tutorial messages are rewritten for the RG DS
  controls and touch (keyed on the scripts' own text, only with controller
  menus on; they name the port's default bindings).
- The dialogue window is larger and placed clear of the controller button bar
  (`[Windows] dialogue x/y/w/h`; a `settings.cfg` that already exists keeps
  its own values).
- Aim assist: when the crosshair is not on anything usable and the view has
  been still for 3 frames, four extra rays ~12 px around it (once per resting
  pose) pick up small items next to it, e.g. the dagger on the census office
  table. `OPENMW_AIM_ASSIST=0` turns it off. No measurable cost (Vivec,
  same session: 37.9/38.5 FPS off, 38.9/39.0 on); an earlier version that
  searched every third frame cost 9% (each ray walks the whole scene graph).

Test scripts check first (`port/scripts/device-guard.sh`) that the muOS menu
has not launched another app and Morrowind isn't running, and `live.sh` sends
no input unless the game runs: injected keys once reached the menu between two
test runs and started a DS game in the background, which then halved the
frame rate of the following benchmarks.

Testing input over SSH: `port/tests/inputinject` (built by `build.sh test`)
creates a virtual touchscreen, mouse and keyboard and reads `tap X Y`,
`drag X1 Y1 X2 Y2 [MS]`, `rclick`, `key CODE`, `sleep S` from stdin;
`port/scripts/gui-session.sh NAME 'commands'` starts a game (`STARTUP=title`:
the title screen; `STARTUP=none`: a real new game) and runs them,
`shot` captures both screens to `port/build/bench/NAME/`. Right click opens
the menus, `key 36` (J) the journal. Functional checks over SSH (activation,
saving) and their pitfalls are in `port/PERFORMANCE.md`.

## Performance

How to benchmark, what one frame contains, experiments with their results and
the open leads: `port/PERFORMANCE.md`.

Measured with `port/scripts/bench.sh` (uncapped, view distance 5000, fixed spot,
clear weather at noon), original build vs. current build in the same session:

| | original | current | gain |
|---|---|---|---|
| Seyda Neen | 33.0-35.3 FPS | 45.0-46.7 FPS | +34% |
| Balmora | 35.8-37.5 FPS | 45.7-50.4 FPS | +31% |
| Vivec (Foreign Quarter) | 30.6-30.7 FPS | 39.4-40.1 FPS* | ~+30% |

\* Vivec's current figure is from a later session than its original one (OpenMW
`0009` alone: 33.0 -> 39.8 in one session); sessions drift by up to ~10%.

(Round 1, up to OpenMW `0004`: Seyda Neen ~41.6, Balmora ~47. Round 2 added
OpenMW `0005`/`0006` and MyGUI `0001`: mostly main-thread savings.)

In Vivec the main thread is the limit (99%, draw thread ~73%): culling with
lights (~40%), particle updates (~15%: osgParticle programs, emitters and
affectors, mostly lantern flames) and the crosshair focus raycast (~8.5%).
OpenMW `0009` stops simulating particle systems that were not drawn in the last
two frames (OSG's freeze-on-cull; they resume where they were, without a
burst): 33.0 -> 39.8 FPS there (same session; screenshots identical, a campfire
still animates when turned back to). `OPENMW_PARTICLES_ALWAYS=1` turns it off. Bench spot: `test-startup-vivec.txt` (noon,
clear, in front of the Foreign Quarter canton), `WAITCELL="(3, -10)"`. Note
that `Player->Position` takes degrees for the player and snaps to the ground,
so raised walkways that are still loading can't be used as a spot.

The game is CPU-bound (GPU ~45% busy): the OSG draw thread (OSG state handling,
gl4es, Mali driver per draw call, ~280 draws per frame) and the main thread
(update + cull) each fill an A55 core. What helped, all without visual changes:

- OSG (`patches/osg/0001-uniform-apply-fast-path.patch`): per-draw uniform
  handling was walking a `std::map<std::string>` of every uniform (54 active) and
  doing two `std::map` lookups per uniform per draw. Now: flat per-name-ID slots
  in `PerContextProgram`, a list of active uniform stacks in `State`, and
  incremental passes (a program that had a full pass this frame only re-applies
  stacks whose top changed and the draw's own uniform list; 97% of passes).
  Also skips the per-frame walk over all buffer-object sets when nothing was
  orphaned. Set `OSG_UNIFORM_STATS=1 OSG_NOTIFY_LEVEL=NOTICE` to log pass stats.
- OpenMW `0002`: the loading screen's framebuffer-copy callback ignored its
  one-shot flag, so after the first loading screen it copied the framebuffer
  (and rebuilt mipmaps) every frame.
- OpenMW `0003`: `OPENMW_AFFINITY="main;draw;rest"` (the launcher sets
  `2;3;0-1`) pins the main and draw threads to their own cores.
- OpenMW `0004`: skip resetting the scripted-collision flag of every physics
  object each frame when no object collided.
- OpenMW `0005`: object paging also merges herbs near the player (they were
  only merged far away, because picking one changes its mesh). A herb that is
  picked, or already picked when its cell loads, gets its own node again
  (the existing un-paging path); `canBeHarvested()` answers from the model for
  merged herbs. Seyda Neen: 284 -> 252 draws per frame.
- OpenMW `0006`: with `shaders compatibility` lighting (the GLES2 path) every lit
  object got a new StateSet + light uniforms every frame (allocations in cull,
  OSG state-graph churn, new uniforms on the draw side). They are now shared by
  objects with the same light list and refreshed in place, double-buffered like
  OpenMW's cache for the other lighting methods.
- MyGUI `0001`: layer nodes whose widgets are all hidden (closed windows, map
  markers, item grids) skip walking their render items every frame and rebuild
  them when shown again.
- gl4es `0003`: GLSL programs are only customized for clip planes, alpha test
  or shader blending (unused texture/texenv state no longer splits programs
  into variants: program switches went from ~155 to ~31 per frame); builtin
  material/fog/texture-matrix uniforms are skipped with one compare when
  unchanged; father/son uniform syncs skip when nothing changed.
  `LIBGL_COUNTERS=1` logs per-second counters (draws, program switches,
  uniform uploads...).

Tried without gain: GPU `performance` governor, `lighting method = legacy`,
`OSG_VERTEX_BUFFER_HINT=VBO`, larger object paging merge factor,
`force shaders`, `LIBGL_NOERROR`; `LIBGL_BATCH` crashes.

Tools: `LIBGL_DRAWDUMP=N` dumps N draw calls (program uniforms, textures,
blend, display list or not) 40 s after start; `OPENMW_PAGING_DEBUG=1` logs
objects that active-grid paging refuses to merge; `port/scripts/gui-test.sh`
opens and closes the game menu and takes screenshots;
`test-startup-night.txt` / `test-startup-balmora-night.txt` are the bench spots
at 22:00. `bench.sh` options are in its header (`STARTUP`/`WAITCELL`, `PERF=1`,
`BENCH_ENV`, `PIN`, `STATS_LIST`); `port/scripts/perf-stacks.py` aggregates
`perf script -F tid,comm,ip,sym,dso` call stacks per thread (`--focus SYM` for
callers/callees). For A/B tests the launcher takes `MW_BIN` (another openmw
binary) and `MW_EXTRA_LIBS` (a library folder searched first); the device keeps
the original build in `ab/prev` (+ original libGL in `ab/base`).

Remaining limits (60 FPS would need both threads ~30% cheaper again): both the
main thread (cull ~41%: ~2000 transforms, skinned NPCs, terrain quadtree; game
logic ~15%; focus raycast ~6%; update traversal ~11%) and the draw thread (~37%
inside libmali per draw call, ~250 draws per frame: ~150 objects the paging
heuristic leaves unmerged near the player, e.g. Bitter Coast tree leaves and
bark, lilypads, signposts, plus ~64 terrain layer passes) sit at ~97%. Raising
`object paging merge factor` *adds* draws (it also pages more small distant
objects). Not done because it would change behaviour or visuals: throttling
the focus raycast, fewer terrain layers / composite maps closer in, smaller
view distance, coarser small-feature culling.

Round 4 (2026-12-15, details in `port/PERFORMANCE.md`): active-grid object
paging buckets (OpenMW `0015`), no eager mechanics animation for paged objects
(`0014`), crosshair raycast cache (`0016`). Same-session A/B/A: ramp view
27.8 -> 32.3 FPS (+16.3%), Seyda Neen 43.9 -> 47.7 (+8.6%), Balmora
48.9 -> 53.4 (+9.2%), Vivec 40.2 -> 44.9 (+11.7%), at ~358 draws/frame on the
ramp (from ~531) and no visual changes.

Next steps:

- [x] Performance: off-screen particles paused (Vivec ~33 -> ~40 FPS).
- [x] Bottom screen: local map (see Bottom screen).
- [x] Bottom screen, step 2: in-game menus on the bottom screen with touch.
- [x] Check touch with the physical panel (2026-12-14). Started from the Apps
      menu, the panel did not work in the Options window: the menu leaves
      `/sys/class/anbernic_misc/tpctrl` at 1, which tests over SSH never see.
      `Morrowind.sh` sets it to 0 and restores it on exit.
- [x] Character creation and save/load (2026-12-14, scripted touch over SSH):
      the ship start, name (default "Player"), race, class (pick from list),
      birthsign and stat review menus work on the bottom screen by touch;
      saving is refused during character creation (as in the original game);
      quicksave (F5 / Home), quickload and loading through Esc > Load > OK > Yes
      work. Not covered: walking the ship-to-census-office route itself (the
      menus were opened with the console commands the chargen scripts use),
      the class questionnaire and custom class (needs a typed name).
- [x] Packaging (`package.sh`, `INSTALL.txt`, first-start config seeding,
      location-independent launcher, 20 newest logs kept) and source fetching
      (`fetch-sources.sh`); a fresh install from the zip was tested on the
      device, and a from-scratch build reproduces the current one.
