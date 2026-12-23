# Winter Game
Six-degrees-of-freedom space duels in low-resolution, limited-palette 3D. Godot 4.8, no plugins.

- `scripts/flight_model.gd` flight physics; `scripts/ship_stats.gd` every tuning number
- `scripts/arena.gd` solid objects and course; `scripts/space_view.gd` how they look
- `scripts/ship_model.gd` ship and cockpit meshes, built in code by `mesh_kit.gd`
- `scripts/main.gd` 60 Hz loop, camera, picture scaling; `hud.gd`, `menu.gd`
- `tools/make_art.py` regenerates `art/`

Tests: `godot --headless --path . -s tests/test_flight.gd`, and with a display `-s tests/test_controls.gd`.
Build: `godot --headless --path . --export-release Windows build/WinterGame.exe`
