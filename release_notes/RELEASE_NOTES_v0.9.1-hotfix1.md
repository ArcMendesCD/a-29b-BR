# A-29B Super Tucano – DCSBrasil: Release Notes (`v0.9.1-hotfix1`)

> **Hotfix for `v0.9.1`** — Includes everything from [`v0.9.1`](https://github.com/peniku/a-29b-BR/releases/tag/v0.9.1) plus two targeted fixes below.
>
> **Project Identity:** **A-29B Super Tucano – DCSBrasil** for DCS World, a fork of the open-source module [`luizrenault/a-29b-community`](https://github.com/luizrenault/a-29b-community). **Authors and contributors:** Luiz Renault, Milaré, PaKo, Malamem, Athos, Dino, Jorge Rodrigues, Paoladelf, Farias, Skypork, CubeBoy, Rudel\_chw, EDAV, Urbi, Nosajthedevil, GOA -\_Max\_, gheoss, Pipo, 1Retalha, FellOmega-Rep, and others.

---

## Fixes in `v0.9.1-hotfix1`

### 1. Cockpit Screws Detached from Canopy Animation (`Cockpit/Shape/Cockpit_A-29B.EDM`, v11.1)
- Fixed an issue where opening the canopy caused fixed cockpit screws and rivets in mesh `59` to lift/rotate with the canopy (previously bound to canopy child node `7`).
- Rebound all fixed cockpit screws and rivets to static node `33`, keeping actual canopy hardware on nodes `7`, `9`, and `12`.

### 2. Progressive Wheel Brake Modulation (`bin/A29B_EFM.dll`, `FM/config.lua`, `Input/A-29B/joystick/default.lua`)
- Applied a blended hydraulic brake curve (`0.15 * x + 0.85 * x^2.2`) to `ED_FM_SUSPENSION_1/2_RELATIVE_BRAKE_MOMENT` so light toe-brake pressure (`2%–30%`) modulates smoothly during taxi without abrupt stops, while full pedal (`100%`) and parking brake retain full stopping power (3D cockpit pedals still animate linearly across full travel).
- Calibrated `brake_moment_main` in `FM/config.lua` from `8,000` to `4,800 N·m` per wheel (~`0.45 G` realistic max braking for the 3,900 kg A-29B).
- Removed a duplicate `Wheel Brake Right` axis entry in `Input/A-29B/joystick/default.lua`.

---

## Installation
1. Download **`A-29B-v0.9.1-hotfix1.zip`** below.
2. Extract the `A-29B` folder into `Saved Games\DCS\Mods\aircraft\A-29B` (replacing any previous version).
