# Aircraft sound (by Pipo)

## Engine, propeller and airframe sounds (December 27, 2026), `v2.1.2`

- **Goal (Pipo):** a sound close to the real Super Tucano, outside and inside.
- **What played before:** not our files. `Sounds/sdef/Aircrafts/Engines/*.sdef` have names DCS never asks for (it wants `Engines/PT6A-25C/...`). `Sound.dll` uses, for an unknown turboprop under 7,000 kg: the P-51 propeller (`PackardMerlinProp/Prop1-3`) and a generic PT6A outside, and the Su-25 engine and the Su-27 cabin noise inside.
- **Change:** `sounderName = "Aircraft/Planes/A-29B"` in `A-29B.lua` names our own script, `Sounds/Sounders/Aircraft/Planes/A-29B.lua`. It does not touch the sounds of any other aircraft.
- **Measured on public videos of the real aircraft (frequencies only, no audio copied):**

| Situation | Main tones |
|---|---|
| Take-off | 167 and 499 Hz: 2,000 RPM x 5 blades, and its third multiple |
| Low pass | 233 Hz coming, 166 Hz overhead, 132 Hz going |
| Ground idle | 116 to 122 Hz |
| Cockpit, high power | 167 and 499 Hz, most of the energy at 150 to 400 Hz |
| Turbine | 1.7, 3.4 and 5.4 kHz |

- **Loops (`Sounds/Effects/Aircrafts/A-29B/Engine`):** made from scratch by `Dev/som_v1/synth.py`, 12 s, with whole cycles, so the loop has no click. No third-party audio is in the mod.
- **Outside:** propeller from the side, front and all around, exhaust, turbine, far rumble, and the light-off in the start.
- **Inside:** propeller, power, turbine, wind, fans and light-off, in stereo.
- **Airframe (`Cockpit/Scripts/Systems/airframe_sound.lua`):** buffet before the stall and above 5 G, and the air around gear and flaps.
- **What drives them:** propeller speed sets the pitch of the propeller; Ng sets the turbine and the power layers; airspeed sets the wind.
- **Checks outside DCS:** both scripts run in the Lua of DCS with a simulated sound system; loop ends measured; a pass and a flight mixed with the real script and compared with the measurements.
- **First DCS test (Pipo, December 27, 2026):** "already very good". The turbine was too loud, the propeller cutting the air could be a little louder, more bass was wanted, and there is a wind-like noise at full power.
- **Status:** the own sounds load and play in DCS. Not reported yet: whether the gun, gear and flap sounds of DCS still play.
- **Rollback:** remove the `sounderName` line and the `AIRFRAME_SOUND` lines in `devices.lua` and `device_init.lua`.

## Balance after the first test (December 27, 2026)

- **Noise at full power:** it is made on purpose (air chopped by the blades and exhaust roar, in the `power`, `prop_side` and `exhaust` layers). No file reaches full scale. In the calculated mix of all layers, the peak was 0.98 of full scale, so our mix does not clip, but little room was left for other sounds of the game.
- **Changes:** turbine -7 dB inside and outside; propeller from the side +1 dB at full power and +4 dB at idle; propeller inside +1 dB; exhaust, front, all-around, power and wind layers 1 to 4 dB lower to make room; new `ext_low` and `cpt_low` layers (33, 67 and 100 Hz, and a slow rumble).
- **Result (calculated, full power):** below 150 Hz, +3 dB inside and +6 to +8 dB outside; highest peak 0.99, nothing above full scale. The check is `Dev/som_v1/soma.py`.
- **Status:** installed, **not heard in DCS yet**. The first version is in `Dev/som_v1/antes_ajuste1`.

## More bass (December 27, 2026)

- **Goal (Pipo):** a little more bass.
- **Change (only gains in the sdef files):** `ext_low` 0.55 to 0.80, `cpt_low` 0.48 to 0.72; the other propeller, power, exhaust and wind layers about 1 to 2 dB lower to make room. Turbine unchanged.
- **Result (calculated):** about +3 dB below 150 Hz at full power and in cruise, inside and outside; almost no change at idle; highest peak 0.96.
- **Status:** installed, **not heard in DCS yet**. Previous balance in `Dev/som_v1/antes_ajuste2`.

## Turbine quieter and later (December 27, 2026)

- **Report (Pipo):** the bass is better; the turbine is too loud and starts too early. References he gave: two public start videos of the Pilatus PC-12 (NG from outside, NGX from the cabin), a PT6A of the same family. Only levels and frequencies were measured.
- **Cause:** the turbine layer started at 3% Ng and was close to full level at half of the start. Up to about 35% Ng it was the only sound. In the cockpit it was also too shrill.
- **Measured at idle, dB relative to the 150-400 Hz band:**

| Band (Hz) | 60-150 | 400-1200 | 1200-2500 | 2500-4000 | 4000-7000 | 7000-12000 |
|---|---|---|---|---|---|---|
| PC-12 cabin | -3 | -6 | -11 | -22 | -26 | -38 |
| Ours before | 2 | -4 | -8 | -10 | -17 | -21 |
| Ours now | 2 | -5 | -10 | -17 | -20 | -25 |

- **Changes:** the turbine starts at 12% Ng and grows slowly up to 64%, inside and outside; about 4 dB lower at full power and 3 to 5 dB lower at idle; the main cockpit whine is now near 1.2 to 1.6 kHz at idle; outside it has more air and less whistle; the cockpit fans start later and are quieter.
- **Status:** approved by Pipo ("great") and released in `v2.1.2`. The DCS log shows no run after the first version, so this balance was probably judged on the previews; still to be heard in DCS. Previous version in `Dev/som_v1/antes_ajuste3`. Checks: `Dev/som_v1/compara.py` and `soma.py`.

## Open canopy (December 27, 2026), `v2.2.0`

- **Goal (Pipo):** a different sound with the canopy open or closed. Before, only the noise of the canopy moving existed.
- **Change:** `Cockpit/Scripts/Systems/airframe_sound.lua` adds four layers that follow the canopy (external argument 38): propeller, exhaust and turbine as heard outside, and wind. With the canopy closed they do not play, so that sound is the same as before.
- **Files:** three new sdef files use the outside loops that already existed. `cpt_open_wind` is the only new loop, made from scratch by `Dev/som_canopia/make.py`.
- **Canopy lost in flight:** same layers, with wind that grows with airspeed.
- **Result (calculated with the real scripts):** A-weighted level, closed to open: +9 dB at idle, +7 dB taxiing, +3 dB at full power, +5.5 dB in cruise. The new layers grow less at high power because the closed cockpit is already close to full scale. Peaks stay under full scale, except 0.002% of the samples at full power and 130 m/s with the canopy lost.
- **Limit:** the closed cockpit layers are in the sounder script, which does not get the canopy position. They keep playing under the open ones.
- **Status:** **not heard in DCS yet.** To check: balance on the ground, canopy lost in flight, external views (the layers must not be heard there) and the rear seat.
- **Rollback:** remove the call to `update_open_canopy` in `airframe_sound.lua`.
