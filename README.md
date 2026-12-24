# Assassin's Creed (2007) — Native PS4 Port (60 FPS)

A **native PlayStation 4 port** of the original *Assassin's Creed* (2007) built with [ReXGlue SDK](https://github.com/rexglue/rexglue-sdk), [reNut](https://github.com/masterspike52/reNut), [ps4-kit](https://github.com/iHaiDeeZ/ps4-kit), [OpenOrbis](https://github.com/OpenOrbis/OpenOrbis-PS4-Toolchain), and Mesa RADV.

The game runs directly on PS4 hardware at up to **60 FPS**, with **English & French language and subtitles**, a **cutscene skip**, and two standalone editions included in the same repository:

- **Edition 1 — *Assassin's Creed* (Vanilla 60 FPS):** the original 2007 look at up to 60 FPS with PS4 button prompts, English & French subtitles, and cutscene skip.
- **Edition 2 — *Assassin's Creed Remastered* (HD 60 FPS):** everything from the Vanilla edition **plus** 633 2K HD textures, 2× high-resolution shadows, reworked lighting/colors, and 16× anisotropic filtering.

Both editions use separate Title IDs (`ACRE00001` and `ACRE00002`) and separate save folders, so you can install both side by side on the same PS4.

---

## Editions Comparison

| Feature | Vanilla (`ACRE00001`) | Remastered (`ACRE00002`) |
|---|:---:|:---:|
| **60 FPS target & 60 Hz physics** | Yes | Yes |
| **1080p FSR output** | Yes | Yes |
| **PS4 DualShock 4 button icons** | Yes | Yes |
| **English & French language and subtitles** | Yes | Yes |
| **Cutscene skip (hold `○`)** | Yes | Yes |
| **633 2K HD textures** | — | **Yes** |
| **2× High-Resolution Shadows** | — | **Yes** |
| **Reworked 14-world ambiance & color grading** | — | **Yes** |
| **16× Anisotropic Filtering & 16-bit post-processing** | — | **Yes** |

### Visual Comparison (PS4 Hardware)

![Vanilla vs Remastered HD comparison on PS4 hardware](assets/comparison_vanilla_vs_remastered.jpg)

---

## Edition 1: *Assassin's Creed* — Vanilla 60 FPS

- **Up to 60 FPS & native 60 Hz physics:** smoother animations, parkour, combat, and camera without sped-up physics or Abstergo character glitches.
- **PlayStation 4 DualShock 4 button icons:** Xbox button prompts replaced with PS4 icons (`×`, `○`, `□`, `△`, `L1/R1`, `L2/R2`, Touchpad, `Options`) across menus, tutorials, and HUD — powered by [PlayStation Icons Mod for AC1 (Nexus Mods #71)](https://www.nexusmods.com/assassinscreed/mods/71).
- **Full English & French Subtitles:** 2,618 synced dialogue lines in English and French using a clean font matching the original Animus UI — powered by [SubtitleSynchAC1 (GitHub)](https://github.com/bloxtbc/SubtitleSynchAC1) / [Nexus Mods #153](https://www.nexusmods.com/assassinscreed/mods/153).
- **Cutscene Skip (hold `○`):** the `(○) Skip` prompt stays hidden by default; press any face button during a cutscene to reveal it, then **hold `○`** for a clean silent fade-to-black skip with built-in anti-softlock protection for interactive Abstergo sequences.

---

## Edition 2: *Assassin's Creed Remastered* — HD 60 FPS

Includes everything from **Edition 1** ([PlayStation Icons Mod #71](https://www.nexusmods.com/assassinscreed/mods/71), [SubtitleSynchAC1](https://github.com/bloxtbc/SubtitleSynchAC1) / [Nexus Mods #153](https://www.nexusmods.com/assassinscreed/mods/153), and cutscene skip), plus a visual overhaul built on community mods:

- **633 2K HD Textures:** upgraded stone, brickwork, roofs, wood, carpets, outfits, and world details across Damascus, Acre, Jerusalem, and Masyaf — assets from [Assassin's Creed Remastered — Natural Version (Nexus Mods #152)](https://www.nexusmods.com/assassinscreed/mods/152).
- **2× High-Resolution Shadows:** doubled shadow map resolution for sharper character and building shadows — inspired by [High Resolution Shadows for AC1 (Nexus Mods #119)](https://www.nexusmods.com/assassinscreed/mods/119).
- **Reworked Ambiance (all 14 worlds) & Color Grading:** removes the washed-out tint in favor of deeper contrast, richer natural colors, and subtle highlight glow — built on [Assassin's Creed Remastered — Natural Version (Nexus Mods #152)](https://www.nexusmods.com/assassinscreed/mods/152), with presets referencing [AC1's True Colors (Nexus Mods #107)](https://www.nexusmods.com/assassinscreed/mods/107) and [Realistic Visual AC1 (Nexus Mods #57)](https://www.nexusmods.com/assassinscreed/mods/57).
- **Sharper 1080p Presentation:** **16× Anisotropic Filtering**, sharper medium-distance textures, **16-bit** post-processing precision, and **1080p FSR** upscaling.

---

## Performance & Framerate (Tested on Base PS4)

Measured directly on a **standard (non-Pro) PS4**:

| Scenario (Base PS4) | Vanilla | Remastered |
|---|---:|---:|
| **3D Menus / Animus** | **60 FPS** | **60 FPS** |
| **Abstergo Lab** | **60 FPS** | **60 FPS** |
| **Masyaf (village & fortress)** | **58–60 FPS** | **58–60 FPS** |
| **Masyaf Siege (heaviest battle)** | **55–60 FPS** | **55–60 FPS** |
| **Damascus / Cities — exploration & rooftops** | **55–60 FPS** | **55–60 FPS** |
| **Dense city districts — fast sprinting / crowds / streaming** | **Drops to ~45–55 FPS** | **Drops to ~45–55 FPS** |

- The game stays around **55–60 FPS** most of the time, with temporary **drops down to ~45 FPS** during heavy city sprinting, large crowds, and district streaming transitions.
- Vanilla and Remastered perform very closely, and a pre-compiled cache of 34,509 shaders is bundled in each `.pkg` to avoid first-run shader stutter.

---

## Required Xbox 360 Version (Bring Your Own Game)

> **Important:** this repository contains **zero original game files** (no `.iso`, no `.forge`, no videos, no prebuilt `.pkg`). You must provide **your own Xbox 360 copy** of *Assassin's Creed* (2007).

- **Base version:** Xbox 360 **USA / Europe** retail release **Rev 1** (`En,Fr,De,Es,It`).
  - `Title ID:` `555307D4`
  - `Media ID:` `15C1FA47`
  - `Entry Point:` `0x828E4700`
  - `default.xex` SHA-256: `6C1D69D58E5FC0FEEF6D5E48E45EA8B6B529B75E1ECE996359B7A47616316FC3`
  - *(The build script verifies `default.xex` automatically and rejects Rev 0 / other regions before packaging to prevent a black screen on launch.)*
- **Accepted input formats:**
  1. **Raw Xbox 360 `.iso` file** *(extracted automatically by the script)*
  2. **Already-extracted folder** containing `Data360.forge`, `Data360_*.forge`, `default.xex`, and `Videos/`

---

## How to Build Your PS4 `.pkg`

### Windows (1 Double-Click)

1. Clone the repository:

```powershell
git clone https://github.com/samou00961-cyber/ac1-ps4.git
cd ac1-ps4
```

2. Place your Xbox 360 `.iso` (or extracted folder containing `Data360.forge` + `Videos/`) inside **`game/`**:

```text
ac1-ps4/
└── game/
    └── Assassins_Creed.iso
```

*(Or leave `game/` empty to pick your `.iso` / `Data360.forge` from a Windows file dialog.)*

3. Double-click **`BUILD_WINDOWS.bat`**, choose your edition (`Vanilla`, `Remastered`, or `Both`) and default language (`English` or `French`).

Your finished `.pkg` file(s) will be created in **`output/`**:

```text
output/
├── AC1-PS4-VANILLA-60FPS-COMPLETE.pkg
└── AC1-PS4-HD-REMASTERED-COMPLETE.pkg
```

*(Optional CLI: `.\scripts\build_pkg.ps1 -Edition both -Lang en -GamePath "D:\Games\AC1.iso"`)*

### Linux / WSL

```bash
git clone https://github.com/samou00961-cyber/ac1-ps4.git
cd ac1-ps4
# Drop your .iso or extracted folder in ./game/, then run:
./build_pkg.sh
```

*(Optional CLI: `./build_pkg.sh --edition both --lang en --game "/path/to/Assassins_Creed.iso"`)*

---

## Installing on PS4 (GoldHEN)

1. Copy the generated `.pkg` file(s) to an **exFAT USB drive** (or `/data/pkg/` via FTP).
2. Install via **GoldHEN → Package Installer**.
3. Launch **Assassin's Creed** or **Assassin's Creed Remastered** from the PS4 Home Screen.

To switch between **English / French** and toggle **subtitles** later, go to **`Options → General`** in-game (subtitles switch immediately; voice audio updates after a restart).

---

## FAQ

- **Can I install Vanilla and Remastered on the same PS4?**
  Yes. They use separate Title IDs (`ACRE00001` and `ACRE00002`), separate Home Screen icons, and separate save folders (`/data/AC1/` and `/data/AC1_HD/`).
- **Can I import an existing save file?**
  Yes — copy your `assassin.dat` save file via FTP into `/data/AC1/` (Vanilla) or `/data/AC1_HD/` (Remastered).

---

## Credits

### Community Mods
- [PlayStation Icons Mod for AC1 (Nexus Mods #71)](https://www.nexusmods.com/assassinscreed/mods/71) — DualShock 4 button prompt icons
- [SubtitleSynchAC1 (`bloxtbc/SubtitleSynchAC1`)](https://github.com/bloxtbc/SubtitleSynchAC1) / [Nexus Mods #153](https://www.nexusmods.com/assassinscreed/mods/153) — English & French subtitle databases
- [Assassin's Creed Remastered — Natural Version (Nexus Mods #152)](https://www.nexusmods.com/assassinscreed/mods/152) — 2K HD texture pack, 14-world ambiance, and color preset base
- [High Resolution Shadows for AC1 (Nexus Mods #119)](https://www.nexusmods.com/assassinscreed/mods/119) — high-resolution shadow reference
- [AC1's True Colors (Nexus Mods #107)](https://www.nexusmods.com/assassinscreed/mods/107) & [Realistic Visual AC1 (Nexus Mods #57)](https://www.nexusmods.com/assassinscreed/mods/57) — color grading & visual preset references

### Open-Source Toolchains, Runtime & Libraries
- [ReXGlue SDK (`rexglue/rexglue-sdk`)](https://github.com/rexglue/rexglue-sdk) & [Xenia](https://xenia.jp) — Xbox 360 static recompilation SDK & runtime
- [reNut (`masterspike52/reNut`)](https://github.com/masterspike52/reNut) & [mgr-nx-deko (`tuancapoo/mgr-nx-deko`)](https://github.com/tuancapoo/mgr-nx-deko) — Direct3D-level renderer layer
- [plume (`renderbag/plume`)](https://github.com/renderbag/plume) — Vulkan graphics abstraction layer
- [ps4-kit (`iHaiDeeZ/ps4-kit`)](https://github.com/iHaiDeeZ/ps4-kit) — PS4 homebrew toolchain, runtime & Mesa RADV integration
- [OpenOrbis PS4 Toolchain (`OpenOrbis/OpenOrbis-PS4-Toolchain`)](https://github.com/OpenOrbis/OpenOrbis-PS4-Toolchain) — open-source PS4 toolchain
- [XenonRecomp (`hedge-dev/XenonRecomp`)](https://github.com/hedge-dev/XenonRecomp) & [XenosRecomp (`hedge-dev/XenosRecomp`)](https://github.com/hedge-dev/XenosRecomp) — PowerPC & Xenos shader recompilation
- [LibOrbisPkg (`maxton/LibOrbisPkg`)](https://github.com/maxton/LibOrbisPkg) — PS4 `.pkg` packaging & validation
- [Mesa 3D](https://mesa3d.org) — RADV Vulkan driver
- **Ubisoft Montreal** — *Assassin's Creed* (2007)
