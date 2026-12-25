class_name Planets
extends RefCounted
## The places for low flying: how the land is shaped, and its colours. `real` is for
## the realistic style: textures for plain, river bed and summits, and [dark, light] colours.

const RANDOM := "random planet"
const IDS: Array[String] = ["mesa", "frost", "highland", "dusk", "ash", "station", "atlantis", "megacity", "cretaceous", "jademoon", "northpole"]
## Shape: `floor` is half a canyon's width and `wall` the width of its slope, in
## metres; `peaks` how high mountains rise above the plain; `ranges` how much of the
## land they cover, 0 to 1; `sharp` 1 for rounded and more for pointed mountains;
## `spires` and `bridges` how often they stand in the way, 0 to 1.
## `gullies` how deep gullies cut the walls, 0 to 1; `river` whether a river bed winds
## through the canyons, and `water` what fills it (and lakes), if anything. `lone` is what
## stands on the plains, one in each square of `lone_cell` metres. `dunes`, `steps` (height of
## shelves on mountains) and `cracks` (depth of crevasses) are in metres.
## `scenery` lists the kinds from Scenery and how many a chunk may hold, `mix` a second
## colour for the plain and for the canyon bed, `plant` the colour of leaves.
## `busy` is how many stretches of canyon hold something from Features, 0 to 1, and
## `canyon` and `open` (the plains) which kinds, with weights.
const ALL := {
	"mesa": {"name": "RED MESA", "blurb": "Deep canyons under lone table mountains.",
		"floor": 110.0, "wall": 105.0, "peaks": 620.0, "ranges": 0.60, "sharp": 1.5, "spires": 0.50, "bridges": 0.36,
		"gullies": 0.8, "river": true, "lone": "table", "lone_cell": 1500.0, "dunes": 20.0, "steps": 135.0,
		"scenery": {"boulder": 60, "cactus": 44, "bush": 90, "scrub": 40}, "mix": ["bd8f52", "c98f58"], "plant": "8a9452",
		"busy": 0.75, "canyon": {"arch": 1.6, "keyhole": 1.3, "hoodoos": 1.4, "leaning": 0.7, "shelf": 0.7, "garden": 0.6, "gate": 0.5, "steps": 0.4, "hulk": 0.9, "pipeline": 1, "pylons": 0.6}, "open": {"arch": 1.0, "hoodoos": 1.0, "monoliths": 0.6, "ring": 0.4, "hulk": 0.7, "pylons": 0.4},
		"top": "cf8450", "bed": "e3ae70", "peak": "e9b98a", "rock": ["a34b30", "c76b40", "86402f"], "zenith": "2f66a8", "horizon": "f0cba4", "light": "ffe2bd", "shade": "8d8fb4", "moon": "e8d3c0",
		"real": {"surfaces": ["ground", "sand", "ground"], "stone": ["6e3a26", "c08a63"], "plain": ["75492f", "bb8a60"], "river": ["a87448", "dcb688"], "summit": ["8a5c40", "d0a47c"],
			"layers": 1.0, "cover": 0.30, "air": ["38659a", "dcc3a6"], "sun": "ffe3c0", "ambient": "8f9ab4", "boulders": 40, "trees": 0}},
	"frost": {"name": "FROST PEAKS", "blurb": "Sharp, snowy ranges with frozen rivers between them.",
		"floor": 115.0, "wall": 130.0, "peaks": 1150.0, "ranges": 0.95, "sharp": 1.9, "spires": 0.35, "bridges": 0.18,
		"gullies": 0.7, "river": true, "lone": "lake", "lone_cell": 2300.0, "cracks": 62.0,
		"water": {"tone": "9ccde0", "deep": "4f93b8", "glow": 0.0, "shine": 0.5},
		"scenery": {"boulder": 50, "shard": 60, "fir": 170}, "mix": ["a9c6da", "b4d5e4"], "plant": "5f8578", "fir": "3d6466", "snowy": true,
		"busy": 0.75, "canyon": {"arch": 0.6, "shards": 1.8, "divide": 1.2, "gate": 1.1, "ribs": 0.8, "leaning": 0.5, "keyhole": 0.5, "ice_gate": 1.4, "radar": 0.9, "pylons": 0.45}, "open": {"shards": 1.0, "ring": 0.8, "monoliths": 0.4, "radar": 0.7, "pylons": 0.3},
		"top": "c3d6e4", "bed": "86b6cd", "peak": "ffffff", "rock": ["5c718a", "8199ae", "4a5d75"], "zenith": "2358a4", "horizon": "c9e1f0", "light": "fff1dc", "shade": "7f9cc8", "moon": "f0e4d8",
		"real": {"surfaces": ["snow", "ice", "snow"], "stone": ["2c3138", "7f868e"], "plain": ["aebccc", "f2f6fc"], "river": ["1f4a5c", "c4dfe8"], "summit": ["bccadb", "ffffff"],
			"layers": 0.45, "cover": 0.48, "air": ["3a6fae", "ccdae6"], "sun": "fff0dc", "ambient": "93acd0", "boulders": 22, "trees": 0}},
	"highland": {"name": "GREEN HIGHLANDS", "blurb": "Wide valleys and round mountains. The easiest one.",
		"floor": 165.0, "wall": 230.0, "peaks": 780.0, "ranges": 1.0, "sharp": 1.1, "spires": 0.30, "bridges": 0.0,
		"gullies": 1.0, "river": true, "lone": "lake", "lone_cell": 1800.0,
		"water": {"tone": "3f8f9c", "deep": "2a6a86", "glow": 0.0, "shine": 1.0},
		"scenery": {"boulder": 34, "fir": 230, "leaf": 110, "bush": 90}, "mix": ["8fa552", "97a468"], "plant": "6d9a45", "fir": "3f6f45",
		"busy": 0.65, "canyon": {"arch": 1.4, "hoodoos": 1.0, "garden": 1.0, "leaning": 0.4, "divide": 0.6, "ribs": 0.7, "giant_trees": 1.2, "viaduct": 0.9, "turbines": 0.9, "pylons": 0.45}, "open": {"monoliths": 1.2, "arch": 0.7, "ring": 0.5, "turbines": 0.8, "giant_trees": 0.6, "viaduct": 0.3},
		"top": "6b9a55", "bed": "c0b283", "peak": "e6ebe4", "rock": ["746a5b", "948870", "5c554c"], "zenith": "2b71bb", "horizon": "d2e7e8", "light": "fff0cf", "shade": "8199b5", "moon": "e4dccf",
		"real": {"surfaces": ["grass", "ground", "snow"], "stone": ["3e3a34", "8c8577"], "plain": ["2c3b16", "7f8c46"], "river": ["5d5240", "a99c80"], "summit": ["b4bec8", "fbfcff"],
			"layers": 0.35, "cover": 0.52, "air": ["3c74b4", "cddbe2"], "sun": "fff2da", "ambient": "8da4c0", "boulders": 26, "trees": 190}},
	"dusk": {"name": "VIOLET DUSK", "blurb": "Evening light, stone bridges and a forest of spires.",
		"floor": 115.0, "wall": 100.0, "peaks": 800.0, "ranges": 0.75, "sharp": 1.6, "spires": 0.85, "bridges": 0.50,
		"gullies": 0.6, "river": true, "lone": "tower", "lone_cell": 540.0,
		"water": {"tone": "8a6fc0", "deep": "5b4a9c", "glow": 0.0, "shine": 1.0},
		"scenery": {"boulder": 36, "crystal": 90, "umbrella": 130, "bush": 60}, "mix": ["5d6296", "b87286"], "plant": "b05a86",
		"busy": 0.8, "canyon": {"arch": 0.6, "garden": 1.4, "steps": 0.8, "ribs": 1.0, "shelf": 0.8, "keyhole": 0.8, "hoodoos": 0.6, "divide": 0.5, "crystals": 1.4, "floaters": 1, "ring_gate": 0.9}, "open": {"ring": 1.0, "shards": 0.6, "arch": 0.6, "monoliths": 0.5, "ring_gate": 0.6, "floaters": 0.7},
		"top": "7a578c", "bed": "e0967a", "peak": "f0b8a8", "rock": ["573d6e", "8a5680", "432f5a"], "zenith": "332763", "horizon": "f4a27c", "light": "ffc79a", "shade": "8a78b8", "moon": "f7cfae",
		"real": {"surfaces": ["ground", "sand", "ground"], "stone": ["362a38", "806474"], "plain": ["4a3846", "93788a"], "river": ["8a6058", "d8ae98"], "summit": ["6c5464", "c09cA4"],
			"layers": 0.7, "cover": 0.45, "air": ["3b3a72", "eba47c"], "sun": "ffb880", "ambient": "8478a8", "boulders": 34, "trees": 0}},
	"ash": {"name": "ASH RANGE", "blurb": "Black volcanic mountains above glowing river beds.",
		"floor": 105.0, "wall": 95.0, "peaks": 1000.0, "ranges": 0.90, "sharp": 1.7, "spires": 0.50, "bridges": 0.30,
		"gullies": 0.9, "river": true, "lone": "cone", "lone_cell": 2500.0,
		"water": {"tone": "ff8a2a", "deep": "f0480e", "glow": 1.0, "shine": 0.0},
		"scenery": {"boulder": 50, "stump": 110, "ember": 80}, "mix": ["85584a", "4a3a3c"], "plant": "5a4a40",
		"busy": 0.9, "canyon": {"shards": 1.4, "ribs": 1.0, "gate": 1.1, "leaning": 0.9, "keyhole": 0.9, "divide": 0.7, "shelf": 0.6, "steps": 0.5, "refinery": 0.9, "basalt": 1.2, "lava_spire": 1, "pylons": 0.45}, "open": {"shards": 1.2, "monoliths": 0.5, "arch": 0.5, "lava_spire": 0.8, "refinery": 0.4},
		"top": "6a6670", "bed": "f0783a", "peak": "a39aa0", "rock": ["4a464f", "67606a", "39353e"], "zenith": "3c4660", "horizon": "d9a48c", "light": "ffd9bd", "shade": "8a8294", "moon": "e0a890",
		"real": {"surfaces": ["ground", "crust", "ground"], "stone": ["181719", "565052"], "plain": ["242224", "5c5656"], "river": ["151112", "4a403e"], "summit": ["4a4648", "a49c98"],
			"layers": 0.4, "cover": 0.62, "air": ["4a5468", "b79a88"], "sun": "ffd2ac", "ambient": "848090", "boulders": 44, "trees": 0, "molten": "ff5210"}},
	# Not a planet at all: see Station, which has its own ground, obstacles and turrets.
	"station": {"name": "DEATH STAR", "blurb": "Endless trenches. The turrets shoot back.",
		"floor": 144.0, "wall": 20.0, "peaks": 170.0, "ranges": 0.0, "sharp": 1.0, "spires": 0.0, "bridges": 0.0,
		"gullies": 0.0, "river": false, "lone": "table", "lone_cell": 1500.0,
		"scenery": {}, "mix": ["8d949d", "565d67"], "plant": "000000",
		"busy": 0.92, "canyon": {"beams": 1.3, "portal": 0.9, "bulkhead": 1.2, "doors": 1.2, "pylons": 1.0, "baffles": 1.0, "pipes": 0.9, "conduit": 0.8, "tunnel": 1.1, "crane": 0.9, "lasers": 1.2, "fan": 1.1,
			"rings": 1.0, "pistons": 1.0, "reactor": 0.9, "spikes": 0.8, "cargo": 0.8, "tram": 0.8, "divider": 0.8, "catwalks": 0.9},
		"open": {"dish": 1.2, "shield_domes": 1.0, "gate": 1.0, "gun_tower": 1.2, "masts": 0.9, "hangar": 0.9, "landing_pad": 0.7, "turret_row": 0.8},
		"top": "8f969f", "bed": "5b626c", "peak": "a5acb4", "rock": ["7a818b", "878e97", "6c737d"], "zenith": "05070d", "horizon": "0b1019", "light": "fff3e2", "shade": "7d89a0", "moon": "9fb4c8",
		"real": {"surfaces": ["ground", "ground", "ground"], "stone": ["3a3e44", "8c929a"], "plain": ["5a5f66", "8d939b"], "river": ["3a3e44", "6d737b"], "summit": ["5a5f66", "9aa0a8"],
			"layers": 0.0, "cover": 0.0, "air": ["05070d", "0b1019"], "sun": "fff3e2", "ambient": "7d89a0", "boulders": 0, "trees": 0}},
	# Built on the same grid as the battle station: see Atlantis. `deep` lists what stands in the tunnel under the sea.
	"atlantis": {"name": "ATLANTIS", "blurb": "A city that is one great machine. The way dives under the sea.",
		"floor": 144.0, "wall": 20.0, "peaks": 170.0, "ranges": 0.0, "sharp": 1.0, "spires": 0.0, "bridges": 0.0,
		"gullies": 0.0, "river": false, "lone": "table", "lone_cell": 1500.0,
		"scenery": {}, "mix": ["e4dccb", "7cc9c6"], "plant": "6fae4e",
		"busy": 0.9, "canyon": {"gears": 1.3, "ring_gates": 1.1, "colonnade": 1.1, "pendulums": 1.2, "great_doors": 1.1, "colossus": 1.1, "hall": 1.0, "aqueduct": 1.0, "oracles": 1.3, "islands": 1.0,
			"bridges": 0.8, "obelisks": 0.9, "orrery": 1.0, "wheels": 1.0, "arches": 0.7, "fleet": 0.7, "sun_wheel": 1.0, "jaws": 1.0, "waves": 1.1},
		"deep": {"iris": 1.0, "tolling": 1.0, "sunlines": 1.0, "hoops": 0.8},
		"open": {"temple": 1.4, "great_dome": 1.2, "ziggurat": 1.0, "statue": 1.0, "sky_ring": 1.0, "lighthouse": 0.8, "crystals": 0.8},
		"water": {"tone": "4fd0c0", "deep": "1f9fa8", "glow": 0.0, "shine": 1.0},
		"top": "efe9dc", "bed": "c9f0ee", "peak": "ffffff", "rock": ["efe9dc", "e2d9c8", "f5f0e6"], "zenith": "2b86cf", "horizon": "d8f0ee", "light": "fff0cf", "shade": "8fb0cc", "moon": "f2e6cf",
		"real": {"surfaces": ["ground", "sand", "ground"], "stone": ["b8ae9c", "efe8da"], "plain": ["b9ae9b", "efe8da"], "river": ["a8dcdc", "e8fbfa"], "summit": ["d8d0c0", "ffffff"],
			"layers": 0.0, "cover": 0.42, "air": ["2f7cc0", "cfe6ea"], "sun": "fff0d4", "ambient": "9fbcd2", "boulders": 0, "trees": 0}},
	# Also on that grid: see Megacity. `open` is what stands on its squares.
	"megacity": {"name": "SUNSET MEGACITY", "blurb": "A city of tomorrow in the evening sun. Mind the buses, and the trains.",
		"floor": 144.0, "wall": 20.0, "peaks": 430.0, "ranges": 0.0, "sharp": 1.0, "spires": 0.0, "bridges": 0.0,
		"gullies": 0.0, "river": false, "lone": "table", "lone_cell": 1500.0,
		"scenery": {}, "mix": ["d9b083", "8f7f8a"], "plant": "3f6f55",
		"busy": 0.80, "canyon": {"sunburst": 1.0, "clock": 1.1, "hoops": 1.0, "rotary": 1.0, "blades": 1.2, "skyways": 1.0, "airships": 1.1, "wheel": 1.0, "cranes": 1.1, "robot": 1.1, "rockets": 1.1, "atoms": 1.0,
			"lifts": 0.9, "saucers": 1.0, "galleria": 0.9, "wreckers": 1.0, "screens": 1.0, "revolver": 1.0, "expresses": 1.3},
		"open": {"needle": 1.0, "rocketport": 1.0, "globe": 1.0, "biodome": 0.8, "carport": 0.8, "carousel": 1.0, "cocktail": 0.8, "stadium": 1.0},
		"top": "d9b083", "bed": "8f7f8a", "peak": "f2e2c0", "rock": ["8f8375", "5d6b78", "a07a5e"], "zenith": "7f8fce", "horizon": "ffd2a0", "light": "ffcf8e", "shade": "b09cc0", "moon": "f4e6c8",
		"real": {"surfaces": ["ground", "ground", "ground"], "stone": ["3a3e44", "8c929a"], "plain": ["5a5f66", "8d939b"], "river": ["3a3e44", "6d737b"], "summit": ["5a5f66", "9aa0a8"],
			"layers": 0.0, "cover": 0.4, "air": ["5a86c0", "fbd9ae"], "sun": "ffd298", "ambient": "a898ba", "boulders": 0, "trees": 0}},
	# River valleys that open into a shallow sea: see Cretaceous. `sea` and `sea_open` list what is out there.
	"cretaceous": {"name": "CRETACEOUS", "blurb": "Giants, jaws and jungle. Something is coming down from the sky.",
		"floor": 150.0, "wall": 150.0, "peaks": 720.0, "ranges": 0.62, "sharp": 1.3, "spires": 0.4, "bridges": 0.0,
		"gullies": 1.0, "river": true, "lone": "cone", "lone_cell": 2300.0,
		"water": {"tone": "46b09c", "deep": "1c7a80", "glow": 0.0, "shine": 0.9},
		"scenery": {"boulder": 22, "araucaria": 90, "tree_fern": 380, "cycad": 150, "fern": 240}, "mix": ["a8a84a", "a3ad58"], "plant": "6fab45",
		"busy": 0.96, "canyon": {"herd": 2.6, "sauropods": 1.0, "titan": 1.0, "rex": 1.3, "redwoods": 1.2, "boneyard": 1.0, "geysers": 0.9, "stampede": 0.8, "divide": 0.4},
		"gorge": {"vines": 1.7, "ledges": 1.5, "fallen_giant": 1.1, "root_gate": 1.1, "veil": 1.3, "boneyard": 1.5, "arch": 0.6, "flock": 0.7},
		"wood": {"hollow_giant": 1.6, "windfall": 1.5, "canopy": 1.5, "boneyard": 1.2, "rex": 1.4, "fallen_giant": 0.8, "root_gate": 0.8, "flock": 0.4},
		"open": {"sauropods": 1.4, "stampede": 1.2, "redwoods": 1.2, "geysers": 0.8, "boneyard": 0.7, "flock": 0.8, "monoliths": 0.4},
		"sea": {"mosasaurs": 1.6, "long_necks": 1.3, "turtles": 0.7, "arch": 1.0, "flock": 0.9, "sea_stacks": 1.0},
		"sea_open": {"mosasaurs": 0.8, "long_necks": 0.8, "turtles": 0.8, "arch": 0.6, "sea_stacks": 1.0},
		"top": "7fa84a", "bed": "7bab4c", "peak": "a9a67e", "rock": ["a58a66", "c0a67c", "8c8a5c"], "zenith": "3a86b4", "horizon": "f2deb2", "light": "ffe6b4", "shade": "9db0b8", "moon": "f0dfc4",
		"real": {"surfaces": ["grass", "ground", "ground"], "stone": ["40362a", "98876c"], "plain": ["2c3b14", "7f9440"], "river": ["2f3a16", "8a9450"], "summit": ["4a5230", "a3a474"],
			"layers": 0.7, "moss": 0.6, "cover": 0.46, "air": ["3f7fae", "e3d8b8"], "sun": "ffeac8", "ambient": "94a2a8", "boulders": 22, "trees": 0}},
	# A moon full of machines: see Mine. `canyon` is where they dig, `gorge` where it is still wild and `shaft` before a tunnel.
	"jademoon": {"name": "JADE MOON", "blurb": "Fly between the drills. They dug too deep, and it is hungry.",
		"floor": 92.0, "wall": 84.0, "peaks": 560.0, "ranges": 0.50, "sharp": 1.2, "spires": 0.35, "bridges": 0.12,
		"gullies": 0.7, "river": true, "lone": "table", "lone_cell": 1500.0,
		"water": {"tone": "7dffb0", "deep": "14d47a", "glow": 0.55, "shine": 0.6},
		"scenery": {"boulder": 50, "ore": 70, "pitlamp": 26}, "mix": ["a2d3b4", "8bbca2"], "plant": "4f9c78",
		"busy": 0.86, "apart": 440.0, "canyon": {"drill": 2.0, "digger": 1.5, "excavator": 1.2, "blast": 1.4, "ore_train": 1.3, "conveyors": 1.3, "smelter": 1.2, "rams": 1.1, "haulers": 0.9, "gantry": 1.0, "maw": 0.75},
		"gorge": {"geode": 1.5, "arch": 1.0, "ribs": 0.6, "keyhole": 0.7, "hoodoos": 0.5, "gate": 0.5, "ore_train": 0.8, "maw": 0.8},
		"shaft": {"drill": 1.0},
		"open": {"excavator": 1.3, "silos": 1.2, "geode": 0.7, "refinery": 0.6, "drill": 1.2, "ring": 0.4},
		"top": "bfe3cb", "bed": "a3cdb4", "peak": "eefaf0", "rock": ["86b5a0", "a2cbb4", "739f8d"], "zenith": "1b4c66", "horizon": "c0ead6", "light": "fff4dc", "shade": "86aab4", "moon": "f0b483", "moon_size": 2900.0,
		"real": {"surfaces": ["ground", "sand", "ground"], "stone": ["48695d", "a6cfba"], "plain": ["6b987f", "bde4cd"], "river": ["52786a", "a8d6be"], "summit": ["94c4aa", "e6fff0"],
			"layers": 0.6, "cover": 0.30, "air": ["2a6480", "bfe4d2"], "sun": "fff0d8", "ambient": "b2d2d0", "boulders": 34, "trees": 0}},
	# Snow, toys and beasts: see NorthPole. `canyon` is where the elves work, `gorge` where it is wild and `hall` inside the workshop.
	"northpole": {"name": "NORTH POLE", "blurb": "Straight through Santa's workshop. Mind the falling presents.",
		"floor": 98.0, "wall": 92.0, "peaks": 620.0, "ranges": 0.55, "sharp": 1.1, "spires": 0.0, "bridges": 0.0,
		"gullies": 0.6, "river": true, "lone": "lake", "lone_cell": 2000.0, "dunes": 16.0,
		"water": {"tone": "b4e4f4", "deep": "5aa6cc", "glow": 0.0, "shine": 0.55},
		"scenery": {"boulder": 10, "fir": 150, "little_cane": 18, "gift": 16, "lantern": 11}, "mix": ["bccbe6", "cad9ee"], "plant": "4f8a68", "fir": "2f6f52", "snowy": true, "aurora": 1.0, "snowfall": true,
		"busy": 0.97, "apart": 420.0, "canyon": {"train": 1.6, "cannons": 1.5, "canes": 1.4, "candy_arches": 1.0, "wreaths": 1.2, "baubles": 1.3, "nutcrackers": 1.1, "bulbs": 1.0, "bear": 0.5},
		"gorge": {"bear": 1.9, "walruses": 1.9, "canes": 0.8, "baubles": 0.9, "ice_gate": 0.8, "cannons": 0.6, "divide": 0.4},
		"hall": {"presses": 1.2, "cranes": 1.2, "hoops": 1.0},
		"open": {"great_tree": 1.4, "gingerbread": 1.4, "snowmen": 1.0},
		"top": "cdd9ee", "bed": "bccfe8", "peak": "e8eefa", "rock": ["a4aac0", "c0c6d8", "9298b4"], "zenith": "28408c", "horizon": "f6cfd2", "light": "ffe4c8", "shade": "a6b0d2", "moon": "fff2dc",
		"real": {"surfaces": ["snow", "ice", "snow"], "stone": ["3e465c", "98a2bc"], "plain": ["b9c6de", "f6f8ff"], "river": ["8fb4cc", "dcecf6"], "summit": ["c4d0e6", "ffffff"],
			"layers": 0.35, "cover": 0.26, "air": ["2c4690", "f0c8cc"], "sun": "ffe2c4", "ambient": "98a8d8", "boulders": 12, "trees": 0}},
}


static func knows(map: String) -> bool:
	return map == RANDOM or map in IDS


static func resolve(map: String) -> String:
	return map if map in IDS else IDS.pick_random()


static func title(map: String) -> String:
	return ALL[map].name if ALL.has(map) else "RANDOM"


static func picture(map: String, real := false) -> Texture2D:
	return load("res://art/planets/%s%s.png" % ["real_" if real else "", map if ALL.has(map) else "random"])
