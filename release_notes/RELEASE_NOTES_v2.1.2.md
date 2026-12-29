# A-29B Super Tucano – DCSBrasil: Release Notes (`v2.1.2`)

> **Project Identity:** **A-29B Super Tucano – DCSBrasil** for DCS World, a fork of the open-source module [`luizrenault/a-29b-community`](https://github.com/luizrenault/a-29b-community). **Authors and contributors:** Luiz Renault, Milaré, PaKo, Malamem, Athos, Dino, Jorge Rodrigues, Paoladelf, Farias, Skypork, CubeBoy, Rudel\_chw, EDAV, Urbi, Nosajthedevil, GOA -\_Max\_, gheoss, Pipo, 1Retalha, FellOmega-Rep, and others.
>
> Includes everything from [`v2.1.1`](https://github.com/peniku/a-29b-BR/releases/tag/v2.1.1) and earlier. The full text of `v2.1.1` and `v2.1.0` is kept below.

# New in `v2.1.2`

## In short
- **The A-29B has its own sound, outside and in the cockpit.**
- Until now DCS played the propeller of the **P-51** outside and the jet engine of the **Su-25** inside.

## Outside
- **Propeller:** the deep hum of five blades at 2,000 RPM, with the pitch and loudness changing with propeller speed and power.
- **Low pass:** the sound depends on the side you hear it from, and the tone falls as the aircraft goes by.
- **Exhaust, turbine and a far rumble**, plus the fuel lighting during the start.

## In the cockpit
- Muffled propeller, engine growl that grows with power, turbine, and wind that grows with speed.
- **Buffet** before the stall and above 5 G, and the noise of the air around the gear and flaps.
- **Start:** the turbine comes in slowly, and the propeller and exhaust join it.

## How it was made
The tones were measured on public videos of the real Super Tucano, and the start on videos of the PC-12, which has an engine of the same family. **All sounds were made from scratch: no recording is in the module.** The sounds of other aircraft are not changed.

## Please report
- The first version was heard in DCS. The balance was then changed (more bass, less turbine), and the mix was checked by calculation.
- Tell us if something is too loud or too quiet, or if the DCS sounds of the gun, gear or flaps are missing.

# From `v2.1.1`

### In short (`v2.1.1`)
- **The FLIR turret now points where the picture looks.**
- **The laser no longer refuses to fire for no visible reason**, and the page says why when it stops.
- **The rudder is centred, straight and fits the fin.**

These fixes were checked outside the game. They were not flown in DCS yet, so please report anything odd.

### FLIR turret
The turret model turned only half of the real angle. With the target behind the aircraft, the picture looked back while the turret pointed to the side. It now follows the picture.

### Laser
- The DCS laser heats up and wears out. It was then refused for some seconds, or until repair, and the page called it `LASER MASKED`. **It no longer heats up or wears out.**
- `LASER MASKED` is gone. The page now shows the reason:

| Message | Meaning |
|---|---|
| `FLIR NOT READY` | the FLIR is still cooling down or has no power |
| `FLIR FAILED` | the FLIR is damaged and needs repair |
| `LASER NOT READY` | the FLIR is fine, but the laser did not start |
| `LASER OFF: CAGE` | `CAGE` switched the laser off |
| `LASER OFF: LOOK` | looking at a waypoint or point switched the laser off |
| `LASER STOPPED` | the laser went off and nobody asked for it |

### Rudder
- It was up to 24 mm to the left and turned by 1.4 degrees, with a step in the trailing edge. It is now centred and straight, and so is the hinge.
- It was thinner than the fin. The step at the joint goes from up to 32 mm to 6.5 mm or less.
- The trim tab fits its cut-out. The distant models and the rudder that breaks off have the same fix.

# From `v2.1.0`

### In short (`v2.1.0`)
- **The FLIR now uses the AN/AAQ-28 Litening stock of the base**, with our own FLIR model.
- **New FLIR buttons:** `WPT` points it at a waypoint and `TYPE` changes the track type.
- **Fixed:** the FLIR stayed locked after `LOOK` / `WPT` of the UFCP.
- **Tighter turns on the ground**, autopilot lights by state and a heading bug that keeps moving while you hold the button.

### FLIR "not available" on servers
On servers with limited munitions, some pilots could not load the FLIR. It had a stock number of its own, which DCS gives while loading and which can differ between installations.

It now takes one **AN/AAQ-28 Litening** from the base. In single player, on a base with limited munitions, this works: 2 in stock, 1 left after loading ours.

**This was not tested on a server yet.** Please report how it goes, and:
- use the **same version on the server and on every client**;
- a base with no AN/AAQ-28 has no FLIR for the A-29B either. Mission makers: stock that pod.

### FLIR
- **`WPT` button**, or the command `FLIR to Waypoint` (no default key): points the FLIR at the selected waypoint and tracks the ground there.
- **`TYPE` button:** `AREA`, `POINT` or `INR` track.
- **`FLIR COOLING / PLEASE WAIT`** is shown while the camera starts, about 2 minutes after power on. The red `FLIR DEGRADED OR NOT AVAILABLE` now means no FLIR or no power.
- With TDC **buttons** the FLIR moves slower. The axes are unchanged.

### Cockpit and handling
- **Autopilot lights:** `AP` is red when on without a mode and green with one. `HDG`, `NAV`, `ALT`, `APR` and `GS` are yellow until captured, then green.
- **`HDG` buttons:** hold them and the heading bug keeps moving, faster after a moment.
- **Phone:** the map waypoint app accepts typed coordinates, and there is a new guide, `FLIR to a waypoint`.
- **Ground:** the nose wheel turns more below 16 kt. The calculated radius at 5 kt goes from 8.8 m to 3.9 m.
- **Fixed:** HUD symbols drawn on the CMFDs, and the click point of OSS 22 of the right CMFD.
- **Cockpit model:** no more smears around the bolt holes of the HUD support. The compass bracket was rebuilt, with a brushed metal texture.

## Known issues
- The `POL` button changes the legend, but does not invert the picture.
- The ventral tank and the smoke pods still use stock numbers given by DCS, so they may be "not available" on some servers.
- The other known issues of [`v2.0.0`](https://github.com/peniku/a-29b-BR/releases/tag/v2.0.0) still apply.

## Installation
1. Download **`A-29B-v2.1.2.zip`** below. It is the full module, not a patch.
2. **Delete the previous `A-29B` folder** first.
3. Extract the new folder into `Saved Games\DCS\Mods\aircraft\`.
