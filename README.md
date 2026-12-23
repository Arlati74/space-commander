# Winter Game
Low-poly space duels with six degrees of freedom. Godot 4.8, no plugins.

Rules (no nodes, so they can run on a server or in tests):
- `flight_model.gd` flight; `ship_stats.gd` the three ships; `blaster.gd` the four guns
- `fighter.gd` shield, hull, energy; `duel.gd` shots, damage, rounds; `ai_pilot.gd` the opponent
- Guns are on gimbals: `duel.gd` GIMBAL_* sets how close to the nose a target must be
- `controls.gd` bindings, layouts and which device is in use; `pilot.gd` turns them into ShipInput
- `arena.gd` solid objects, gates and spawn points

Picture and sound:
- `main.gd` joins menus and matches; `session.gd` runs one match and shows it
- `front_end.gd` every menu page; `stage.gd` the turntable; `hud.gd`; `ui.gd` shared style
- `ship_model.gd`, `mesh_kit.gd` meshes built in code; `space_view.gd` scenery (`map_view.gd` is the shared part); `effects.gd`; `sounds.gd`

- `surface.gd` the endless land for low flying (rules), `surface_view.gd` its drawing in chunks on other threads

Tests (also `test_surface.gd`, and `test_low.gd` with a display): `godot --headless --path . -s tests/test_flight.gd` and `tests/test_duel.gd`. With a display:
`-s tests/test_play.gd -- PICTURE_FOLDER` plays from the title page to the results, and
`-s tests/test_controls.gd -- PICTURE_FOLDER` covers the controller, settings and rebinding.
Balance: `-s tests/balance.gd -- ships 1` (or `guns`, `skill`) lets the AI fight itself.
Sounds come from `tools/make_sounds.py`.
Build: `godot --headless --path . --export-release Windows build/WinterGame.exe`

Font: Barlow Condensed, SIL Open Font License (`fonts/LICENSE`).
