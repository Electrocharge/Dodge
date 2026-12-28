# Dodge!

A first-person run-and-dodge game built with Godot 4.

## Play / build

### Local
Open the project in Godot 4.x (project features tag: 4.8 / Mobile) and run the main scene.

### CI builds
GitHub Actions exports **Web**, **Linux**, and **Windows** on every push to `main` and on pull requests.

Artifacts appear under the workflow run → **Artifacts**.

Tag a release (`v1.0.0`) to attach zipped builds to the GitHub Release.

```bash
git tag v0.1.0
git push origin v0.1.0
```

### Export presets
See `export_presets.cfg` (Web / Linux / Windows Desktop).

## Controls
- **Move**: WASD / arrows / left stick
- **Jump**: Space / jump button
- **Slide / Crouch**: C, Ctrl, or crouch button (slides while moving)
