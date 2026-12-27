# PrismGrid 3D — Godot 4 Native Port

This folder contains the native **Godot 4.6.3 (GDScript)** implementation of **PrismGrid 3D**, built with the `gl_compatibility` (GLES3) renderer in portrait orientation (`720×1280` base), adaptive PNG launcher icons, Android API 36 targeting, and 16 KB page-size alignment.

## Project Structure

- `project.godot` — Godot 4.6.3 configuration (Portrait mode, `gl_compatibility` GLES3 renderer, 2048px directional shadow map, autoloads)
- `export_presets.cfg` — Dual Android presets: **Android** (direct `arm64-v8a` debug APK, v2+v3 signed) and **Android Play Store** (dual-ABI Gradle AAB, API 24 min / API 36 target)
- `assets/icons/` — Supersampled adaptive Android launcher icons (`icon_main_192.png`, `icon_fg_432.png`, `icon_bg_432.png`) and `512×512` `playstore_icon_512.png`
- `data/levels.json` — 40 precision-verified `v7` campaign levels (`<= 5` concrete pads per level, `maxD = 0`), constants, sun presets, themes, camera presets, and achievements
- `scenes/Main.tscn` — Root scene mounting `scripts/Main.gd`
- `scripts/core/`
  - `PuzzleRules.gd` — Pure deterministic rules (3-axis orthogonal rotation, gravity, strict no-ghost placement, ultra-thin flush `bridge-plate` seating & two-tower gap spanning, `mirror-block` beam rescues, AABB slab ray-casting, blank-block Light Tunnels, win check)
  - `LevelRepository.gd` — Autoload reading `data/levels.json` (including optional `targetRotation`) and generating deterministic Daily Architect Challenges
  - `ProgressStore.gd` — Autoload persisting progress, streaks, rank, theme, crane speed, audio mix, haptics, and tutorial state to `user://prismgrid_save.json`
  - `HintSolver.gd` — Real-time 3D Blueprint Hint solver (Gold VIP fix, Ditch permit, Shade-Seeker cooling, Mirror Block aim, flat Y-only Bridge Plate deck anchors, blank-block hints)
  - `GameState.gd` — Autoload managing state, undo snapshots (with `moves_count` persisted to prevent Reset+Undo exploit), auto-executed crane hints, auto-deselect on placement, Y-only Bridge Plate lock, and yelling balcony events
- `scripts/audio/SoundManager.gd` — Procedural PCM audio (optional Fmaj9 ambient city pad + breeze loop [off by default], non-musical electric winch motor whine, latch/thud, UI chimes, multi-formant yelling balcony voices) paired with rate-limited mobile haptics (on by default)
- `scripts/world/`
  - `ProceduralTextures.gd` — Runtime RGBA8 procedural textures (reflective window-grid building facades, weathered asphalt, travertine pavers, lush grass)
  - `CityEnvironment.gd` — Unobstructed realistic urban scene (NO front `+Z` buildings; stepped skyline behind/flanks, multi-branch layered trees, cypresses, flower beds, benches, tiered fountain, detailed vehicles with sloped glass & alloy wheels, multi-puff sunlit clouds, articulated soaring birds)
  - `BlockMeshFactory.gd` — Flush-seating warm limestone modular units, hollow steel `pipe-frame` Blank Blocks, ultra-thin flat `bridge-plate` steel decks, and angled heliostat `mirror-block` reflectors
  - `BalconyNode.gd` — Glass balustrade railings, terracotta potted plants, proportioned articulated residents (skin tones, hair, shoes, contoured jackets, two-segment arms/hands), Gold VIP crown, Shade-Seeker awning, comic speech bubbles, and sound-wave rings
  - `TowerCraneNode.gd` — Hammerhead tower crane lifting selected blocks immediately and moving in lockstep with modulated motor whine across Cinematic / Brisk / Express speed modes
  - `CameraRig.gd` — Orthographic isometric camera with portrait framing boost, orbit drag, wheel/pinch zoom, and preset cycling (`G`)
  - `WorldBuilder.gd` — Vivid `ProceduralSkyMaterial` (`BG_SKY`, sky ambient & reflections, fog OFF, Linear tonemapping), cool sky-fill bounce light, textured sandstone/terracotta towers, tight buildable pads vs grass gardens, volumetric sun rays, thin Bridge Plate shadows + wall-climb shadow patches, cyan selection frame, and live Mirror beams
- `scripts/ui/`
  - `RotateJoystick.gd` — Circular draggable touch/mouse rotation joystick (`Y` left/right, `X` up, `Z` down; dims `X`/`Z` when a flat Bridge Plate is selected)
  - `HUD.gd` — Home / Title overlay over the live 3D city, dynamic Android safe-area insets, hardware back-button navigation & exit confirmation, interactive 3-step Level 01 tutorial pill, portrait-scaled 2-tier header + telemetry strip, enlarged Move D-Pad & Rotate Joystick, Settings & Audio Mix modal, Tools Menu, Level Drawer, Field Manual, Out-of-Moves & Level Complete modals
- `tests/test_puzzle_rules.gd` — Headless automated test suite

## Running & Debugging

1. Open **Godot 4.6.3** and import `godot/project.godot`.
2. Press **F5** to run (or export directly to Android/iOS via **Project → Export**).
3. Run headless verification tests from CLI:

```bash
godot4 --headless --path godot --script res://tests/test_puzzle_rules.gd
```

## Google Play Signed AAB (GitHub Actions Secrets)

Every push to `main` runs Godot 4.6.3 tests, exports the direct debug APK to the rolling `latest` Release, verifies **API 36** and **16 KB ELF page alignment**, and builds the **Android Play Store** `.aab`. To emit a **release-signed `.aab`** ready for Play Console, add these 4 repository secrets (**Settings → Secrets and variables → Actions**):

- `ANDROID_KEYSTORE_BASE64` — base64-encoded private `.keystore`/`.jks` upload key (never commit the keystore!)
- `ANDROID_KEYSTORE_PASSWORD` — keystore password
- `ANDROID_KEY_ALIAS` — upload key alias
- `ANDROID_KEY_PASSWORD` — key password (match keystore password for PKCS12)

## Controls

- **Tap block → tap valid pad/block/bridge:** Crane-drop block onto target column and auto-deselect immediately so the next tap cannot accidentally move it
- **Drag / Wheel / Pinch:** Orbit camera and zoom
- **Bottom-left D-Pad / WASD / Arrows:** Slide selected block (center `•` cycles blocks)
- **Bottom-right Rotate Joystick / X / Y / C (or 1 / 2 / 3):** Rotate 90° around X / Y / Z (**free — does not count as a move**; **Bridge Plates** rotate flat on **Y** only; use **Y** to aim **Mirror Blocks**)
- **Tab:** Cycle movable blocks · **B:** Cycle hollow Blank Blocks
- **V:** Toggle volumetric sun rays · **G:** Cycle camera presets · **H:** Auto-execute Hint move via Tower Crane
- **Z:** Undo · **R:** Reset · **M:** Mute audio

## Level Progression (Verified `v7` Precision Puzzles)

All 40 campaign levels in `data/levels.json` (`version: 7`) are mathematically verified by `tests/test_puzzle_rules.gd`:
- **Strict zero collateral shade (`maxD = 0`)** and **ultra-tight footprints (`2–5` concrete pads)** — zero spare dump pads, every single piece required (`all_blocks_placed == true`).
- **Ray-critical Blank Blocks (`pipe-frame`):** every Blank Block sits directly on a sunny or Gold VIP balcony's light ray — swapping any Blank Block for a solid cube immediately fails the level.
- **Two-tower elevated Skybridges (`3×1×1` from Level 04):** must rest on **two separate block towers** (cantilevers rejected!) spanning an open air gap underneath, carrying stacked blocks directly on top above the gap.
- **Rescue-critical Mirrors (`mirror-block` from Level 08):** every Mirror must actively rescue a physically shaded balcony; removing or mis-aiming any Mirror breaks the win.
- **Master & Grandmaster Expansion (Levels 21–40):** cross-sun Morning/Afternoon angles, **Double-Deck Dual Skybridges** (L26–L30 & L36–L40 — two stacked open-gap `3×1×1` bridges!), dual ray-critical Blank Blocks, dual rescue-critical Mirrors, locked piers, and `7F` skyscraper caps.
