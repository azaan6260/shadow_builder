# PrismGrid 3D

Native **Godot 4.3+ (GDScript)** 3D architectural shadow puzzle game.

There is now a **single app** in this repository under [`godot/`](godot/). The previous React/Three.js/Capacitor web prototype has been removed (still recoverable from git history).

## Automated GitHub Build

Every push to `main` or `master` (or manual dispatch in GitHub Actions) runs [`.github/workflows/build-mobile-app.yml`](.github/workflows/build-mobile-app.yml):

1. Imports the Godot 4.3 project and runs the full automated test suite (`godot/tests/test_puzzle_rules.gd`).
2. Exports the native **Android Debug APK** (`build/PrismGrid-3D-Android-Debug.apk`, package `com.prismgrid.app`, including `res://data/levels.json`).
3. Publishes **`PrismGrid-3D-Android-Debug.apk`** directly to the **`latest` GitHub Release** (no zip extraction needed on Android) and also uploads it as an Actions artifact (`compression-level: 0`).

## Local Development

See [`godot/README.md`](godot/README.md) for architecture details, controls, and running tests locally:

```bash
godot4 --headless --path godot --script res://tests/test_puzzle_rules.gd
```
