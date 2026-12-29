# A-29B Super Tucano – DCSBrasil: Release Notes (`v2.2.0`)

> **Project Identity:** **A-29B Super Tucano – DCSBrasil** for DCS World, a fork of the open-source module [`luizrenault/a-29b-community`](https://github.com/luizrenault/a-29b-community). **Authors and contributors:** Luiz Renault, Milaré, PaKo, Malamem, Athos, Dino, Jorge Rodrigues, Paoladelf, Farias, Skypork, CubeBoy, Rudel\_chw, EDAV, Urbi, Nosajthedevil, GOA -\_Max\_, gheoss, Pipo, 1Retalha, FellOmega-Rep, and others.
>
> Includes everything from [`v2.1.2`](https://github.com/peniku/a-29b-BR/releases/tag/v2.1.2) and earlier.

## In short
- **The `HSD` page is now a real navigation page:** larger map, route lines, ground speed and wind.
- **The `HUD` page of the CMFDs shows a copy of the HUD.**
- **Propeller reverse takes 3 seconds**, as reported by a pilot.
- **The cockpit sounds different with the canopy open.**
- **HUD, CMFD and wind fixes**, and the FLIR turret is now grey.

This version was flown and approved in DCS, except the open canopy sound, which was added later and only checked outside of the game.

> **Downloaded `v2.2.0` before the open canopy sound was added?** Download it again: the file was replaced on December 27, 2026. Everything else is the same.

## `HSD` page
- **The compass rose is three times larger** in `DEP` and twice as large in `CTR`. A ring shows half of the range, and the smallest range is now 10 NM.
- **Route:** lines join the waypoints in order. The `ROUT` button hides them.
- **On the map:** heading, selected heading (cyan) and ground track (green diamond). When the waypoint is behind you, its arrow moves to the inner ring.
- **Below the map:** bearing, distance and time to the waypoint, ground speed, track and wind.
- **The aircraft symbol is now thin**, also on the `ADHSI`.

## `HUD` page of the CMFDs
- It showed only the FLIR picture. It now shows the same symbols as the HUD, in the same modes, on the four CMFDs.
- The brightness is the one of the CMFD, so you can read it with the HUD dimmed.
- There is no outside view behind the symbols, to save FPS. The range arc of the rocket sight is a complete circle on this page.

## Propeller reverse
- The blades take 3 seconds to change, in both directions. It was instant.
- The forward thrust fades first, then the reverse thrust builds up with the engine.
- **After a bounce with reverse selected, full thrust also needs up to 3 seconds to come back.**

## Open canopy sound
- With the canopy open, the propeller, exhaust and turbine are louder and clearer, as heard from outside. The sound changes together with the movement of the canopy.
- If the canopy is lost in flight, there is also strong wind, which grows with speed.
- With the canopy closed, the sound is the same as before.
- Please report if it is too loud, too quiet, or can be heard in external views.

## Fixed
- **Waypoints were drawn 15 % too far away** on the `HSD`, and so was the selected one on the `ADHSI`. They were also drawn over the button labels.
- **HUD symbols showed outside of the glass** when you looked from the side.
- **In a dive with crosswind**, the flight path marker was too far to the side and the bomb fall line was tilted.
- **Wind on the `NAV` page:** crosswind showed as zero and the direction was reversed.
- **`DTE` page:** groups blinked as failed when nothing was wrong, and a file was read from the disk 50 times per second.
- **`SMS` page:** two buttons of the left CMFD changed the bomb mode without a bomb selected.
- **`MENU 1` page:** `MSMD RST` and `SG RST` now work.

## FLIR turret
It was almost black. It is now medium grey, as in photos of the real aircraft, with every livery.

## Known issues
- The automatic magnetic variation of the UFCP `NAV MISC` page shows a wrong number.
- `DTE` still shows failures on maps with no folder in `DTC` (only Caucasus, Nevada and Syria have one).
- The `POL` button changes the legend, but does not invert the picture.
- The ventral tank and the smoke pods may be "not available" on some servers.
- The other known issues of [`v2.0.0`](https://github.com/peniku/a-29b-BR/releases/tag/v2.0.0) still apply.

## Installation
1. Download **`A-29B-v2.2.0.zip`** below. It is the full module, not a patch.
2. **Delete the previous `A-29B` folder** first.
3. Extract the new folder into `Saved Games\DCS\Mods\aircraft\`.

In multiplayer, use the **same version on the server and on every client**.
