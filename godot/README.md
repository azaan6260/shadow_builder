# PrismGrid 3D — Godot 4 Native Port

This folder contains the native **Godot 4.3+ (GDScript)** port of **PrismGrid 3D**, built with the `mobile` renderer so Android and iOS run directly on Vulkan/Metal without a WebView.

The original React + Three.js + Capacitor web prototype at the repo root remains untouched as a reference.

## Project Structure

- `project.godot` — Godot 4.3+ configuration (Mobile renderer, MSAA 3D, 2048px directional shadow map, autoloads)
- `data/levels.json` — Verbatim export of all 20 campaign levels, constants, sun presets, themes, camera presets, and achievements from `src/types/puzzle.ts`
- `scenes/Main.tscn` — Root scene mounting `scripts/Main.gd`
- `scripts/core/`
  - `PuzzleRules.gd` — Pure deterministic rules (3-axis orthogonal rotation, gravity, cantilever overhang, AABB slab ray-casting, blank-block Light Tunnels, win check)
  - `LevelRepository.gd` — Autoload reading `data/levels.json` and generating deterministic Daily Architect Challenges
  - `ProgressStore.gd` — Autoload persisting progress, streaks, rank, theme, crane speed, audio mix, and achievements to `user://prismgrid_save.json`
  - `HintSolver.gd` — Real-time 3D Blueprint Hint solver (Gold VIP fix, Ditch permit, Shade-Seeker cooling, blank-block hints)
  - `GameState.gd` — Autoload managing state, undo snapshots (with `moves_count` persisted to prevent Reset+Undo exploit), crane transfer signals, blank-block selection, and yelling balcony events
- `scripts/audio/SoundManager.gd` — Procedural PCM audio (crane latch/thud, UI chimes, victory chord, and multi-formant yelling balcony resident voices)
- `scripts/world/`
  - `BlockMeshFactory.gd` — Solid modular units + hollow steel `pipe-frame` Blank Blocks (no inner solid core, glowing sun-through cavity aura)
  - `BalconyNode.gd` — Animated 1–3 residents, Gold VIP crown, Shade-Seeker awning, billboarded comic speech bubbles (`Label3D`), expanding sound-wave rings, and shadow preview ring
  - `TowerCraneNode.gd` — Hammerhead tower crane moving in lockstep with hoisted blocks across Cinematic / Brisk / Express speed modes
  - `CameraRig.gd` — Orthographic isometric camera with orbit drag, wheel/pinch zoom, and preset cycling (`G`)
  - `WorldBuilder.gd` — Sun atmosphere, towers, buildable pads vs courtyard gardens, zoning cap laser ceiling, volumetric sun rays (on by default), exact 4-corner angled shadow quads, blank-block pass-through preview rays, and raycast input
- `scripts/ui/HUD.gd` — Native desktop + touch Control UI, live shadow-trace / yell banner, level drawer (Campaign / Daily / Studio / Trophies), Field Manual, Out-of-Moves & Level Complete modals
- `tests/test_puzzle_rules.gd` — Headless automated test suite

## Running & Debugging

1. Open **Godot 4.3+** and import `godot/project.godot`.
2. Press **F5** to run (or export directly to Android/iOS via **Project → Export**).
3. Run headless verification tests from CLI:

```bash
godot4 --headless --path godot --script res://tests/test_puzzle_rules.gd
```

## Controls

- **Click block → click pad/block:** Crane-drop block onto target column
- **Drag / Wheel / Pinch:** Orbit camera and zoom
- **WASD / Arrows:** Slide selected block
- **X / Y / C (or 1 / 2 / 3):** Rotate 90° around X / Y / Z
- **Tab:** Cycle movable blocks · **B:** Cycle hollow Blank Blocks
- **V:** Toggle volumetric sun rays · **G:** Cycle camera presets · **H:** Blueprint Hint
- **Z:** Undo · **R:** Reset · **M:** Mute audio

## Next Step (Level Tuning)

All 20 levels are currently ported **verbatim** from the web prototype. As noted in the initial audit, 15 of the 20 original `targetPosition` layouts shade balconies due to `EXTRA_HALF_HEIGHT_POOL` overlays; tuning those levels and adding deliberate blank-block Light Tunnel solutions is the next clean iteration.
