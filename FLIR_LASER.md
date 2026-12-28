# FLIR and Laser (by Pipo)

User guide: [`docs/GBU-12_FLIR_CCRP_GUIDE.md`](./docs/GBU-12_FLIR_CCRP_GUIDE.md). **Status: CCRP on the FLIR point confirmed in DCS by Pipo (2026-12-24). The patched `avSimplest.dll` (weapon code and cage) was tested in DCS by Pipo the same day; the cage was then changed from a jump to a fast turn, which has not been tested in DCS yet.**

## Goal
Make the FLIR page buttons work, speed up the slew, enable the track command and allow the laser code to be edited.

## Findings
- The FLIR is the C++ device `avSimplestFLIR` in `bin/avSimplest.dll` (no source). Lua can send it `flir_commands` and call `set_laser_code(n)`.
- Working commands: slew, NFOV, WFOV, Cage, IPHH, Power, Polarity, GainUp/Down, FocusIn/Out, TrackBrk, LaserOn. No action in the DLL: Menu, Hook, Lock, Freeze, LevelUp/Down, AutoGain.
- The turret takes a new slew speed only when it starts from rest. With an analog TDC the first small value fixed the speed close to zero, which is why it felt so slow.
- `Keys.TDC_Depress` was never listened to, so track could not be commanded.
- `RDY` never went away because of a typo (`stats` instead of `status`).
- `nav.lua` defines a global `update_flir()` that replaced the one in `Systems/CMFD/flir.lua`. The new function is `update_flir_page()`.
- HOTAS commands with the HUD as DOI indexed a nil CMFD table. Now guarded.
- **`avSimplest.dll` always gives code 1688 to the released weapon**, whatever the FLIR code is. Lua cannot change it. It overwrites the code right after the release (`setLaserCode`, rva 0x16759), so a code set on the bomb in the Mission Editor or at rearming is lost too.

## Changes
| File (`Cockpit/Scripts/`) | Change |
|---|---|
| `FLIR/flir_config.lua` (new) | slew rates, dead zone, default code, code validation |
| `Systems/CMFD/flir.lua` | buttons, slew, code entry, laser and range texts, RDY fix |
| `CMFD/Indicator/CMFD_FLIR.lua` | labels, boxes, code entry format |
| `Systems/CMFD/cmfd_text.lua` | two text ids |
| `Systems/UFCP/flir.lua` | `LSR` code field |
| `Systems/cmfds.lua` | page update, HUD DOI guard |

### FLIR page
| Button | Action |
|---|---|
| OSS 1 WIDE / OSS 2 NRW | one zoom step out / in (six steps) |
| OSS 3 POL | white hot / black hot |
| OSS 4 TRK | track / break track, same as TDC Depress; boxed while tracking |
| OSS 5 CAGE | cage / uncage; boxed while caged |
| OSS 6 LASR | laser on / off; boxed while firing. `LASER FIRING` over the picture while it fires, and the reason when it is refused or stops (last section) |
| OSS 13 CODE | shows the code and opens the entry |
| OSS 14 SLEW | LOW / MED / HGH |
| CMFD GAIN knob | sensor gain up / down |

Code entry uses the buttons of the SMS and HSD number entry: digits on the sides, OSS 1 back, OSS 2 CLR, OSS 3 ENT. The picture stays on. The same code can be typed on the UFCP: MENU, 0 (MISC), 9 (FLIR), joystick up to `LSR`, four digits.
Accepted codes: 1111 to 1788, second digit 1-7, third and fourth digits 1-8.
`WPN 1688` in yellow means that the FLIR code differs from the code of the aircraft's own weapons.
The laser code procedure of the real A-29 was not found in public sources; this layout is our own.

### HUD mark (2026-12-24, not tested in DCS)
`Systems/hud.lua` (`update_flir_mark`) and `HUD/Indicator/HUD_GRID.lua` draw a diamond where the FLIR looks: `F`, or `L` while the laser fires. It stops at the HUD edge with a cross when the FLIR looks outside the HUD, and hides when the FLIR is off or caged. If it moves to the wrong side, set `hud_az_sign = -1` in `FLIR/flir_config.lua` (the DLL does not make the azimuth direction explicit).

### GBU-12 release (existing behaviour, not changed)
- The GBU-12 uses the unguided bomb logic of `weapon_system.lua`. With the CCIP impact point below the HUD, pressing Weapon Release only starts a delayed release at the ground point under the mark. The steering line and the release cue appear only after the press, the cue comes down, and the bomb leaves at zero. Letting go of the button before that cancels it.
- CCIP height: from the terrain under the impact point since December 27, 2026 (see "CCIP piper beyond the real impact point"); before, from the selected waypoint (or OAP). CCIP_R uses the ground under the aircraft.
- In level flight the CCIP mark at the bottom of the HUD can fall about 9 km ahead (163 kt, 4,000 ft), so the button would have to be held for about 90 s. Without a waypoint, CCRP had no target and never released.

### CCRP on the FLIR point (2026-12-24, confirmed in DCS)
`Systems/weapon_system.lua`: with a point locked by the FLIR, CCRP aims at it (steering line, target box, release cue and release time). Without a lock it uses the waypoint or OAP as before. If the lock drops while the button is held, the last point is kept. CCRP now also gives the target altitude to the bomb computer. `ccrp_flir = false` in `FLIR/flir_config.lua` turns it off. Checked with `teste_ccrp.py`: simulated drops land within 3 m when the aircraft flies over the target (simple bomb without drag).

### Patched `avSimplest.dll` (2026-12-24)
Two changes, 186 bytes, no change in file size. Original SHA-256 `fb473c7e...`, patched `fcbd1106...`.

| Change | Where | How |
|---|---|---|
| The weapon gets the FLIR code | `set_laser_code` Lua binding, rva 0x4B2B, new code at 0x2CAF0 | also writes the code to the weapon system object (pointer at rva 0x66AC8, field +0xAC8), which `setLaserCode` reads at release |
| Fast cage | cage command, rva 0x7807 and 0x781D, new code at 0x2CB20 and 0x2CB50 | after `cage()`, the azimuth and elevation motors run at 120 deg/s (default 20 deg/s); after `uncage()` they return to their default speed |

`weapon_code_linked = true` in `FLIR/flir_config.lua` hides the `WPN 1688` warning. Set it back to `false` with the original DLL.
Checked outside the game by running the changed functions with the real turret motor code of `CockpitBase.dll`: codes 1111, 1564, 1688 and 1788 reach the weapon object and nothing else in it changes; the cage from 143 degrees takes 1.2 s (7.2 s with the original); the original DLL keeps 1688 in the same test.

## Crash fixed (2026-12-24, first DCS test)
Typing the fourth digit of the code on the CMFD crashed DCS (`_itoa` / `vsprintf` under `ccIndicator::text_using_parameter`). A param set to the text `"1512"` becomes a number, and the element drew it with `"%s"`. The crash dump still held `156_`, the text before the last digit.
Fix: the text is shown in brackets, `[1512]`, so it is never a number.
**Rule:** never show a text that can look like a number with `text_using_parameter` and `"%s"`. Use a numeric format or add a non-numeric character.

## Checked outside the game
All CMFD pages load; button, slew, code entry, validation (0000-9999) and UFCP logic run with DCS's own `lua.dll` and a simulated turret; no overlapping texts in the drawn page.

## Test in DCS
1. FLIR page: every button above, on both CMFDs.
2. Slew in WIDE and NRW, slowly and at full deflection, and reversing. Note which rate feels right.
3. TDC Depress on a vehicle: `AREA` / `POINT`.
4. Laser on with 1688, then GBU-12 and APKWS.
5. Change the code on the CMFD and on the UFCP. `WPN 1688` must appear. Check the code with an A-10C or another spot tracker, or a second player's bomb.
6. HUD as DOI and TDC moved: no Lua error in `dcs.log`.

## Audit of missing functions
**Update 2026-12-25 (branch `pipo/systems-v1`, not tested in DCS):** alarms with voice, PFL, BIT, and MARK / FIX on the FLIR point are done. See `FM_INVESTIGATION.md`.

**Empty or partly done CMFD pages:** EW, HUD, PFL and BIT have no logic; most DVR sources are not connected; MENU OSS 2 and 4 (resets) do nothing; FLIR `COMP`, `BRT/C`, and the fixed `HI/HI/EN`, `DAY`, `AGN`, `MOD` texts.
**UFCP:** C/F, PARA and FTI are empty (ACAL, CRUS, TK/L, TAC CTLN and TAC AVOID done on 2026-12-25); FIX does not update the navigation; MARK ignores the designate button; LMT and minimum altitude alarms do not sound; TIP is not drawn on the HUD; wind does not move the piper; FLIR SCR/SCW values are not used by the DLL.
**Suggested order:** (1) weapon follows the laser code (DLL); (2) FLIR point as waypoint or mark; (3) LMT and minimum altitude alarms; (4) PFL and BIT with real failures; (5) TK/L and CRUS calculations; (6) EW page.

## FLIR loses the target when passing over it (2026-12-24)
The bomb misses in low passes because the laser stops and the track drops. Two causes, both measured by running the functions of the installed `CockpitBase.dll`:

1. **Mask of the A-10C Litening pod.** `avSimplestFLIR` inherits `eqLitening_TGP`, and its `update_mask` treats the view as blocked below 65 degrees of depression, and beyond about 112 degrees of azimuth at the horizon (value read from the code; the map, in 30 degree steps, shows it blocked from 120). When masked, it pauses the laser and ends the track. In level flight the mask starts before the target: 137 m before it at 300 m of height, and 694 m before it at 1,500 m. The `az` and `el` limits in `FLIR/device.lua` (180 and -120 degrees) do not change this.
2. **Turret speed of 20 deg/s, also while tracking.** At 110 m/s the turret lags by up to 65 degrees at 300 m of height, 37 at 600 m and 11 at 1,500 m. At 120 deg/s the lag is 8.5, 1.8 and 0 degrees.

The pod sits under the nose of the A-29, so the Litening mask does not match this aircraft. Tool: `Dev/flir_mask/m.cpp`.

### Fix (`bin/avSimplest.dll`, SHA-256 `6429a00d...`, first half of the fix, `v1.4.1`)
| Change | Where | How |
|---|---|---|
| No Litening mask | `avSimplestFLIR` update, rva 0x45F6 and 0x460A, new code at 0x2CB80 and 0x2CBE0 | the master mode is 4 instead of 2 only during the base `update`. In the current `CockpitBase.dll`, only `update_mask` tells 2 from 4: with 4 it applies no mask and never pauses the laser |
| Fast tracking | same code | both turret motors run at 360 deg/s while the FLIR follows the ground or a track (modes 2 to 4) and is not caged; default speed otherwise. `CAGE` stays at 120 deg/s |

Simulated pass at 110 m/s, 5% to the side of the target, with the real mask, pointing and motor functions:

| Height | Laser cut before | Largest lag before | Laser cut now | Largest lag now |
|---|---|---|---|---|
| 100 m | 3.8 s | 102 deg | none | 8.4 deg, off target for 0.34 s |
| 300 m | 21 s | 65 deg | none | 0.2 deg |
| 600 m | 46 s | 37 deg | none | 0.0 deg |

Straight over the target the turret must turn 180 degrees, and it is off target for up to 0.5 s.

- **Checked:** all combinations of modes 0 to 6, master modes 0 to 3 and cage; no other field of the object changes. Laser code and `CAGE` tests pass again.
- **Not simulated:** the DCS track itself, which can still drop for other reasons (building, terrain, target out of view).
- **Side effect:** the airframe no longer blocks the view or the laser, so `LASER MASKED` should only appear without power.
- **If a DCS update changes `CockpitBase.dll`**, check `update_mask` again.

## Zoom steps were inverted (2026-12-24, `v1.4.1`)
`avSimplest.dll` builds the zoom list by multiplying each `fov` by each `digital_zoom` value (rva 0x7A90). With `digital_zoom = {1, 2}` in `FLIR/device.lua`, every 2X step doubled the field of view instead of halving it. Now it is `{1, 0.5}`. Values read from the code and the config, not measured in the game.

| Step | Before | Now |
|---|---|---|
| WIDE | 30 deg | 30 deg |
| 2XWIDE | 60 deg | 15 deg |
| MED | 5.7 deg | 5.7 deg |
| 2XMED | 11.4 deg | 2.85 deg |
| NRW | 1.4 deg | 1.4 deg |
| 2XNRW (last) | 2.8 deg | 0.7 deg |

## The picture still went blank over the target: second mask (2026-12-24, confirmed in DCS, `v1.4.1`)
DCS test of the fix above (DLL `6429a00d...`): the picture was still lost right over the target. The new DLL was loaded in the game, and the live object had the right travel limits (az +/-180, el -120 to +30 deg) and the 360 deg/s speed.

- **Cause:** `eqLitening_TGP::get_screen` calls `masked_by_self`, a check separate from `update_mask`. It returns screen condition 6 (blank) when the turret looks past 90 deg down, or behind about 112 deg of azimuth. Measured with the real `CockpitBase.dll`: `Dev/flir_mask/tela.cpp`.
- **Fix:** both calls to `get_screen` in `bin/avSimplest.dll` (rva 0x17898 and 0x1A169) go through new code at 0x2CB50. Condition 6 is kept while the camera starts (status 2 or 3); otherwise it becomes the normal picture, 1 for TV and 7 for infrared (the initial value of `preffered_IR_effect`).
- **Also changed:** the uncage patch at 0x7807 is back to the original code, because the update patch at 0x2CB80 already restores the turret speed.
- **Checked:** 297,600 combinations of power, status, spot tracker, master mode, video type and angles against the original function: only the masked cases change. Overflight, laser code and `CAGE` tests pass again.
- **SHA-256:** `67f7c9d9...`. Build and tests: `Dev/dll_v4`.

## Stock of the FLIR on servers (December 27, 2026): released in `v2.1.0`, multiplayer not tested

**Present state: the FLIR is a rail with the AN/AAQ-28 as its load (last part of this section). The first two trials below were undone. The multiplayer problem is a hypothesis until a server test.**

- **Problem:** in multiplayer (Chimera mission, Tbilisi-Lochini) some players see the FLIR as "not available" when rearming, and others can load it on the same server. Pylon 3 was empty.
- **Hypothesis, NOT confirmed:** the last number of the FLIR `attribute` was `WSTYPE_PLACEHOLDER`, which DCS fills in while loading. It can depend on the installed mods, so a player and the server may ask the warehouse for different items.
- **Change:** `loadout.lua`, `{FLIR-STAR-SAFIRE}`, line 288: `attribute = {4, 15, 44, 101}` (was `{4, 15, 44, WSTYPE_PLACEHOLDER}`). Nothing else: CLSID, name, weight, drag, model, `Sensors` and the `forbidden` rules of pylons 3 and 6 are the same.
- **Source of the number (DCS 2.9.34.31370 installed on the PC of Pipo):**
  - `CoreMods/aircraft/AircraftWeaponPack/pods.lua`: `{A111396E-D3E8-4b9c-8AC9-2432489304D5}`, attribute `{4, 15, 44, 101}`. It is the pod of the pylons in `CoreMods/aircraft/A-10/A-10C.lua` and `A-10C_2.lua`.
  - `Scripts/Database/wsTypes.lua`: `wsType_Weapon = 4`, `wsType_GContainer = 15`, `wsType_Control_Cont = 44`, `AN_AAQ_28_LITENING = 101`.
  - `Mods/aircraft/A-10C_2/Cockpit/Scripts/DSMS/database/DTS_definitions.lua`: `LITENING` with the same four levels.
- **Other Litening pods:** `{AAQ-28_LEFT}` (F/A-18C) and `{F-15E_AAQ-28_LITENING}` are `{4, 15, 44, WSTYPE_PLACEHOLDER}`, so they have no fixed number and are separate stock items.
- **`shape_table_data` keeps `index = WSTYPE_PLACEHOLDER`:** this is the index of the 3D model. Writing 101 there could replace the model or name of the Litening. How DCS fills this placeholder when the attribute is fixed is in encrypted files (`Scripts/Database.edce`) and could not be read. The community JAS 39 uses the same form (`{JAS39_FLIR}`: fixed attribute, placeholder index). The probe below and the A-10C test must confirm it. If the probe shows shape index 101 for the FLIR, or the Litening looks wrong, undo the change.
- **Nothing depends on the old number:** `weapon_system.lua` uses only the second level (15) and the CLSID; `avSimplest.dll` only has the sensor name `FLIR Star Safire`.
- **Side effect:** the FLIR shares the stock of the Litening `{A111396E...}`. Each one loaded takes one Litening from the A-10C, F-16C, AV-8B and others. With no Litening in the base, "not available" is expected.

### What the Chimera mission does (read from the track of December 26, 2026)
- Munitions are limited at all 21 airfields. At the start, Tbilisi has 10,000 of 43 items of type 4/15/44, the Litening (101) included.
- `Foothold Config.lua` has `AllowMods = false`. `zoneCommanderv2.lua` lists `weapons.containers.FLIR-STAR-SAFIRE` as a mod item: with that setting the script sets it to 0 when it clears a base and does not fill it again. The Litening is filled.
- So the stock of the FLIR may really be 0 on that server. Players who can load it may be asking for another number, which fits the hypothesis. Not proven: this is from reading the script, not from the server.
- With the new number the FLIR would use the Litening stock, which the script fills. **To watch:** DCS builds the stock name from the model name (seen in the public dcs-lua-datamine), so `weapons.containers.FLIR-STAR-SAFIRE` may become a second name of item 101. A script that sets that name to 0 would then also remove the Litening of the other aircraft. In this version the script fills the Litening after clearing, but saved and restored stock was not checked.
- **Without changing the mod,** the owner of the mission can test the cause by taking that name out of the mod list, or with `AllowMods = true`.

### Checks
- Outside DCS (`Dev/flir_estoque/test.lua`): the only value that differs in all the loadouts is this number.
- Probe `Dev/flir_estoque/A29B-stock-probe-hook.lua`: writes the numbers that an installation uses to `dcs.log` (`A29B-STOCK`). Comparing two players on `v2.0.0` tests the hypothesis directly.
- **In DCS: nothing tested yet.** Single player, old mission, A-10C, limited stock, zero stock and multiplayer are pending.
- **Possible next step:** the tank and the smoke pods also use `WSTYPE_PLACEHOLDER` and may have the same problem. Not changed.

### Result of the probe (PC of Pipo, DCS 2.9.34.31370, December 27, 2026)
| Item | Attribute | Shape index |
|---|---|---|
| FLIR Star Safire (new) | `4,15,44,101` | placeholder text, not replaced |
| Litening of the A-10C | `4,15,44,101` | none |
| `{AAQ-28_LEFT}` | `4,15,44,425` | 425 |
| Tank of the A-29B | `1,3,43,3203` | 3203 |

- **Fixed number confirmed,** and only these two pods use it. The shape index of the FLIR is not 101, so it does not point at the Litening. No error about it in the log up to the main menu.
- **New point to check:** DCS copies the attribute number to the shape index only when both are placeholders. With the fixed attribute, the index of the FLIR stays as the text of the placeholder. The model must be seen on the aircraft.
- **Two names, one item:** the FLIR keeps the stock name `weapons.containers.FLIR-STAR-SAFIRE`, now on the same number as `weapons.containers.AAQ-28_LITENING`. The risk with scripts that set stock by name is real, not only possible.
- **Automatic numbers follow the load order:** the tank got 3203. The smoke pods and the FLIR come next in `loadout.lua`, so the old FLIR number on this PC was probably 3210 (deduced, not read). The limited stock of the Chimera mission has 4/15/44 items 3211 and 3212, but not 3210. One or two more items from other mods would move the FLIR to a number that is in stock. This fits "some can, others cannot", but the numbers of the other players were not read.

### The Litening number shows the Litening model: rejected (DCS test by Pipo, December 27, 2026)
- **Result:** with `4,15,44,101` the FLIR loads, but the aircraft shows the Litening of the A-10C instead of the Star Safire. DCS takes the model of a pod from its number, not from `ShapeName`. Sharing the stock of the Litening and keeping our model is not possible this way.
- **Now under test:** a fixed number of our own, `{4, 15, 44, 9029}` in `attribute` and `9029` in the shape `index` (`loadout.lua`). Automatic numbers seen so far are near 3200 for pods and from 11000 for weapons, and 9029 was not found in DCS, in the installed mods or in the warehouses of the Chimera mission.
- **What this gives:** the same number on every PC, our own model, and no effect on the Litening.
- **What it does not give:** stock. In a base with limited munitions the FLIR is available only if the mission stocks item 9029 (`weapons.containers.FLIR-STAR-SAFIRE`). The Chimera script lists it as a mod item and leaves it at 0, so the owner of the mission has to take it out of `WEAPONSLIST_MODS_ITEMS`. The script then fills it by itself, from what was read in the code.
- **To check in DCS (restart needed):** Star Safire model, probe with `4,15,44,9029` and shape index 9029, old mission, then multiplayer with the same version on the server.
- **To undo:** `WSTYPE_PLACEHOLDER` in both places.

### Own number 9029: no model, undone (DCS test by Pipo, December 27, 2026)
- **Result:** the probe read `4,15,44,9029` and shape index 9029, but no FLIR was seen on the aircraft. No message in the log. Probably 9029 is outside the numbers that DCS accepts for pod models (`ContainerTable` in the log); not confirmed.
- **Decision:** both places are back to `WSTYPE_PLACEHOLDER`, as in `v2.0.0`.
- **Correction:** the old FLIR number 3210, deduced above, is not reliable. In the same log the A-4E-C already uses 3207 to 3210. The probe now also reads the smoke pods, and will read the real number of the FLIR with the original `loadout.lua`.
- **Next steps:** compare the probe of a player who can load the FLIR and one who cannot, on `v2.0.0`. If the numbers differ, try a fixed number close to the automatic ones, several at once in one test, and ask the owner of the mission to stock the FLIR. If they are the same, the cause is another one: look at the mission script.

- **Real number read (same day):** with the original `loadout.lua` the FLIR is `4,15,44,3205` on the PC of Pipo. The Chimera warehouse has no 4/15/44/3205, only 3211 and 3212 in that range.

### Trials with several versions at once (DCS tests by Pipo, December 27, 2026)
Base with limited munitions, 2 AN/AAQ-28 and 0 FLIR. The trials are only on the PC of Pipo (block `FLIR TEST` in `loadout.lua` and `A-29B.lua`, never to be committed).

| Trial | Idea | Stock | Model |
|---|---|---|---|
| B | `4,15,44,101`, our model as `IsAdapter` | 2 available | AN/AAQ-28, rejected |
| C | own number `4,15,44,3999` | not available | not looked at |
| D | `0,0,0,0` | not available | not looked at |

- **Next round (E to H):** `CoreMods/aircraft/F14/Entry/Weapons.lua` puts pods of type 4/15 on `{4, 4, 32, 111}` (LAU-7) with its own model `HB_F14_EXT_LAU-7`. For an item "rail with a load" the model comes from `ShapeName` and the load is in `wsTypeOfWeapon`. E and F declare the FLIR as the rail and the AN/AAQ-28 as its load; G has no load; H is the AN/AAQ-28 without a model.

| Trial | Model on the aircraft | FLIR picture |
|---|---|---|
| E, rail `4,4,32,111` with the AN/AAQ-28 as load | **Star Safire (ours)** | none |
| F, rail with an automatic number, same load | **Star Safire (ours)** | none |
| G, rail without load | not reported | not reported |
| H, AN/AAQ-28 with empty `Elements` | AN/AAQ-28 | works, after the normal start-up wait |

- **Why E and F had no picture:** `avSimplest.dll` turns the FLIR on only when the item on its station is `4/15/44` (rva 0x4960, `is_TV_Available`; the same test in `update`, 0x45F0). A rail is `4/4/32`.
- **DLL change under test:** the tests of the second and third numbers are removed (NOP at rva 0x4641, 0x464E, 0x49A6 and 0x49AF). The first one (4 = weapon) stays, so an empty station keeps the FLIR off. The device only looks at its own station (`station = 5`, pylon 6), which accepts nothing but the FLIR. Script: `Dev/dll_v6/patch.py`, old DLL in `Dev/dll_v6/avSimplest_antes.dll`.
- **Checked outside DCS:** `is_TV_Available` of both DLLs was run. Old: on only with the pod. New: on with the pod, E and F, off with an empty station. Not seen in DCS yet, and not tested in multiplayer.
- G and H removed from the menu; E and F stay for the next test.

### Trial E accepted, and a start-up message (December 27, 2026)
- **Result by Pipo in DCS:** with the new DLL, trial E shows our model and the FLIR picture. The trial entries are out of the menu.
- **`loadout.lua`:** `{FLIR-STAR-SAFIRE}` (same CLSID, name, weight, drag, model and `Sensors`) is now the rail `{4, 4, 32, 111}` with `wsTypeOfWeapon = {4, 15, 44, 101}`. The number comes from the AN/AAQ-28 in `CoreMods/aircraft/AircraftWeaponPack/pods.lua`, the form from the F-14 (`CoreMods/aircraft/F14/Entry/Weapons.lua`). The old declaration stays as `{FLIR-STAR-SAFIRE-SHAPE}`, on no pylon, only to register the model as in the trial.
- **`bin/avSimplest.dll`:** the change described above is now required by the FLIR.
- **Start-up message:** `CMFD_FLIR.lua` shows a yellow `FLIR COOLING / PLEASE WAIT` while `FLIR_STATUS` is 1 to 3. The red `FLIR DEGRADED OR NOT AVAILABLE` is now only for 0 (no FLIR or no power); before it also covered the first phase. The phases are in `CockpitBase.dll`, `eqLitening_TGP::updateStatus`: 27 s, 23 s and 65 s, 115 s in total. An air start skips them.
- **Side effects:** the FLIR takes one AN/AAQ-28 from the stock of the base, so a base without that pod has no FLIR for us. The aircraft and the server need the same version. The old entry may still be listed in the warehouse of the mission editor, but its number does nothing for the aircraft.
- **Stock checked in DCS by Pipo:** 2 AN/AAQ-28 in the base, spawn with our FLIR, 1 left in the rearming window.
- **Still a hypothesis for multiplayer:** not tested on a server.
- **Possible next step:** the ventral tank and the smoke pods have automatic numbers too, so they can have the same problem. Not changed.

## Turret model out of step with the picture, and false `LASER MASKED` (December 27, 2026)

- **Report:** the turret seems to look forward again while the picture stays locked behind, with `LASER MASKED`. Branch `pipo/flir-sync`.
- **Cause 1, turret model:** `avSimplest.dll` sent `angle / pi * 0.5` to arguments 11 and 12. The model keys (1 = 180 degrees) and `CockpitBase.dll` use `angle / pi`. The model showed half of the angle: with the picture at 180 degrees, the turret was at 90. It comes from the original DLL.
- **Cause 2, laser:** the DCS laser (`avRangefinder`, at FLIR + 0x708) heats up. After use it is refused until it is below 340 K, and it stops at 500 K. It also has 1,200 s of life, less 5 s for each switch on and off, and then fails until repair. The page showed any refusal as `LASER MASKED`, although the airframe mask was removed in `v1.4.1`. That this is what the player saw is likely, not confirmed.
- **Fix in `bin/avSimplest.dll`** (SHA-256 `c056e677...`, 38 bytes, `Dev/dll_v7/patch.py`):

| Where (rva) | Change |
|---|---|
| 0x469B, 0x46D6 | the multiplication by 0.5 is gone |
| 0x4638 | in place of the weapon type checks disabled in `v2.1.0`: the laser goes back to 288 K and 1,200 s of life in every frame |

- **Messages** (`Systems/CMFD/flir.lua`, `CMFD/Indicator/CMFD_FLIR.lua`), 4 s each:

| Message | Meaning |
|---|---|
| `FLIR NOT READY` | the FLIR is still cooling down or has no power |
| `FLIR FAILED` | the FLIR is damaged, needs repair |
| `LASER NOT READY` | the FLIR is fine but the laser did not start |
| `LASER OFF: CAGE` | `CAGE` switched it off |
| `LASER OFF: LOOK` | the look at a waypoint or point switched it off |
| `LASER STOPPED` | it went off and nobody asked for it |

- **Checked outside DCS:** the update function of both DLLs with a false payload, 2,294 positions: largest model error 90 degrees before, 0.0000 now; the laser is cold and new in every case and no other field changes. All messages checked with the Lua of DCS.
- **Status:** released in `v2.1.1` at the request of Pipo, not tested in DCS yet. To check: the turret in the F2 view with the target ahead, to the side and behind. It is not known if the arguments reach the model on the rail station of `v2.1.0`.
- **Rollback:** `Dev/dll_v7/antes/`.

## CCIP piper beyond the real impact point (December 27, 2026)

- **Report:** issue 55. CCIP bombs (Mk-82 and CBU) always fall short, in shallow and steep dives; the piper jumps near the target, with rudder and with small movements. CCRP is fine. Branch `pipo/ccip-fix`, only `Systems/weapon_system.lua`.
- **Cause 1, CCIP:** the target height was the altitude of the selected waypoint. In a mission waypoint that is the altitude to fly, not the ground. The piper marked the point where the bomb crosses that height, still in the air; seen from the cockpit it covers a point on the ground beyond the impact. Near that height the piper also moves much faster, and above it there is no piper.
- **Cause 2, CCIP R:** the radar height was multiplied by the cosine of pitch and bank, so the ground was too high in a dive or a turn, and it changed with every movement.
- **Same error in** the gun, the rockets, the APKWS and the delayed release (button pressed with the piper below the HUD).
- **Fix:** CCIP takes the height of the terrain at the impact point (up to 4 steps for each update, from the last solution). CCIP R takes the ground under the aircraft and keeps the last one above 1,600 m, as before. The delayed release finds where the line of the mark meets the terrain, and uses the height of that point.
- **Checked outside DCS** with a simulated bomb, distance between the ground covered by the piper and the impact (`Dev/ccip_curto`):

| Case, 1,000 m above the ground | Before | Now |
|---|---|---|
| CCIP, waypoint 600 m above the ground, 20 degree dive | 440 m short | 0 m |
| the same, 40 degree dive | 170 m short | 0 m |
| the same, bank 40 and crosswind | 344 m short | 1 m |
| ground going down | 680 m short | 0 m |
| CCIP, waypoint at 0 m | 100 m long | 0 m |
| CCIP R, dive 20 / 40 degrees | 27 / 51 m short | 0 m |
| CCIP R, dive 30 and bank 40 | 122 m short | 1 m |
| piper jump for each metre of height near the target | 8 mrad | 1.1 mrad |

- **Not changed:** with rudder the piper still moves sideways on the HUD, because it stays on the ground point while the nose moves. The bomb tables, wind and drag are the ones of DCS. CCRP still uses the altitude of the waypoint, so with a mission waypoint at flight altitude its solution can also be wrong; with a FLIR point it is not.
- **Status:** not tested in DCS. To check: Mk-82 and CBU in CCIP in shallow and steep dives, with a mission waypoint selected; CCIP R; gun and rockets; a release with the piper below the HUD.

### Range arc of the gun and rocket pipers (December 27, 2026)

- **Report (two-player test of build 1):** rockets hit exactly where the piper was, but the circle around it did not unwind; it did in the version before.
- **Likely cause:** the arc was `piper_range` of `avSimplest.dll`: range divided by a limit that only the DLL knows. Before the fix the range ended at the altitude of the waypoint, too short, so the arc started to unwind early. With the real range it stays full for longer. The limit was not measured.
- **Change:** `HUD_GRID.lua` draws its own arc (24 pieces) from the new param `WPN_CCIP_RANGE`, the straight distance to the impact point. It reads like a clock: full at 12,000 ft or more, then 1,000 ft for each hour. Marks at 6,000 ft and 1,000 ft, in the same places as before. The scale is our choice. The gun has it too (before: a plain circle), and so does the copy of the HUD on the CMFD.
- **Checked outside DCS:** range in dives, all CMFD and HUD pages load. **Not tested in DCS.**
