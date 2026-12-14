# Morrowind for the Anbernic RG DS+

*The Elder Scrolls III: Morrowind* on the Anbernic RG DS+, using
[OpenMW](https://openmw.org) 0.51, the open-source reimplementation of the
Morrowind engine, with GL4ES for the handheld's OpenGL ES GPU.

<p align="center">
  <img src="docs/character-creation.png" width="560" alt="Morrowind's character creation on the RG DS+: Jiub on the prison ship on the top screen, the race menu with the character preview on the bottom touch screen">
</p>

**Unofficial.** Not affiliated with or endorsed by Bethesda Softworks,
ZeniMax, the OpenMW project or Anbernic. **No game data is included:** you
need your own copy of *Morrowind: Game of the Year Edition* (Morrowind +
Tribunal + Bloodmoon), for example from [GOG](https://www.gog.com).

## Features

- Runs at 30 FPS (capped) in towns and the wilderness; Vivec around 40 FPS
  uncapped.
- **Both screens:** the game on the top screen; on the bottom screen a live
  local map, and the menus (inventory, journal, dialogue, …) with touch
  controls, including swipe scrolling.
- Controller layout made for the RG DS+, which has no right stick: the face
  buttons look around, and an aim assist helps target objects.
- The opening tutorial explains the RG DS+ buttons instead of mouse and
  keyboard.
- Volume buttons work in the game; quick save on the Home button.

## Install

1. Download `morrowind-rgds-VERSION.zip` from
   [Releases](../../releases) and unpack it.
2. Copy `sdcard/Ports/morrowind` to the second SD card
   (`/mnt/sdcard/Ports/morrowind`), and `mmc/Roms/APPS` to `Roms/APPS` on the
   first (firmware) card.
3. Copy the **contents** of your game's `Data Files` folder to
   `Ports/morrowind/game/Data Files/`. `Morrowind.esm`, `Tribunal.esm` and
   `Bloodmoon.esm` must be directly in that folder.
   - **GOG:** install the game on a PC and copy `Data Files` from the install
     folder, or unpack the offline installer with
     [innoextract](https://constexpr.org/innoextract/) (on macOS:
     `brew install innoextract`):
     `innoextract setup_the_elder_scrolls_iii_morrowind_goty_*.exe`.
     The `.bin` file must be in the same folder. `Data Files` appears in the
     current folder.
     The small `GOG_Galaxy_…exe` from the "Download and install now" button
     is only a downloader for the GOG Galaxy client and contains no game
     files. On gog.com, under Account → Games → Morrowind, choose
     **Download offline backup game installers** (Windows) instead.
   - **Steam or CD:** copy `Data Files` from the install folder.
4. Start **Morrowind** from the main menu: **Apps → Apps → Morrowind**.
   Without the game files, the app shows a message explaining where they go.

Full instructions are in `INSTALL.txt` in the zip.

## Controls

| RG DS+ | Morrowind |
|---|---|
| Left stick | Move |
| X / B / Y / A | Look up / down / left / right |
| R1 | Activate (talk, open, take) |
| R2 | Attack / cast |
| L2 | Jump |
| L1 | Sneak |
| D-pad up / down | Ready weapon / ready spell |
| D-pad left / right | Inventory / journal |
| L3 | Rest |
| Start / Select | Menu / quick keys |
| Home | Quick save |
| Volume buttons | Volume |
| Bottom screen | Map; menus by touch (tap, drag, swipe to scroll) |

## Building

Everything builds in an arm64 Ubuntu 24.04 container (Docker or Podman):

```sh
./port/scripts/fetch-sources.sh   # pinned OpenMW, OSG, MyGUI, gl4es, FFmpeg
./port/build.sh all
./port/scripts/package.sh
```

See [`port/README.md`](port/README.md) for the build details, all engine
changes (`port/patches/`) and the performance work.

## Licence

This port and OpenMW are licensed under the GNU GPL v3 (`LICENSE`). The other
components and their licences are listed in
[`THIRD-PARTY-NOTICES.md`](THIRD-PARTY-NOTICES.md). Every release has the
complete corresponding source code attached. *Morrowind*, *Tribunal* and
*Bloodmoon* are © Bethesda Softworks LLC, a ZeniMax Media company.
