# PrismGrid 3D — Godot 4 Native Port

This folder contains the native **Godot 4.3+ (GDScript)** implementation of **PrismGrid 3D**, built with the `mobile` renderer in portrait orientation (`720×1280` base) so Android and iOS run directly on Vulkan/Metal without a WebView.

## Project Structure

- `project.godot` — Godot 4.3+ configuration (Portrait mode, Mobile renderer, MSAA 3D, 2048px directional shadow map, autoloads)
- `data/levels.json` — 20 redesigned `v4` tight-footprint campaign levels (`2–5` concrete pads per level), constants, sun presets, themes, camera presets, and achievements
- `scenes/Main.tscn` — Root scene mounting `scripts/Main.gd`
- `scripts/core/`
  - `PuzzleRules.gd` — Pure deterministic rules (3-axis orthogonal rotation, gravity, strict no-ghost placement, ultra-thin flush `bridge-plate` seating & gap spanning, `mirror-block` beam rescues, AABB slab ray-casting, blank-block Light Tunnels, win check)
  - `LevelRepository.gd` — Autoload reading `data/levels.json` (including optional `targetRotation`) and generating deterministic Daily Architect Challenges
  - `ProgressStore.gd` — Autoload persisting progress, streaks, rank, theme, crane speed, audio mix, and achievements to `user://prismgrid_save.json`
  - `HintSolver.gd` — Real-time 3D Blueprint Hint solver (Gold VIP fix, Ditch permit, Shade-Seeker cooling, Mirror Block aim, flat Y-only Bridge Plate deck anchors, blank-block hints)
  - `GameState.gd` — Autoload managing state, undo snapshots (with `moves_count` persisted to prevent Reset+Undo exploit), auto-executed crane hints, auto-deselect on placement, Y-only Bridge Plate lock, and yelling balcony events
- `scripts/audio/SoundManager.gd` — Procedural PCM audio (seamless looping electric hoist/slew crane motor hum, latch/thud, UI chimes, victory chord, and multi-formant yelling balcony resident voices)
- `scripts/world/`
  - `CityEnvironment.gd` — Immersive surrounding city (perimeter roads, sidewalks, streetlamps, botanical park, fountain plaza, skyline towers, animated traffic, drifting clouds, flapping birds) with shadow casting disabled to keep puzzle shadows sharp
  - `BlockMeshFactory.gd` — Flush-seating solid modular units, hollow steel `pipe-frame` Blank Blocks, ultra-thin flat `bridge-plate` steel decks, and angled heliostat `mirror-block` reflectors
  - `BalconyNode.gd` — Animated 1–3 residents, Gold VIP crown, Shade-Seeker awning, billboarded comic speech bubbles (`Label3D`, including `MIRROR!` rescued badges), expanding sound-wave rings, and shadow preview ring
  - `TowerCraneNode.gd` — Hammerhead tower crane moving in lockstep with hoisted blocks and modulated electric motor hum across Cinematic / Brisk / Express speed modes
  - `CameraRig.gd` — Orthographic isometric camera with portrait framing boost, orbit drag, wheel/pinch zoom, and preset cycling (`G`)
  - `WorldBuilder.gd` — Sun atmosphere, towers, tight buildable pads vs courtyard gardens, zoning cap laser ceiling, volumetric sun rays (on by default), exact 4-corner angled shadow quads, flush flat valid pad outlines, live golden Mirror Block beams, and raycast input
- `scripts/ui/`
  - `RotateJoystick.gd` — Circular draggable touch/mouse rotation joystick (`Y` left/right, `X` up, `Z` down; dims `X`/`Z` when a flat Bridge Plate is selected)
  - `HUD.gd` — Portrait-scaled 2-tier top header (`< Lvl >` · `Hint` / `Undo` / `Reset` / `Menu` + telemetry strip), enlarged Move D-Pad & Rotate Joystick, Tools Menu popover, Level Drawer, Field Manual, Out-of-Moves & Level Complete modals
- `tests/test_puzzle_rules.gd` — Headless automated test suite

## Running & Debugging

1. Open **Godot 4.3+** and import `godot/project.godot`.
2. Press **F5** to run (or export directly to Android/iOS via **Project → Export**).
3. Run headless verification tests from CLI:

```bash
godot4 --headless --path godot --script res://tests/test_puzzle_rules.gd
```

## Controls

- **Tap block → tap valid pad/block/bridge:** Crane-drop block onto target column and auto-deselect immediately so the next tap cannot accidentally move it
- **Drag / Wheel / Pinch:** Orbit camera and zoom
- **Bottom-left D-Pad / WASD / Arrows:** Slide selected block (center `•` cycles blocks)
- **Bottom-right Rotate Joystick / X / Y / C (or 1 / 2 / 3):** Rotate 90° around X / Y / Z (**Bridge Plates** rotate flat on **Y** only; use **Y** to aim **Mirror Blocks**)
- **Tab:** Cycle movable blocks · **B:** Cycle hollow Blank Blocks
- **V:** Toggle volumetric sun rays · **G:** Cycle camera presets · **H:** Auto-execute Hint move via Tower Crane
- **Z:** Undo · **R:** Reset · **M:** Mute audio

## Level Progression (Verified `v4`)

All 20 redesigned campaign levels in `data/levels.json` (`version: 4`) are mathematically verified by `tests/test_puzzle_rules.gd`:
- **Tight buildable footprints:** only `2–5` concrete pads per level (`<= 7` cap), making every placement deliberate and forcing vertical stacking, bridges, and mirrors.
- **Zero ghost overhangs:** every piece in both initial and target states passes strict `is_valid_piece_position` on real concrete pads (or resting flush atop an anchored **Bridge Plate**).
- **Puzzle elements:**
  - **Blank Block (`pipe-frame`)** across Levels 01–20 (sunlight passes straight through; at least 1 active Light Tunnel per level).
  - **Bridge Plate (`bridge-plate`, `2×1×1`)** from Level 04 (anchors on a pad, spans a real garden gap, rotates flat on **Y** only, ultra-thin deck seats upper blocks flush with zero air gap).
  - **Mirror Block (`mirror-block`, `1×1×1`)** from Level 07 (rotates on Y to bounce a golden beam onto shaded balconies and rescue them).
- Every level opens with at least one visibly yelling/overheating balcony and has a **verified winning solution** (`is_win == true`), zero overlaps, gravity-settled, and locked cores pinned.
