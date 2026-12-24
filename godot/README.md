# PrismGrid 3D — Godot 4 Native Port

This folder contains the native **Godot 4.3+ (GDScript)** port of **PrismGrid 3D**, built with the `mobile` renderer so Android and iOS run directly on Vulkan/Metal without a WebView.

The original React + Three.js + Capacitor web prototype at the repo root remains untouched as a reference.

## Project Structure

- `project.godot` — Godot 4.3+ configuration (Mobile renderer, MSAA 3D, 2048px directional shadow map, autoloads)
- `data/levels.json` — Verbatim export of all 20 campaign levels, constants, sun presets, themes, camera presets, and achievements from `src/types/puzzle.ts`
- `scenes/Main.tscn` — Root scene mounting `scripts/Main.gd`
- `scripts/core/`
  - `PuzzleRules.gd` — Pure deterministic rules (3-axis orthogonal rotation, gravity, strict no-ghost placement, `bridge-plate` gap spanning, `mirror-block` beam rescues, AABB slab ray-casting, blank-block Light Tunnels, win check)
  - `LevelRepository.gd` — Autoload reading `data/levels.json` (including optional `targetRotation`) and generating deterministic Daily Architect Challenges
  - `ProgressStore.gd` — Autoload persisting progress, streaks, rank, theme, crane speed, audio mix, and achievements to `user://prismgrid_save.json`
  - `HintSolver.gd` — Real-time 3D Blueprint Hint solver (Gold VIP fix, Ditch permit, Shade-Seeker cooling, Mirror Block aim, Bridge Plate deck anchors, blank-block hints)
  - `GameState.gd` — Autoload managing state, undo snapshots (with `moves_count` persisted to prevent Reset+Undo exploit), auto-executed crane hints, tool selectors, and yelling balcony events
- `scripts/audio/SoundManager.gd` — Procedural PCM audio (crane latch/thud, UI chimes, victory chord, and multi-formant yelling balcony resident voices)
- `scripts/world/`
  - `BlockMeshFactory.gd` — Solid modular units, hollow steel `pipe-frame` Blank Blocks, open-grate steel `bridge-plate` decks, and angled heliostat `mirror-block` reflectors
  - `BalconyNode.gd` — Animated 1–3 residents, Gold VIP crown, Shade-Seeker awning, billboarded comic speech bubbles (`Label3D`, including `MIRROR!` rescued badges), expanding sound-wave rings, and shadow preview ring
  - `TowerCraneNode.gd` — Hammerhead tower crane moving in lockstep with hoisted blocks across Cinematic / Brisk / Express speed modes
  - `CameraRig.gd` — Orthographic isometric camera with orbit drag, wheel/pinch zoom, and preset cycling (`G`)
  - `WorldBuilder.gd` — Sun atmosphere, towers, buildable pads vs courtyard gardens, zoning cap laser ceiling, volumetric sun rays (on by default), exact 4-corner angled shadow quads, flat valid pad outlines (no floating ghost cubes), live golden Mirror Block beams, and raycast input
- `scripts/ui/HUD.gd` — Uncluttered 2-tier top header (`< Lvl >` · `Hint` / `Undo` / `Reset` / `Menu` + slim telemetry strip underneath), tools Menu popover (`Blank`, `Bridge`, `Mirror`, `Sun Rays`, `Camera`, `Audio`, `Rules`, `Levels/Daily/Studio/Trophies`), touch pads, Out-of-Moves & Level Complete modals
- `tests/test_puzzle_rules.gd` — Headless automated test suite

## Running & Debugging

1. Open **Godot 4.3+** and import `godot/project.godot`.
2. Press **F5** to run (or export directly to Android/iOS via **Project → Export**).
3. Run headless verification tests from CLI:

```bash
godot4 --headless --path godot --script res://tests/test_puzzle_rules.gd
```

## Controls

- **Click block → click valid pad/block/bridge:** Crane-drop block onto target column (zero ghost spots — use a **Bridge Plate** to span garden gaps!)
- **Drag / Wheel / Pinch:** Orbit camera and zoom
- **WASD / Arrows:** Slide selected block
- **X / Y / C (or 1 / 2 / 3):** Rotate 90° around X / Y / Z (use **Rot Y** to aim **Mirror Blocks**!)
- **Tab:** Cycle movable blocks · **B:** Cycle hollow Blank Blocks
- **V:** Toggle volumetric sun rays · **G:** Cycle camera presets · **H:** Auto-execute Hint move via Tower Crane
- **Z:** Undo · **R:** Reset · **M:** Mute audio

## Level Progression (Verified)

All 20 campaign levels in `data/levels.json` (v3) are mathematically verified by `tests/test_puzzle_rules.gd`:
- Crisp progression curve (`6` pieces on Level 01 scaling up to `14` pieces on Level 20).
- **Zero ghost overhangs:** every piece in both initial and target states passes strict `is_valid_piece_position` on real concrete pads (or resting directly atop an anchored **Bridge Plate**).
- **New puzzle elements:**
  - **Blank Block (`pipe-frame`)** across Levels 01–20 (sunlight passes straight through; at least 1 active Light Tunnel per level).
  - **Bridge Plate (`bridge-plate`, `2×1×1`)** introduced at Level 04 (anchors on a pad, spans a garden gap, and supports solid blocks stacked on top).
  - **Mirror Block (`mirror-block`, `1×1×1`)** introduced at Level 07 (rotates on Y to bounce a golden beam onto shaded balconies and rescue them).
- Every level opens with at least one visibly yelling/overheating balcony so the goal reads immediately on frame 1.
- Every level has a **verified winning solution** (`is_win == true`), zero overlaps, gravity-settled, and locked cores pinned.
