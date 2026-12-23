class_name Planets
extends RefCounted
## The planets for low flying: how the land is shaped, and its colours.

const RANDOM := "random planet"
const IDS: Array[String] = ["mesa", "frost", "highland", "dusk", "ash"]
## Shape: `floor` is half a canyon's width and `wall` the width of its slope, in
## metres; `peaks` how high mountains rise above the plain; `ranges` how much of the
## land they cover, 0 to 1; `sharp` 1 for rounded and more for pointed mountains;
## `spires` and `bridges` how often they stand in the way, 0 to 1.
const ALL := {
	"mesa": {"name": "RED MESA", "blurb": "Deep canyons under lone table mountains.",
		"floor": 110.0, "wall": 105.0, "peaks": 620.0, "ranges": 0.60, "sharp": 1.5, "spires": 0.50, "bridges": 0.36,
		"top": "cf8450", "bed": "e3ae70", "peak": "e9b98a", "rock": ["a34b30", "c76b40", "86402f"], "zenith": "2f66a8", "horizon": "f0cba4", "light": "ffe2bd", "shade": "8d8fb4", "moon": "e8d3c0"},
	"frost": {"name": "FROST PEAKS", "blurb": "Sharp, snowy ranges with frozen rivers between them.",
		"floor": 115.0, "wall": 130.0, "peaks": 1150.0, "ranges": 0.95, "sharp": 1.9, "spires": 0.35, "bridges": 0.18,
		"top": "c3d6e4", "bed": "86b6cd", "peak": "ffffff", "rock": ["5c718a", "8199ae", "4a5d75"], "zenith": "2358a4", "horizon": "c9e1f0", "light": "fff1dc", "shade": "7f9cc8", "moon": "f0e4d8"},
	"highland": {"name": "GREEN HIGHLANDS", "blurb": "Wide valleys and round mountains. The easiest one.",
		"floor": 165.0, "wall": 230.0, "peaks": 780.0, "ranges": 1.0, "sharp": 1.1, "spires": 0.30, "bridges": 0.0,
		"top": "6b9a55", "bed": "c0b283", "peak": "e6ebe4", "rock": ["746a5b", "948870", "5c554c"], "zenith": "2b71bb", "horizon": "d2e7e8", "light": "fff0cf", "shade": "8199b5", "moon": "e4dccf"},
	"dusk": {"name": "VIOLET DUSK", "blurb": "Evening light, stone bridges and a forest of spires.",
		"floor": 115.0, "wall": 100.0, "peaks": 800.0, "ranges": 0.75, "sharp": 1.6, "spires": 0.85, "bridges": 0.50,
		"top": "7a578c", "bed": "e0967a", "peak": "f0b8a8", "rock": ["573d6e", "8a5680", "432f5a"], "zenith": "332763", "horizon": "f4a27c", "light": "ffc79a", "shade": "8a78b8", "moon": "f7cfae"},
	"ash": {"name": "ASH RANGE", "blurb": "Black volcanic mountains above glowing river beds.",
		"floor": 105.0, "wall": 95.0, "peaks": 1000.0, "ranges": 0.90, "sharp": 1.7, "spires": 0.50, "bridges": 0.30,
		"top": "6a6670", "bed": "f0783a", "peak": "a39aa0", "rock": ["4a464f", "67606a", "39353e"], "zenith": "3c4660", "horizon": "d9a48c", "light": "ffd9bd", "shade": "8a8294", "moon": "e0a890"},
}


static func knows(map: String) -> bool:
	return map == RANDOM or map in IDS


static func resolve(map: String) -> String:
	return map if map in IDS else IDS.pick_random()


static func title(map: String) -> String:
	return ALL[map].name if ALL.has(map) else "RANDOM"


static func picture(map: String) -> Texture2D:
	return load("res://art/planets/%s.png" % (map if ALL.has(map) else "random"))
