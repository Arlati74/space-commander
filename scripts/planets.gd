class_name Planets
extends RefCounted
## The planets for low flying: how the land is shaped, and its colours. `real` is for
## the realistic style: textures for plain, river bed and summits, and [dark, light] colours.

const RANDOM := "random planet"
const IDS: Array[String] = ["mesa", "frost", "highland", "dusk", "ash"]
## Shape: `floor` is half a canyon's width and `wall` the width of its slope, in
## metres; `peaks` how high mountains rise above the plain; `ranges` how much of the
## land they cover, 0 to 1; `sharp` 1 for rounded and more for pointed mountains;
## `spires` and `bridges` how often they stand in the way, 0 to 1.
## `busy` is how many stretches of canyon hold something from Features, 0 to 1, and
## `canyon` and `open` (the plains) which kinds, with weights.
const ALL := {
	"mesa": {"name": "RED MESA", "blurb": "Deep canyons under lone table mountains.",
		"floor": 110.0, "wall": 105.0, "peaks": 620.0, "ranges": 0.60, "sharp": 1.5, "spires": 0.50, "bridges": 0.36,
		"busy": 0.75, "canyon": {"arch": 1.6, "keyhole": 1.3, "hoodoos": 1.4, "leaning": 0.7, "shelf": 0.7, "garden": 0.6, "gate": 0.5, "steps": 0.4}, "open": {"arch": 1.0, "hoodoos": 1.0, "monoliths": 0.6, "ring": 0.4},
		"top": "cf8450", "bed": "e3ae70", "peak": "e9b98a", "rock": ["a34b30", "c76b40", "86402f"], "zenith": "2f66a8", "horizon": "f0cba4", "light": "ffe2bd", "shade": "8d8fb4", "moon": "e8d3c0",
		"real": {"surfaces": ["ground", "sand", "ground"], "stone": ["6e3a26", "c08a63"], "plain": ["75492f", "bb8a60"], "river": ["a87448", "dcb688"], "summit": ["8a5c40", "d0a47c"],
			"layers": 1.0, "cover": 0.30, "air": ["38659a", "dcc3a6"], "sun": "ffe3c0", "ambient": "8f9ab4", "boulders": 40, "trees": 0}},
	"frost": {"name": "FROST PEAKS", "blurb": "Sharp, snowy ranges with frozen rivers between them.",
		"floor": 115.0, "wall": 130.0, "peaks": 1150.0, "ranges": 0.95, "sharp": 1.9, "spires": 0.35, "bridges": 0.18,
		"busy": 0.75, "canyon": {"shards": 1.8, "divide": 1.2, "gate": 1.1, "ribs": 0.8, "arch": 0.6, "leaning": 0.5, "keyhole": 0.5}, "open": {"shards": 1.0, "ring": 0.8, "monoliths": 0.4},
		"top": "c3d6e4", "bed": "86b6cd", "peak": "ffffff", "rock": ["5c718a", "8199ae", "4a5d75"], "zenith": "2358a4", "horizon": "c9e1f0", "light": "fff1dc", "shade": "7f9cc8", "moon": "f0e4d8",
		"real": {"surfaces": ["snow", "ice", "snow"], "stone": ["2c3138", "7f868e"], "plain": ["aebccc", "f2f6fc"], "river": ["1f4a5c", "c4dfe8"], "summit": ["bccadb", "ffffff"],
			"layers": 0.45, "cover": 0.48, "air": ["3a6fae", "ccdae6"], "sun": "fff0dc", "ambient": "93acd0", "boulders": 22, "trees": 0}},
	"highland": {"name": "GREEN HIGHLANDS", "blurb": "Wide valleys and round mountains. The easiest one.",
		"floor": 165.0, "wall": 230.0, "peaks": 780.0, "ranges": 1.0, "sharp": 1.1, "spires": 0.30, "bridges": 0.0,
		"busy": 0.65, "canyon": {"arch": 1.4, "hoodoos": 1.0, "garden": 1.0, "leaning": 0.4, "divide": 0.6, "ribs": 0.7}, "open": {"monoliths": 1.2, "arch": 0.7, "ring": 0.5},
		"top": "6b9a55", "bed": "c0b283", "peak": "e6ebe4", "rock": ["746a5b", "948870", "5c554c"], "zenith": "2b71bb", "horizon": "d2e7e8", "light": "fff0cf", "shade": "8199b5", "moon": "e4dccf",
		"real": {"surfaces": ["grass", "ground", "snow"], "stone": ["3e3a34", "8c8577"], "plain": ["2c3b16", "7f8c46"], "river": ["5d5240", "a99c80"], "summit": ["b4bec8", "fbfcff"],
			"layers": 0.35, "cover": 0.52, "air": ["3c74b4", "cddbe2"], "sun": "fff2da", "ambient": "8da4c0", "boulders": 26, "trees": 190}},
	"dusk": {"name": "VIOLET DUSK", "blurb": "Evening light, stone bridges and a forest of spires.",
		"floor": 115.0, "wall": 100.0, "peaks": 800.0, "ranges": 0.75, "sharp": 1.6, "spires": 0.85, "bridges": 0.50,
		"busy": 0.8, "canyon": {"garden": 1.4, "steps": 1.5, "ribs": 1.0, "shelf": 0.8, "keyhole": 0.8, "hoodoos": 0.6, "arch": 0.6, "divide": 0.5}, "open": {"ring": 1.0, "shards": 0.6, "arch": 0.6, "monoliths": 0.5},
		"top": "7a578c", "bed": "e0967a", "peak": "f0b8a8", "rock": ["573d6e", "8a5680", "432f5a"], "zenith": "332763", "horizon": "f4a27c", "light": "ffc79a", "shade": "8a78b8", "moon": "f7cfae",
		"real": {"surfaces": ["ground", "sand", "ground"], "stone": ["362a38", "806474"], "plain": ["4a3846", "93788a"], "river": ["8a6058", "d8ae98"], "summit": ["6c5464", "c09cA4"],
			"layers": 0.7, "cover": 0.45, "air": ["3b3a72", "eba47c"], "sun": "ffb880", "ambient": "8478a8", "boulders": 34, "trees": 0}},
	"ash": {"name": "ASH RANGE", "blurb": "Black volcanic mountains above glowing river beds.",
		"floor": 105.0, "wall": 95.0, "peaks": 1000.0, "ranges": 0.90, "sharp": 1.7, "spires": 0.50, "bridges": 0.30,
		"busy": 0.9, "canyon": {"shards": 1.4, "ribs": 1.0, "gate": 1.1, "leaning": 0.9, "keyhole": 0.9, "divide": 0.7, "shelf": 0.6, "steps": 0.5}, "open": {"shards": 1.2, "monoliths": 0.5, "arch": 0.5},
		"top": "6a6670", "bed": "f0783a", "peak": "a39aa0", "rock": ["4a464f", "67606a", "39353e"], "zenith": "3c4660", "horizon": "d9a48c", "light": "ffd9bd", "shade": "8a8294", "moon": "e0a890",
		"real": {"surfaces": ["ground", "crust", "ground"], "stone": ["181719", "565052"], "plain": ["242224", "5c5656"], "river": ["151112", "4a403e"], "summit": ["4a4648", "a49c98"],
			"layers": 0.4, "cover": 0.62, "air": ["4a5468", "b79a88"], "sun": "ffd2ac", "ambient": "848090", "boulders": 44, "trees": 0, "molten": "ff5210"}},
}


static func knows(map: String) -> bool:
	return map == RANDOM or map in IDS


static func resolve(map: String) -> String:
	return map if map in IDS else IDS.pick_random()


static func title(map: String) -> String:
	return ALL[map].name if ALL.has(map) else "RANDOM"


static func picture(map: String, real := false) -> Texture2D:
	return load("res://art/planets/%s%s.png" % ["real_" if real else "", map if ALL.has(map) else "random"])
