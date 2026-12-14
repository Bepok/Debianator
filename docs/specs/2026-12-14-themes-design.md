# Themes design

Date: 2026-12-14. Status: approved by the owner on 2026-12-14.
Parent design: [`2026-10-14-firmware-design.md`](2026-10-14-firmware-design.md).

## Why

Issue #2 (v1.1.1 feedback) asks for "support for ArkOS themes". ArkOS runs the same EmulationStation fork
(fcamod) on 640x480 handhelds, so its themes fit this image; players today get only carbon and cannot add their own.
This is the first of the three requests in #2 (themes, LÖVE games, a terminal), designed and built one at a time.

## Goals

1. The image ships **epicnoir** (decided with the owner) next to carbon.
2. Players add their own themes, any ArkOS or other ES theme, by copying the theme folder into `themes` on the `ROMS`
   partition from a PC, then picking it in ES under UI SETTINGS > THEME SET.
3. The README tells players how to do it.

## Non-goals and anti-goals

- No theme installer or downloader on the device (there is no network).
- No Debianator theme of our own yet: the owner wants one later, as its own design.
- No other bundled themes. nes-box (ArkOS's default) has no licence and its author asks that its graphics are not
  reused, so it is not shipped; players can add it themselves.
- **Anti-goal:** a theme the player adds breaks the boot or the game list. An unusable theme must leave carbon
  selectable.

## Approaches (decided with the owner: B)

- **A. Add-your-own only.** A `themes` folder on `ROMS`, nothing new bundled. Smallest, no licences to track.
- **B. Add-your-own plus bundled themes (chosen).** As A, and ship themes whose licence allows it. Of the themes
  ArkOS ships, gbz35, gbz35-dark, freeplay and epicnoir are CC BY-NC-SA, the same terms as carbon, which the image
  already ships; nes-box, switch and minimal have no licence. The owner picked epicnoir only.

## Design

### What ES already does

`ThemeData::getThemeSets()` lists every folder in `/etc/emulationstation/themes` and in
`~/.emulationstation/themes`. `ThemeSet` defaults to empty, which picks the first set by name, so with carbon and
epicnoir present carbon stays the default. A selected set that disappears falls back the same way. No ES patch is
needed.

### Bundled theme

- `versions.env` pins `ES_THEME_EPICNOIR_GIT=https://github.com/c64-dev/es-theme-epicnoir` at commit
  `105d2bb6b7986a55cb7e9dd073c6e18a3a61595b` (master on 2026-12-14).
- `scripts/fetch-apps.sh` and `scripts/tree.sh` add `es-theme-epicnoir` next to `es-theme-carbon`.
- `rootfs/customize.sh` copies it to `/etc/emulationstation/themes/epicnoir` without `.git`, as it does carbon.
- epicnoir has a folder for every system in `es_systems.cfg` except `heroes3`, which carbon lacks too.

### Player themes

- `ga36-roms-dirs` also creates `themes` on `ROMS`.
- `~ga36/.emulationstation/themes` is a symlink to `/roms/themes`, made at image build. On a 4 GB card, where
  `/roms` is a folder on the root filesystem, the same link works.
- A player theme with the same folder name as a bundled one replaces it in the list (the home path is read second).

### README

A "Themes" entry under Systems or the FAQ: copy the theme's folder (the one holding `theme.xml`) into `themes` on
`ROMS`, boot, Start > UI SETTINGS > THEME SET. Mention nes-box as an example players can add, and that very large
themes may be slow on 512 MiB. The Sources/Licence section credits epicnoir and carbon with their CC BY-NC-SA licence.

## Checks

- `tests/rootfs.sh`: epicnoir is in `/etc/emulationstation/themes`, without `.git`; the `themes` link exists and
  points at `/roms/themes`.
- `tests/roms-part.sh` (or wherever `ga36-roms-dirs` is tested): `themes` is created.
- On the device: carbon is the default after a fresh flash; switch to epicnoir and browse every system and launch a
  game; copy nes-box into `ROMS/themes` from a PC, see it listed and usable; check ES memory use with epicnoir and
  nes-box (VRAM limit in ES settings if it runs out).

## Left to the builder

- Exact README wording and where the entry sits.
- Whether the symlink is made in `customize.sh` or in `/etc/skel`.
- Which test file covers `ga36-roms-dirs`.
