# A-29B Super Tucano – DCSBrasil: Release Notes (`v3.0.0`)

> **Project Identity:** **A-29B Super Tucano – DCSBrasil** for DCS World, a fork of the open-source module [`luizrenault/a-29b-community`](https://github.com/luizrenault/a-29b-community). **Authors and contributors:** Luiz Renault, Milaré, PaKo, Malamem, Athos, Dino, Jorge Rodrigues, Paoladelf, Farias, Skypork, CubeBoy, Rudel\_chw, EDAV, Urbi, Nosajthedevil, GOA -\_Max\_, gheoss, Pipo, 1Retalha, FellOmega-Rep, and others.
>
> Includes everything from [`v2.2.0`](https://github.com/peniku/a-29b-BR/releases/tag/v2.2.0) and earlier.

## Fully functional multi-crew
Two players can now fly and fight in the same A-29B. The front and rear cockpits share their systems, and either player can take the control.

**Both players need this same version.** Two different versions in one aircraft do not share correctly.

Multi-crew was flown by two players in DCS over several test builds.

## In short
- **Multi-crew:** radios, FLIR, laser, weapons, autopilot, navigation, switches and alarms work across both seats.
- **The whole flight model was adjusted** to be closer to the real aircraft, with feedback from people who have flown the A-29.
- **CCIP fixed:** the piper no longer goes beyond the real impact point.
- **DCS no longer closes by itself** when the cockpit is released.

## Multi-crew
### Who flies
- Press `J` to ask for the control.
- Only the player with the control moves the stick, throttle and pedals. The other one sees them move and hears the same engine.

### The same in both seats
- **Radios:** COM 1 and COM 2, frequencies and channels.
- **FLIR and laser:** same view, laser code and laser on/off. The last player who touches the FLIR holds it.
- **Weapons:** master mode, selected weapon, `SMS` settings and the weapons left.
- **Autopilot:** on, off and all modes, selected heading and source of navigation.
- **Navigation:** waypoints and the selected waypoint.
- **Aircraft:** gear, flaps, airbrake and canopy.
- **Switches:** exterior lights, ice protection, air conditioning, avionics, fuel, parking brake, mass and late arm. Move one and it also moves in the other cockpit.
- **Alarms:** the rear seat hears the alarms of the pilot's aircraft.

A player who joins later gets the present state of the aircraft.

### Each seat keeps its own
UFCP page, volumes, brightness and interior lights.

### Missiles seen by both players
The rear player did not see the Hellfires, neither on the wing nor in flight. Hellfire and Piranha now have the same number on every PC.

### Rear cockpit
- The HOTAS moves the FLIR at once.
- The knob of the gear lever and the three gear lights are there.
- The stick no longer trembles, and a broken propeller no longer flickers.

## Flight model
- **Drag depends on what is carried.** The FLIR, rocket pods and tanks cost speed.
- **The engine loses power with altitude and on hot days**, and the `EICAS` torque shows it.
- **The stall is higher:** about 5 kt clean and 10 kt with gear and flaps. Fly the approach at the speed of the `TK/L` page of the UFCP.
- **Top speed and climb are lower**, the glide without engine is longer, and the engine uses less fuel at altitude.
- **The airbrake is weaker**, and the propeller no longer brakes hard in flight idle. Start the descent earlier.
- **Speed warning and buffet start at 320 kt**, and the flap limit is 180 kt.
- **The stall voice comes about 4 kt before the stall**, and no longer on very short peaks. The buffet still comes first.
- **New ventral fuel tank** with 224 kg. Each wing tank now holds 243 kg.

## CCIP
- The piper uses the height of the terrain ([#55](https://github.com/peniku/a-29b-BR/issues/55)).
- **New range circle for rockets and gun:** it is full at 12,000 ft or more and unwinds 1,000 ft for each hour of a clock. It has marks at 6,000 ft and 1,000 ft.

## Known issues
- `NAVAIDS`, fuel and altimeter settings are not shared between the seats.
- When the other player moves the FLIR, you see it with a delay of about 0.2 s.
- The ventral tank and the smoke pods may be "not available" on some servers.
- The automatic magnetic variation of the UFCP `NAV MISC` page shows a wrong number.
- The other known issues of [`v2.2.0`](https://github.com/peniku/a-29b-BR/releases/tag/v2.2.0) still apply.

## Installation
1. Download **`A-29B-v3.0.0.zip`** below. It is the full module, not a patch.
2. **Delete the previous `A-29B` folder** first, also if you used a test build.
3. Extract the new folder into `Saved Games\DCS\Mods\aircraft\`.

In multiplayer, use the **same version on the server and on every client**.
