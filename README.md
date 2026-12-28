# Space Commander
Space duels with six degrees of freedom. Godot 4.8, no plugins.

- Duels against the AI, or 1v1 up to 4v4 over the local network or the internet, in lobbies open to anyone or with a code for friends
- Free for all: two to eight pilots, friends or AIs, everyone against everyone. Whoever is shot down comes back, and the first to a set number of kills wins
- Three missions, alone with AI wingmen or with up to three friends. Jupiter 2011: the last recording of a lost ship. Break swarms of living keys, trick a big one into ramming rocks, shoot the teeth out of the giant key before it opens its lock, and then one of you has to leave the ship and hold that lock shut by hand. The Leviathan: a living thing almost three kilometres long that swims through an asteroid field. Burst the sores along its body while it thrashes, sheds parasites and lunges at you, then fly into its mouth and destroy its heart. The alien carrier: fly through its bubble, destroy the six generators, dodge the railgun and its waves of fighters, and tear it apart piece by piece
- Free flight and race courses on nine space maps, from a relay station to a shattered dome city, a warship in six pieces, a clockwork station whose rings turn around you, and twin black holes that pull in debris and ships
- Low flying over endless canyons and mountains on five planets, with arches, wrecks and other things to fly through, and a score for close calls. There is gravity, which coupled flight makes up for by itself
- Races in low flying against friends or AIs: everyone earns points for daring, and whoever crashes or falls too far behind is out, in teams or up to eight pilots each for themselves
- Chases in low flying: one pilot flees and up to seven others hunt them. Whoever takes the runner down is on the run next, and the longest time on the run wins
- The Death Star, also for low flying: endless trenches full of machines, with zones where turrets lock on and shoot
- Atlantis, also for low flying: canals through a marble city full of moving machines, and glass tunnels along the bottom of the sea
- Cretaceous, also for low flying: winding river gorges, lanes between giant conifers and glowing caves full of dinosaurs (the T. rex can be shot), with an asteroid that returns every few minutes and a blast to outrun
- Jade Moon, also for low flying: a giant mine on a green moon, with drills, bucket-wheel diggers to fly through, rock walls blown open as you come, crystal tunnels under the ground, glowing rivers, and the maw, whose tentacles pull down whoever comes too close, however high, unless it is shot
- North Pole, also for low flying: snowy canyons under northern lights, straight through Santa's workshop with its presses and cranes, past candy canes, a toy train, elves with snowball cannons, polar bears and walruses, ice caves, while Santa flies ahead and loses presents that can be shot open
- Sunset Megacity, also for low flying: a retro-futuristic city in the evening sun, with rivers and parks, space buses to weave through and trains that cross, alleys between skyscrapers and getaway cars to shoot
- Your pilot walks up and climbs aboard before a match (skip it with any button, or switch it off in settings)
- Nine decals for each ship, in any three colors you like, and your own number on the hull
- Controller, or keyboard and mouse, with presets that fly like Elite Dangerous or Star Citizen; every button can be changed
- Online leaderboards for every map: best score and longest run in low flying, fastest lap in free flight (switch it off in settings and your results are taken down)
- Two looks: low poly (the default) or realistic, switched in settings

**Just want to play?** [Download the launcher for Windows](https://github.com/Arlati74/space-commander/raw/download/SpaceCommanderLauncher.exe) and run it. It installs the game, updates it and starts it. The game alone is also there as a [zip](https://github.com/Arlati74/space-commander/raw/download/SpaceCommander.zip).

To play from source, open the folder in Godot 4.8 and press F5.

Rules (no nodes, so they can run on a server or in tests):
- `flight_model.gd` flight; `ship_stats.gd` the three ships; `blaster.gd` the four guns
- `fighter.gd` shield, hull, energy; `duel.gd` shots, damage, rounds; `ai_pilot.gd` the opponent
- `ship_shape.gd` what of a ship can be hit: shots meet the parts its hull is drawn from, the world and other ships meet balls that fill it. A new or changed hull needs its balls there; `tests/test_hitboxes.gd` tells if they fit
- `brawl.gd` the free for all, a duel in which everyone is their own team: starting places, who gets a kill, and coming back
- `mission.gd` what all missions share, a duel of everyone against the AIs: waves and spare ships; `missions.gd` lists them; `hunt.gd` the one against the Leviathan (moods, lunges, sores, heart, with its numbers at the top), `leviathan.gd` how that is built and swims, `ai_hunter.gd` its wingmen; `siege.gd` the one against the carrier: levels, railgun and stages; `carrier.gd` how the alien carrier is built, turns and breaks apart; `part.gd` what on it can be shot; `ai_wing.gd` flies the wingmen; `breach.gd` Jupiter 2011: acts, moods, swarms and the sacrifice, with its numbers at the top, `vault.gd` its map, `course.gd` the curves everything there flies along (the host sends each as news), `shoal.gd` a swarm, `key_body.gd` the two big keys, `vault_view.gd`, `breach_story.gd` and `breach_hud.gd` what is seen and heard of it, `ai_locksmith.gd` its wingmen
- Guns are on gimbals: `duel.gd` GIMBAL_* sets how close to the nose a target must be
- `controls.gd` bindings, presets and which device is in use; `pilot.gd` turns them into ShipInput
- `arena.gd` solid objects, gates and spawn points; `maps.gd` the maps in space, with `dome.gd`, `titan.gd` and `clockwork.gd` for the big ones, made of `piece.gd` parts
- `horizon.gd` the map with two black holes (`Arena.wells`): their pull is in `flight_model.gd`, the debris that spirals in are `map_mover.gd` parts, whose ways `tools/find_debris.gd` picks
- `map_mover.gd` parts of a map that move, such as turning rings: solid, and in the same place for every player, because they go by `arena.time` alone; `cells.gd` finds what is close by
- `surface.gd` the endless land for low flying; `planets.gd` shape and colours of each planet
- `features.gd` picks the obstacles there; `rock_features.gd` and `landmarks.gd` make them out of `solid.gd` parts; `low_run.gd` scores the flying
- `race.gd` races between players in low flying; `ai_racer.gd` flies for the AIs, with `canyon_pilot.gd` finding the way
- `chase.gd` the chase, a race with guns: whose copy decides what, who is on the run and where pilots come back; `ai_chaser.gd` flees and hunts for the AIs
- `scenery.gd` small things on the land that are not solid
- `net.gd` lobbies and matches; `wire.gd` what is sent; `internet.gd` finds players by code and connects them through home routers, with `stun.gd`; `open_lobbies.gd` lists the lobbies anyone can join; `meeting/` is the small service they meet at
- `online.gd` tells that service what the player is doing and hears who else is online; `online_list.gd` shows it on the title page, and `launcher/online.go` in the launcher
- `scores.gd` the online leaderboards, kept by the same service; `score_table.gd` shows one. A new map gets its own by itself, as long as its id is 2 to 20 small letters

Picture and sound:
- `main.gd` joins menus and matches; `session.gd` runs one match and shows it
- `menu_base.gd`, `online_menu.gd`, `settings_menu.gd` and `front_end.gd` the menu pages, each building on the one before; `look.gd` their colors, fonts and shapes; `stage.gd` the hangar behind them (`hangar.gd`) with its gliding camera; `hud.gd`, with its colors in `ui.gd`
- `skins.gd` the decals; `paint.gd` the colours to choose from, and how a decal takes them on; `liveries.gd` the shapes on each; `livery.gd` cuts them, and the player's number, into the hull
- `ship_model.gd`, `mesh_kit.gd` meshes built in code; `space_view.gd` scenery (`map_view.gd` is the shared part), with `hole_view.gd` for black holes and `debris_view.gd` for what falls into them; `carrier_view.gd` for the alien carrier and `leviathan_view.gd` for the Leviathan; `effects.gd`; `sounds.gd`
- `station.gd` the Death Star's trenches, walls and turret zones; `station_works.gd` what is built there; `turrets.gd` who shoots; `station_view.gd` draws it
- `atlantis.gd` the drowned city, built on the Death Star's grid, and its passages under the sea; `atlantis_works.gd` its machines; `atlantis_view.gd` draws it
- `cretaceous.gd` the land of the dinosaurs, with its sea and lava streams; `cretaceous_works.gd` the animals and what else stands there; `wilds.gd` what they, the geysers and the asteroid do to the ship; `impact.gd` the asteroid that comes back every few minutes and never ends a run; `impact_view.gd` draws it
- `mine.gd` the land of the mined moon, with its pits and tunnels; `mine_works.gd` the machines, the maw and the crystals; `perils.gd` what the maw and the blasts do to the ship; `grip_view.gd` draws the arms that hold it
- `north_pole.gd` the land of the North Pole and where the workshop stands; `north_pole_works.gd` the workshop, toys, animals and elves; `yule.gd` what wakes the animals, and Santa and his presents; `sleigh_view.gd` draws those and the snow
- `ice_caves.gd` caves of ice for cold lands, here and in `frost.gd`, the frozen ranges
- `megacity.gd` the megacity's plan, houses and getaway cars; `traffic.gd` where every car and train is at any time; `megacity_works.gd` what stands in the avenues and on roofs; `megacity_view.gd` draws it, with the shadows from `city_shade.gd`. Its signs, `art/signs.png`, come from `tools/make_signs.py`
- `surface_view.gd` draws the land for low flying in chunks, built on other threads
- `boarding.gd` the opening scene; `pilot_figure.gd` the pilot, posed in code
- `wreck.gd` what is left of a destroyed ship: its hull cut into burning pieces; `blaze.gd` fire and smoke
- `style.gd` switches between the two looks; `real_surface_view.gd` and `shaders/real_*` draw the realistic one

Tests (also `test_livery.gd`, `test_race.gd`, `test_brawl.gd`, `test_mission.gd`, `test_hunt.gd` and `test_jupiter.gd` (their first lines explain more), `test_chase.gd`, `test_return.gd`, `test_wrecks.gd`, `test_movers.gd`, `test_clockwork.gd`, `test_horizon.gd`, `test_low_run.gd`, `test_turrets.gd`, `test_atlantis.gd`, `test_megacity.gd`, `test_cretaceous.gd`, `test_mine.gd`, `test_north_pole.gd`, `test_surface.gd`, `test_sounds.gd`, and `test_low.gd` with a display): `godot --headless --path . -s tests/test_flight.gd` and `tests/test_duel.gd`. `test_surface.gd -- PLANET real` tests the finer ground of the realistic look. With a display:
`-s tests/test_play.gd -- PICTURE_FOLDER` plays from the title page to the results, and
`-s tests/test_controls.gd -- PICTURE_FOLDER` covers the controller, settings and rebinding, and
`-s tests/test_style.gd -- PICTURE_FOLDER` switches looks everywhere, and
`-s tests/test_turbines.gd -- [real] PICTURE_FOLDER` watches the wind turbines turn, and
`-s tests/test_boarding.gd -- PICTURE_FOLDER` plays the opening scene.
Balance: `-s tests/balance.gd -- ships 1` (or `guns`, `skill`) lets the AI fight itself.
Leaderboards: `tests/test_scores.gd`, against a copy of the service (its first lines explain how).
LAN match between several copies: `tools/net_match.sh GODOT FOLDER` (add `MODE=race` in front for a race, `MODE=solo` for a race of everyone for themselves, `MODE=brawl KILLS=5` for a free for all, `MODE=mission` for the Leviathan (`MAP=carrier` for the carrier, `MOST=155 MAP=jupiter` for Jupiter 2011), or `MODE=chase CHASE_SECONDS=60` for a chase). Internet match between two pretend homes: `tools/home_routers.sh`. Open lobbies: `tests/test_open_lobby.gd` (its first lines explain how).
Menu pictures come from `tools/make_map_pictures.gd` and `tools/make_planet_pictures.gd` (add `-- real` for the realistic ones, and names of maps to redo only those).
See all paint jobs side by side: `tools/make_skin_pictures.gd` (its first lines explain how).
Textures come from `tools/make_textures.py`.
Sounds come from `tools/make_sounds.py`.
Build: `godot --headless --path . --export-release Windows build/SpaceCommander.exe`

Launcher (`launcher/`, in Go, no other tools needed):
- `update.go` finds, downloads, checks and swaps in new versions; `app.go` what the player can do; `stage.go` lays out and animates every frame as a list of things to draw; `art.go` pictures and letters
- `gl_windows.go` draws a frame with the graphics card, `soft.go` without one; `window_windows.go` the window. `--no-graphics-card` forces the second
- Build: `launcher/build.sh`. Tests: `go test .` in that folder
- `PICTURES=FOLDER go test .` saves pictures of every state. Its scenes come from `tools/make_launcher_scenes.gd` and `tools/pack_launcher_scenes.py`

What the launcher does on a computer: it reads `version.json` from this repository, downloads the game (and newer launchers) from here over HTTPS, checks each file's SHA-256, and unpacks the game into `%LocalAppData%\SpaceCommander`. It needs no administrator rights, adds nothing to Windows' startup, and sends nothing about the player. The published file can be checked: `launcher/build.sh` gives the same bytes from the commit named by `go version -m SpaceCommanderLauncher.exe`.

Publish a build: `tools/publish.py` (its first lines explain how). Launchers read `version.json` on the `download` branch.

The pictures under Play come from `tools/make_card_pictures.gd`, and the sounds and music from `tools/make_sounds.py`.

Fonts: Barlow and Barlow Condensed, SIL Open Font License (`fonts/LICENSE`).
