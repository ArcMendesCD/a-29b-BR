# A-29B Super Tucano – DCSBrasil: Release Notes (`v3.1.1`)

> **Project Identity:** **A-29B Super Tucano – DCSBrasil** for DCS World, a fork of the open-source module [`luizrenault/a-29b-community`](https://github.com/luizrenault/a-29b-community). **Authors and contributors:** Luiz Renault, Milaré, PaKo, Malamem, Athos, Dino, Jorge Rodrigues, Paoladelf, Farias, Skypork, CubeBoy, Rudel\_chw, EDAV, Urbi, Nosajthedevil, GOA -\_Max\_, gheoss, Pipo, 1Retalha, FellOmega-Rep, obasso-dcs, and others.
>
> Includes everything from [`v3.1.0`](https://github.com/peniku/a-29b-BR/releases/tag/v3.1.0) and earlier.

## In short
- **Correct bomb countdown and maximum range cue** on the HUD.
- **The FLIR laser works after a cold start.**
- **No more cockpit lights on without power.**
- **The RWR tones stop when the threat ends.** To silence them before that, click the `WARNING` light.
- **The AIM-9M hangs on a rail** and no longer clips through the lowered flap. **The GBU-16 was removed.**
- **Optional Stream Deck XL profile**, as a separate download.

## Before you fly an old mission
> **Old missions: check your payloads.** The GBU-16 was removed and the AIM-9M now has a rail. If you do not change the payload and save the mission again, it keeps the old weapons, which clip through the lowered flap.

## Bombs on the HUD
Fixed by Bandeirola (`guiguifraga`).
- **Time to impact** now matches the fall of the bomb in CCRP and CCIP. It used to count too long: about 21 s instead of 17 s at 250 kt and 1,500 m.
- **Maximum range cue in CCRP** is now correct when the target is above the aircraft. It used to appear too early.

## FLIR laser
- After a cold start, the laser stayed at `LASER NOT READY`. It now works as soon as the FLIR is ready.
- While the FLIR cools down, the laser does not fire and the page shows `FLIR NOT READY`.
- The laser no longer fires with the FLIR turned off.

## Radar warning receiver (RWR)
Fix applied: the lock tone no longer goes on forever. Some adjustments were also made to the RWR.

> **To silence the RWR, click the `WARNING` light on the instrument panel. It is also a button, and it works even when the light is not flashing.**
- **The lock and launch tones now stop by themselves** 1 second after the threat leaves the receiver. They used to go on until `WARNING` was pressed. Reported by Mogyoroboi.
- A radar that is destroyed stays on the `EW` page for about 7 seconds, and the tone goes with it.
- **New radar beep:** a short double beep when a radar appears.
- **The `WARNING` light flashes** when a radar guides a missile at you.
- [Quick guide of the RWR](https://github.com/peniku/a-29b-BR/blob/v3.1.1/docs/RWR_GUIDE.md).

## Cockpit lights
- The parking brake light and the autopilot panel lights stay off without electrical power.

## Weapons
- **AIM-9M on a LAU-7 rail**, on pylons 1 and 5. The fins clear the lowered flap and aileron. Reported by Juninho WJ ([#83](https://github.com/peniku/a-29b-BR/issues/83)). The rail adds 41 kg per side.
- **GBU-16 removed from the loadout menu.** It also clipped through the flap, and the Embraer brochure of the A-29 does not list it. The GBU-12 stays.
- The Free Flight mission and the training missions M01, M02 and M03 already carry the new AIM-9M.

## Stream Deck (optional)
- **Profile for the Stream Deck XL**, with pages for start, lights, flight and both displays. The keys show the texts of the displays.
- It is a separate file: download `A-29B-StreamDeck.zip` below and follow its `README.txt`. The aircraft works without it.

## Known issues
- The FLIR laser fix was not tested yet with two players in the same aircraft.
- The known issues of [`v3.0.0`](https://github.com/peniku/a-29b-BR/releases/tag/v3.0.0) still apply.

## Installation
1. Download **`A-29B-v3.1.1.zip`** below. It is the full module, not a patch.
2. **Delete the previous `A-29B` folder** first, also if you used a test build.
3. Extract the new folder into `Saved Games\DCS\Mods\aircraft\`.

In multiplayer, use the **same version on the server and on every client**.
