# Performance work: how to measure, what is known, where to look

Working notes for whoever continues the performance work on the Morrowind
(OpenMW 0.51) port for the RG DS+. Building, deploying and the device itself
are described in `port/README.md`, which also summarises the earlier
optimisation rounds (> Performance). Everything below was measured on an
RG DS+. Numbers are uncapped FPS unless stated (the game itself is capped at
30).

The scripts reach the device over SSH as root; set `DEV=root@<device-address>`
(otherwise they use a fixed address on a local network).

## The short version

- The game is CPU-bound. Two threads matter: the **main thread** (game logic,
  update and cull traversals) and the **OSG draw thread** (GL calls through
  gl4es into libmali). The GPU is ~45-55% busy.
- On the draw thread the cost is **per draw call**, ~70-90 us each, split
  roughly 1/3 OpenSceneGraph state handling, 1/3 gl4es, 1/6 libmali, rest
  libc/libstdc++. The profile is flat: no single hotspot is left. Fewer draw
  calls is what helps.
- Typical spots run 40-48 FPS uncapped. The only place measured below the
  30 FPS cap is **the deck of the prison ship facing the ramp into Seyda Neen**
  (the first view of the game): 24-28 FPS, draw-thread-bound, ~540 draws.
- Earlier rounds (see `port/README.md`) already took the easy wins in OSG,
  gl4es and OpenMW. Expect single-digit percentages from here on.

## How to benchmark

### Spots

Startup console scripts in `port/app/test-startup*.txt` put the player at a
fixed spot with fixed time and weather (`GameHour`, `ModRegion`,
`ChangeWeather`: random weather changes FPS by more than most experiments).

| Script | Spot | Limited by | Typical uncapped FPS (Dec 2026) |
|---|---|---|---|
| `test-startup-exterior.txt` (bench.sh default) | Seyda Neen, in town | both threads | 41-46 |
| `test-startup-boatexit.txt` | Ship deck, facing the ramp and town | draw thread | 24-28 |
| `test-startup-balmora.txt` (`WAITCELL=Balmora`) | Balmora | both | 45-50 |
| `test-startup-vivec.txt` (`WAITCELL="(3, -10)"`) | Vivec, Foreign Quarter | main thread | ~40 |

`Player->Position X Y Z ANGLE` takes degrees. Check the screenshot of every
run: with the same script, heading 46 once faced the town and later the deck
(not understood); 316 has been reliable for the ramp view.

### bench.sh

```bash
port/scripts/bench.sh NAME [Section/key=value ...]
```

- Starts a new game over SSH with the startup script (`STARTUP=`), waits for
  the cell (`WAITCELL=`, default Seyda Neen (-2, -9)), lets it settle, samples
  FPS, per-thread CPU (top), GPU load and OSG stats for 25 s, takes a
  screenshot, and writes `port/build/bench/NAME/` plus a summary.
- Settings overrides on the command line, e.g.
  `port/scripts/bench.sh comp2 "Terrain/composite map level=-2"`.
- `STATS_LIST='event;update;engine;rendering;frame_rate;cameraobjects'` adds
  scene counts to `osgstats.txt`. Take the median over the **last 300
  frames**; earlier frames include loading (2 or 4000+ drawables):
  ```bash
  grep -P "^    Visible number of drawables\t" port/build/bench/NAME/osgstats.txt \
    | cut -f2 | tail -300 | sort -n | awk '{a[NR]=$1} END {print a[int(NR/2)+1]}'
  ```
- `PERF=1` records a perf profile (`perf.txt`). The draw thread is the
  `openmw#TID` at ~99% in the summary's Threads line. Per-library split of one
  thread:
  ```bash
  awk -v t="TID:openmw" '$2==t {p=$1; sub("%","",p); d[$3]+=p; s+=p}
    END {for (k in d) printf "%5.1f%% %s\n", 100*d[k]/s, k}' \
    port/build/bench/NAME/perf.txt | sort -rn | head
  ```
  `port/scripts/perf-stacks.py` aggregates call graphs (needs a
  `--call-graph dwarf` recording, `PERF_ARGS`).
- `BENCH_ENV='LIBGL_COUNTERS=1'`: gl4es logs real GL draws, program switches
  and uniform uploads per second into `bench-log.txt`. Draws per frame =
  draws/s divided by FPS. At the ramp view: ~14,600 draws/s at 27 FPS = ~540
  per frame, the same as OSG's drawable count (terrain chunks do not hide
  extra passes there).

### A/B testing (do this, sessions drift)

The device's speed drifts by up to ~10% between sessions, and walking NPCs
change the draw count between runs of the same spot (533-563 at the ramp
view). Always run **A, B, A** in one session and treat differences under ~5%
as noise.

- Settings: the same binary with a `Section/key=value` override.
- Code: build the variant, then on the device make a folder with the binary
  **named `openmw`** plus `defaults.bin` and `openmw.cfg` next to it (OpenMW
  refuses to start without `defaults.bin` beside the binary):
  ```bash
  ssh "$DEV" 'mkdir -p /mnt/sdcard/Ports/morrowind/ab'
  scp port/build/openmw/openmw "$DEV:/mnt/sdcard/Ports/morrowind/ab/"
  ssh "$DEV" 'cd /mnt/sdcard/Ports/morrowind && cp defaults.bin openmw.cfg ab/'
  BENCH_ENV='MW_BIN=./ab/openmw' port/scripts/bench.sh variant
  ```
  For a switchable experiment, guard the change with an environment variable
  and pass it in `BENCH_ENV` (one binary, both variants).
- Libraries: `MW_EXTRA_LIBS=<dir>` puts a folder first on the library path.

### Pitfalls (each cost time once)

- `bench.sh` and `live.sh` find and stop the game with `pgrep/pkill -x openmw`.
  A binary with another name (`openmw-ab`) is not found: the run fails and the
  game keeps running. Use a folder with a binary named `openmw` (above).
- `bench.sh` overwrites the device's `config/openmw/settings.cfg` with the port
  defaults plus overrides and leaves it that way. Back up the player's
  `settings.cfg` and `input_v3.xml` first and copy them back afterwards.
- The test tools (`dev/inputinject`, `dev/keyinject`, startup scripts) are not
  in the release package. After a fresh install copy them again:
  `port/build/tools/{inputinject,keyinject}` and `port/app/test-startup*.txt`
  to `Ports/morrowind/dev/`.
- Screenshots from runs land in the player's `userdata/openmw/screenshots/`;
  delete them afterwards.
- Never start a run while the player is in a game (`pgrep -x openmw`); the
  scripts refuse to when the menu has launched something else.

- Binaries started from an `ab/` folder (`MW_BIN=./ab/x/openmw`) log six Lua
  errors at start (`scripts/omw/settings/menu.lua` ... `MWUI`/`Settings` is
  nil, `mwui/constants.lua`): some path is resolved relative to the binary.
  The installed `./openmw` logs none. Benchmarks are comparable as long as A
  and B both run from `ab/`, but functional tests must use the installed
  binary (copy it in place, keep the release as `openmw.release`).

### Functional checks (activation, saving) over SSH

Performance patches that touch object paging must be checked for gameplay,
not only screenshots. What works (December 2026):

- Start from `test-startup-hud.txt` (menus, controls, jumping... enabled as
  after character creation), not from `test-startup-exterior.txt`: without
  `EnableInventoryMenu` a container or herb activates but
  `ActionHarvest`/`ActionOpen` silently do nothing, and the other scripts leave
  `playercontrols` off.
- Activation only responds to the controller in practice; keyboard Space
  (`inputinject key 57`) did not activate. Over SSH this needs a virtual
  gamepad: a uinput device with the built-in pad's name and
  bus/vendor/product/version (`/sys/class/input/event5/device/id`) gets the
  same SDL GUID and mapping. Its evdev codes: R1 309, Start 311, A 304, B 305,
  X 307, Home (quick save) 310. Without one, test activation by hand.
- After using the console (or `--script-run`), MyGUI can keep keyboard focus,
  and `ControllerManager::buttonPressed` then switches player controls off on
  every button press: press Start twice (open and close the game menu) before
  R1. Don't close the menu with A or B, they also turn the camera.
- Aim with `Player->Position X Y Z ANGLE` plus `Player->SetAngle Z deg` /
  `Player->SetAngle X deg` (pitch, positive looks down) in the start script;
  `inputinject look` does not turn the camera.
- Check the result in the game, not in screenshots alone: the console
  (`Player->GetItemCount <id>`) and the log.
- Vanilla herbs open their container window (the vanilla meshes have no
  graphic-herbalism switch); X takes all.
- Paged test objects near the ship: the double gate `ex_de_sn_gate` at
  (-9577, -72338) and (-9752, -72155); `"ex_de_sn_gate"->Unlock` in the start
  script unlocks one leaf (stand at -9773 -72351 facing ~61 to aim at it);
  mushrooms `flora_bc_mushroom_08` at (-11884, -71353) (stand at
  -11884 -71440, Z 25.5, X 20), item `ingred_coprinus_01`.

Verified this way with OpenMW `0014`-`0016` (2026-12-15): the crosshair finds
paged doors and herbs, a herb container opens and gives its item, the
unlocked gate leaf swings open with no frozen copy left in its bucket, quick
save (Home) and quick load (F9) work, and the worst frame on a cell crossing
fell from ~300 ms (release) to ~100 ms.

## What one frame contains (ramp view, Dec 2026)

Counted with a temporary debug hook (a cull callback on the scene root that
listed every drawable of one frame with its node path, vertex count and
texture; called "the frame dump" below, not kept in the repository). Geometry
under `PositionAttitudeTransform/Group/Group/Group` was merged by object
paging; a parentless `Geometry` was a skinned body part; named paths were
ordinary, unmerged objects. 535 drawables:

| What | Draws | Vertices |
|---|---|---|
| Statics merged by object paging, except leaves | 169 | 46,700 |
| Bitter Coast tree leaves, also paged | 60 | 1,700 |
| Terrain chunks | 58 | 10,100 |
| NPC armour and clothing parts | 56 | 3,900 |
| Silt strider (every leg segment is a mesh) | 47 | 3,500 |
| Doors and gates (9 x `Ex_nord_door_01`, 3 parts each; gate) | 40 | 2,400 |
| Skinned NPC bodies | 30 | 6,300 |
| Lanterns (frame, post, base, glass pane `Box01`) | 27 | 1,500 |
| Unmerged plants, other objects, sky and water | 48 | 14,500 |

The Seyda Neen reference spot has ~290, the ship deck facing the stern ~265.

## Experiments and results

| Experiment | Result | Verdict |
|---|---|---|
| Merge alpha-blended geometry in near paging chunks too (OpenMW only does it for chunks > 1/8 cell, `objectpaging.cpp`, `setMergeAlphaBlending`) | Ramp: 543/563 -> 500 draws, 27.8/26.2 -> 28.2 FPS. Deck: 264 -> 200 draws, 42.1/41.5 -> 43.0 FPS. No visible difference in screenshots | Not worth it: within noise, and merged blended geometry is sorted once and writes no depth (risk of wrong leaf order up close) |
| `Terrain/composite map level` -1 and -2 | 27.0 and 27.5 FPS vs 27.1/26.5 baseline, same draw count; gl4es counters: 535 vs 533 GL draws per frame | No effect at the ramp view: near terrain is not split into many layer passes there |
| `Terrain/lod factor = 2` | 24.1 FPS, 661 drawables | Worse (more, smaller chunks) |
| Lantern `Box01` draws (16 x 8 vertices) suspected to be invisible helpers | They are the glass panes (`tx_window_pane.dds`), visible | Closed |
| Force `merge = true` for every paged object in active-grid chunks (ignore the cost/benefit test) | 543/545 -> 544 drawables, 26.6/26.4 -> 26.8 FPS, VmRSS 681 -> 685 MB | No effect: everything paged near the player is already merged; the separate objects (doors, gates, plants...) are not handled by object paging at all |

From earlier rounds (`port/README.md`): GPU governor, `lighting method =
legacy`, `force shaders` (slower), `OSG_VERTEX_BUFFER_HINT=VBO`, larger
`object paging merge factor` (adds draws), `LIBGL_NOERROR` gave nothing;
`LIBGL_BATCH` crashes; `-O3 -mcpu=cortex-a55` gave 2-5%.

## Leads, ranked

1. **Near objects that paging keeps but does not merge.** 9 doors = 27 draws
   at the ramp view, plus gates, unmerged plants and other one-off objects.
   What is known: doors pass `typeFilter`, reference collection and the
   active-grid model checks (`OPENMW_PAGING_DEBUG=1` only lists
   `chimney_smoke02.nif`, `ex_v_ban_hlaalu_01.nif` and
   `ex_waterfall_mist_01.nif` as refused; `meshes/d/ex_nord_door_01.nif` has
   no `.kf`). The per-model decision `merge = mergeBenefit > mergeCost`
   (`objectpaging.cpp`, cost = vertices x chunk size, benefit = how many other
   objects share its state sets x `object paging merge factor`) leaves
   objects with their own textures unmerged. Note that the frame dump cannot
   tell paged-but-unmerged objects from normal ones: both share their
   geometry with the model template, so their first node path is the
   template's. Doors that open are blacklisted from paging when they rotate
   (`World::rotateObject` -> `pagingBlacklistObject`), so merging them is safe.
   **Update:** forcing the merge for all paged objects changed nothing (see
   Experiments), so these objects never reach object paging: something before
   `createChunk`'s merge step keeps them out (not `typeFilter`, not the logged
   model checks). Next step: log, for one door's `RefNum`, each `continue` in
   `createChunk` and the result of `getPagedRefnums`, and check
   `Scene::addObject` (`pagedRefs`) and the `RefTracker` blacklist after the
   cell has loaded.
   **Resolved 2026-12-15:** they did reach paging chunks and were merged; then
   `MechanicsManager::add` -> `World::getAnimation` un-paged them right after
   loading. Fixed in OpenMW `0014`, and `ObjectPaging` now batches the whole
   active grid per cell bucket (`0015`) instead of per tiny terrain leaf:
   ramp 533 -> ~358 draws/frame, 27.8 -> 32.3 FPS. See "Round 4".
2. **Lanterns** (light objects, ~4 draws each) are never paged. The mesh could
   be merged while the light source stays a separate node; check for flicker
   controllers first.
3. **Silt strider**: 47 rigid leg segments. Merging rigid parts of an animated
   creature into one skinned mesh at load time would cut ~40 draws wherever a
   strider is in view. Large change.
4. **NPC equipment**: 5-10 draws per armoured NPC. Same idea as 3, larger.
5. **Focus raycast** (crosshair, every frame, 6-8.5% of the main thread in
   Vivec, `World::getFocusObject` in `worldimp.cpp`): cast every second frame
   while the camera is still and keep the result by `RefNum` (look it up again,
   never keep a `Ptr`: the object may be deleted in between). Helps
   main-thread-bound spots (Vivec), not the ramp view.
   **Done 2026-12-15 (`0016`):** Vivec 42.6/44.5/42.4 FPS in an A/B/A run
   (+4.7%).
6. **Per-draw overhead** (OSG `State::apply`, gl4es `realize_glenv` and
   `draw_renderlist` at the top of the draw thread profile). Earlier rounds
   took the big items; what is left is spread thin.

## Round 4 (December 2026)

### Where the time went

Baseline at the ramp view (noon, clear, uncapped): **27.7 FPS**, 533
drawables, ~14.3k GL draws/s (~531 draws/frame), `VmRSS` 688-710 MB,
`VmSwap` 0, draw thread 100%, main thread 76-80%, GPU 45%. `PERF=1` profile:
draw thread ~28% of samples (OSG ~9.5, gl4es ~8.1, libmali ~4.6,
libc/libstdc++ ~3.5), main ~25%, physics worker ~8%. gl4es counters:
~14.3k draws/s, ~19k uniform uploads/s, ~200 program switches/s. The frame
profile matches the previous notes: CPU-bound, flat per-draw cost, no single
hotspot.

### Finding 1: paging did merge doors and herbs, then mechanics un-paged them

`Scene::addObject` calls `MechanicsManager::add` for every object whose class
returns `useAnim()` (doors, containers/herbs, activators). `Objects::addObject`
then calls `World::getAnimation`, which calls `Scene::removeFromPagedRefs`
whenever the object is still paged. So every paged door, herb and container
was materialized as an individual scene object and blacklisted from paging
immediately after its cell loaded. Instrumenting `scene.cpp`, `objectpaging.cpp`
and `World::getAnimation` with `OPENMW_PAGING_DEBUG=1` showed
`scene: door ... paged=1` followed by `world: getAnimation unpages door
ref=...` for all 20 exterior doors. `createChunk` was not refusing them:
`ex_nord_door_01.nif` (160 verts) passed with `merge=1` (cost 20-40, benefit
250+). The frame dump only looked unmerged because the paged copy was
un-paged before drawing.

Fix (`port/patches/openmw/0014-defer-mechanics-for-paged-objects.patch`):
skip `mechanics->add` while the object's base node is the paged placeholder,
and call it in `Scene::removeFromPagedRefs` when the object is really
materialized (opened, harvested, moved, animated, blacklisted). Guard:
`OPENMW_PAGED_DEFER_MECHANICS=0` disables it (default on).

Alone at the ramp this only replaced 27 named door draws with 3-per-chunk
merged draws in the old tiny chunks (+0.5 FPS, ~+2%, noise edge). Combined
with Finding 2 it matters much more, because doors/herbs now merge with the
rest of their cell: ramp A/B/A with the final binary, **30.8 / 34.0 / 31.0
FPS** (`OPENMW_PAGED_DEFER_MECHANICS=0` / default / `=0`), **+9.9%**.

### Finding 2: active-grid object paging split the scene into tiny chunks

The terrain quadtree renders the 3x3 active cells around the player as many
small leaves (0.125/0.25/0.5 cell). `ObjectPaging` merges per terrain leaf, so
at the ramp view the paged statics were **229 draws for 48 unique textures**
(worst: 60 draws of `tx_bc_leaves_02`, 57 of them 10-vertex leaf quads,
because each tree sat in a different leaf). Fix
(`port/patches/openmw/0015-active-grid-object-batching.patch`):

- Terrain's `QuadTreeWorld` gets an extra child group `Active Paging Root`
  under the terrain root (added/removed with the quadtree root on
  enable/disable).
- `ObjectPaging` no longer returns paged nodes for `activeGrid` terrain
  leaves. Instead `getPagedRefnums(activeGrid, ...)` builds fixed buckets of
  `OPENMW_PAGING_BATCH` cells (default **0.5**, `0` disables batching and
  restores the old terrain-leaf path) with the normal `createChunk`
  active-grid code (same skip checks, collisions, ref tracking).
- Each bucket is a PAT at the bucket centre holding the merged chunk;
  `RefnumSet` gives the paged refnums to `Scene::addObject`.
- `blacklistObject`/`enableObject` rebuild only the affected bucket; changing
  the active cell grid drops/creates buckets; locked-tracker state is cleared
  on `unlockCache`. Far paging and interiors stay on the old path.

At the ramp view the old active paged statics + doors + plants (229 + 40 + 19
= 288 draws) become **103 paged draws = 55,118 verts** (63 unique textures);
unmerged doors/gates disappear from the frame dump, plants go 19 -> 8
(remaining are moss/tree statics with their own state). Draw calls per frame
drop ~531 -> ~358 (~-33%).

Tests of bucket size (ramp/Balmora): 0.5 is the default; 0.25 Balmora was
52.6 FPS vs 0.5 at 53.6/52.8 FPS in the same session (neutral/slightly worse),
so 0.5 stayed.

### Final A/B/A benchmark (same session, baseline binary vs final binary)

Both runs use the shipped libraries; only `MW_BIN=./ab/base/openmw` vs
`./ab/opt/openmw` differs. `LIBGL_COUNTERS=1` gives draws/frame (draws/s
divided by median FPS). All spots stop at the same camera and fixed
time/weather.

| Spot | Baseline A1/A2 FPS | Final B FPS | Gain | Draws/frame A -> B | VmRSS A -> B | VmSwap |
|---|---|---|---|---|---|---|
| Ship deck/ramp (`test-startup-boatexit.txt`) | 27.95 / 27.67 (avg 27.81) | **32.34** | **+16.3%** | 531 -> 358 | 700 -> 674 MB | 0 |
| Seyda Neen (`test-startup-exterior.txt`) | 43.95 / 43.84 (avg 43.90) | **47.65** | **+8.6%** | 300 -> 200 | 692 -> 699 MB | 0 |
| Balmora (`test-startup-balmora.txt`, `WAITCELL=Balmora`) | 47.42 / 50.44 (avg 48.93) | **53.42** | **+9.2%** | 260 -> 180 | 698 -> 668 MB | 0 |
| Vivec (`test-startup-vivec.txt`, `WAITCELL="Vivec, Foreign Quarter (3, -10)"`) | 39.96 / 40.44 (avg 40.20) | **44.89** | **+11.7%** | 343 -> 231 | 648 -> 647 MB | 0 |

GPU load 45->50%, 61->67%, 52->60%, 58->66% respectively (still well below
100%); main/draw threads: ramp draw 99%/main 86%, Vivec main 99%/draw 94%.
The ramp view clears 30 FPS uncapped with the full feature set; the other
three spots improve 8.6-11.7% with no regression. Note the ramp figure is
sensitive to device session: earlier runs of this build family measured
33.2-34.2 FPS, so A/B/A within one session is the number to trust.

Screenshot checks (every spot, base1/base2 vs final): ramp mean abs diff
0.95-1.38 (baseline noise 1.15), Balmora 0.08-0.10 (noise 0.03), Vivec
0.19-0.20 (noise 0.01), Seyda Neen 2.6 (noise 1.35); the Seyda Neen delta is
a wandering NPC on the hill and water/cloud animation, the rest are
pixel-level/flicker differences. Side-by-side images show identical
geometry, terrain and fog. Night screenshots (Seyda Neen 22:00) baseline vs
final: top mean 0.90, p99 9, 0.13% pixels >16; bottom mean 0.22; lantern
lighting and flicker look the same.

Functional checks with the final binary: loading a new game at each spot,
opening the wooden Census & Excise load door (paged, blacklisted on
activation, focus tooltip shown, teleport works), and night/day screenshots;
no crashes, no swap, RSS stays ~650-700 MB.

### Finding 3: crosshair focus raycast cache (Vivec/main thread)

`port/patches/openmw/0016-cache-focus-raycast.patch`: in
`World::updateFocusObject`, while the camera pose is still and no GUI is
open, cast the focus ray every second frame and reuse the result by RefNum
(looked up again each frame, never a stored Ptr). Any camera movement,
GUI mode, or object disappearance recomputes; gameplay activation still
calls `getFocusObject()` fresh. Guard: `OPENMW_FOCUS_CACHE=0`.

Vivec A/B/A (`OPENMW_FOCUS_CACHE=0` / default / `=0`) in one session:
**42.6 / 44.5 / 42.4 FPS** (+4.7%); main thread stays the limiter at 98-99%
while draw thread rises 88->93%. Ramp view (draw-bound) and other spots are
unchanged within noise.

### Experiments that did not work (numbers)

| Experiment | Result | Verdict |
|---|---|---|
| gl4es sampler uniform cache: store `cache_offs` in `texunit_t` and read the sampler from the uniform cache instead of a khash lookup per texunit per draw | Ramp A/B/A (`LIBGL_TEXUNIT_CACHE=0` / on / `=0`): 34.2 / 34.0 / 33.1 (middle run's 33.96 computed manually across midnight; bench-report lost its window at 00:00) | No measurable change (under noise); reverted, kept out of patches |
| Bucket size 0.25 vs 0.5 at Balmora | 52.6 vs 53.6/52.8 FPS same session | No gain; 0.5 kept |
| An early Balmora run showed 48.9 FPS with batching vs 52.6 off | Repeated A/B/A later: baseline 47.4/50.4, final 53.4 FPS; the 48.9 was session drift | Rejected as drift, not regression |
| Merging alpha-blended geometry in near paging chunks (from earlier notes) | ~500 draws, 28.2 FPS; no visible difference | Not used; active bucket 0.5 already uses the normal merge threshold |

### Remaining leads (after round 4)

- **Lanterns/lights**: 27 draws (11 lantern + 16 `Box01` glass panes) remain
  unmerged because `REC_LIGH` is not in `typeFilter`; their meshes could be
  batched like statics while keeping the LightSource/controller node. Needs
  care for flicker, scripts moving/disabling lights, and light attach point.
- **Silt strider**: still 47 draws (18+18 leg segments with 2 textures, 11
  other textures). A rigid-to-skinned merge (RigGeometry per texture, using
  the existing animated bones) would cut ~34 draws wherever one is in view.
- **NPC equipment/body parts**: 77 armour/clothes + 32 skinned body draws at
  the ramp view; merging parts per skeleton/texture is the same kind of
  change as the strider, larger.
- **Terrain**: 58 draws remain (one per terrain chunk); no cheap reduction
  without changing LOD/visuals.
- **Remaining paged active buckets**: 103 draws for 63 unique textures; a
  per-state-set canonicalisation (identical textures/materials from different
  NIF templates) could shave some of the remainder. Far paging still uses
  terrain chunks.
- **Focus raycast**: could go further (e.g. 3 frames, or skip more main
  thread work) but 1-frame lag already buys 4.7% in Vivec.
- **Per-draw CPU**: profile is flat (OSG/gl4es/libmali); micro-optimising
  gl4es lookup paths was below noise. Bigger wins remain draw-count cuts
  (lights, actors, strider) or a non-default visual trade-off.
