# A-29B Super Tucano – DCSBrasil: Release Notes (`v2.0.0`)

> **Project Identity:** **A-29B Super Tucano – DCSBrasil** for DCS World, a fork of the open-source module [`luizrenault/a-29b-community`](https://github.com/luizrenault/a-29b-community). **Authors and contributors:** Luiz Renault, Milaré, PaKo, Malamem, Athos, Dino, Jorge Rodrigues, Paoladelf, Farias, Skypork, CubeBoy, Rudel\_chw, EDAV, Urbi, Nosajthedevil, GOA -\_Max\_, gheoss, Pipo, 1Retalha, FellOmega-Rep, and others.
>
> Includes everything from [`v1.5.0`](https://github.com/peniku/a-29b-BR/releases/tag/v1.5.0) and earlier.

## In short
- **Playable rear seat**, with live displays and clickable controls.
- **Independent rear CMFDs:** flight pages in front and the FLIR and `EW` pages behind, at the same time.
- **Switches of its own in each cockpit:** the aircraft obeys the last one that was moved.
- **Cockpit phone:** map, checklists, airfields, weapons guide, notepad and waypoints from the map.
- **Fixed:** the Mission Editor kept showing the previous aircraft after you selected the A-29B.

## Rear seat
| Key | Action |
|---|---|
| `LAlt+1` | Front seat |
| `LAlt+2` | Rear seat |
| `J` | Request control of the aircraft |

- The same commands can be assigned to the joystick, in the `Crew` category.
- **Only in front:** HUD, engine start panel, inertial separator and electrical panel.
- Stick, pedals, throttle, flaps, landing gear and the COM 1 and COM 2 volume knobs move together in both cockpits. All other switches move on their own.
- The UFCP, the backup instrument and the clock repeat the front ones.

## Rear CMFDs
- They start with `FLIR` and `ADHSI` on the left, `EW` and `EICAS` on the right.
- **`IND`**, below the display, is on at the start (framed). Turn it off to repeat the front display of the same side.
- The display management switch works on the displays of the cockpit where you sit.
- There is one FLIR turret, one weapon system and one set of waypoints for both cockpits.

## Cockpit phone
- It lies on the shelf at the left of the front cockpit. Click it to take it, and use its side button to put it back.
- **Apps:** SA map, checklists, nearest airfields, weapons guide, notepad and map waypoint.
- **Keys:** `LAlt+P` takes or stows it, `LAlt+arrows` move inside it, `LAlt+LShift+P` removes it from the cockpit.

## Known issues
- **Two players in the same aircraft were not tested.** Switches, displays, weapons and waypoints may not follow the other player.
- Keys and joystick buttons assigned to the UFCP, the CMFDs and the clock work on the front ones, even from the rear seat. The mouse works on both.
- If a switch of your cockpit already shows the position you want but the other pilot moved the twin one, you need to move yours twice.
- With the FLIR page on a rear display, the frame rate may be lower while you sit behind.
- If the cockpit does not load, set `REAR_DISPLAYS_INSTALLED = false` in `Cockpit/Scripts/REAR/REAR_defs.lua` and report it.
- The other known issues of [`v1.5.0`](https://github.com/peniku/a-29b-BR/releases/tag/v1.5.0) still apply.

## Installation
1. Download **`A-29B-v2.0.0.zip`** below. It is the full module, not a patch.
2. **Delete the previous `A-29B` folder** first.
3. Extract the new folder into `Saved Games\DCS\Mods\aircraft\`.
