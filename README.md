# Game Arise (Godot 4.8 3D Action-RPG Prototype)

A 3D hack-and-slash Action-RPG prototype inspired by *Solo Leveling: Arise* combat mechanics, built in **Godot 4.8** with custom anime cel-shading shaders, articulated 3D `.glb` characters, dual-weapon combos, AI shadow summons, and hardware-scalable rendering presets (`Integrated` -> `Balanced` -> `Ultra`).

---

## Quick Start

1. **Install Godot 4** (if not installed yet):
   ```powershell
   winget install --id GodotEngine.GodotEngine --exact
   ```
2. **Play the Game** (auto-imports class cache on first launch):
   ```powershell
   .\play_game.bat
   ```
3. **Open in Godot 4 3D Editor**:
   ```powershell
   .\open_editor.bat
   ```
4. **Switch Graphics Quality Tier**:
   Press **`F4`** in-game to cycle **`Integrated (60 FPS Focus)`** -> **`Balanced`** -> **`Ultra`** *(enables 4K shadows, 4× MSAA + TAA, SDFGI real-time global illumination, floor reflections, volumetric dungeon fog, and 100% GPU particle density)*. Presets save locally per machine outside Git.

---

## Controls

| Input | Action |
| :--- | :--- |
| **`W A S D`** | Camera-relative 3D movement |
| **`Shift` / `Space`** | Anime Sprint / Jump |
| **`Mouse` / `Esc`** | Orbit 3D Camera / Release or Capture Mouse Cursor |
| **`Tab` / `Middle Mouse`** | Toggle Target Lock-On |
| **`Left-Click` / `J`** | 3-Hit Weapon Combo (with input buffering & soft target lunge) |
| **`Right-Click` / `K`** | Dash (`i-frames` + split-second **Extreme Evasion** bullet-time slow-mo) |
| **`Q`** | **Shadow Step QTE** (Unlocked on Extreme Evasion: teleport backstab + *Defense Down*) |
| **`F` / `3` / `Scroll`** | Dual-Weapon Swap (*Nightfang Twin Daggers* <-> *Titanbreaker Greatsword*) |
| **`E` / `1`** | Active Weapon Skill (*Phantom Flurry* / *Earthshatter Slam*) |
| **`R` / `2`** | Character Break Skill (*Death's Dance — Heavy Break*) |
| **`G`** | **Extract Shade** (When defeated Elites/Bosses enter their violet Shade Remnant state) |
| **`T`** | **Summon Shadow Legion** (Deploys up to 4 extracted AI Shadow Warriors) |
| **`C` / `4` & `V` / `5`** | **Support Hunter Assists** (*Aria Heal + ATK Buff* & *Kaelen Break + Frostbite Slow*) |
| **`P` / `H` / `I`** | **"The System" Window** (Allocate `STR/AGI/PER/INT/VIT`, equip 2pc/4pc Artifacts, launch **E -> S Rank Gates**) |
| **`F4`** | Cycle Graphics Quality Preset |

---

## Project Architecture

```text
├── autoload/         # InputManager, GraphicsManager, CombatJuice, HunterSystem
├── assets/models/    # Articulated 3D .glb character, boss, summon & weapon models
├── entities/
│   ├── common/       # CharacterRig3D (.glb loader, cel-shader & hand-socket binder)
│   ├── player/       # 3D movement/camera, Dual-Weapon combat, Shadow Legion controller
│   ├── enemies/      # Target Dummy, Gate Sentinel Striker, Crimson Commander Break Boss
│   └── summons/      # Autonomous AI Shadow Warriors & Support Hunter cameos
├── scenes/arenas/    # 3D Training & Dungeon Gate Arena
├── systems/
│   ├── combat/       # DamagePacket, Hitbox, Hurtbox, 3D floating DamageNumbers
│   ├── weapons/      # Data-driven WeaponData resources (.tres)
│   └── rpg/          # Timed E-to-S Rank 3-wave GateManager
├── ui/               # Raid HUD & "The System" RPG/Gate Window
└── vfx/              # Anime cel & outline shaders, 3D ribbon WeaponTrail3D, slash & telegraph shaders
```
