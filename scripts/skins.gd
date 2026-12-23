class_name Skins
extends RefCounted
## Paint jobs. Each ship has its own set; the first is what it comes with.
##
## `pattern` covers the main hull using the colours in `mix`:
##   camo, stripes, shards, fade (nose to tail), belly (dark back, pale underside)

const BY_SHIP := {
	"skua": [
		{"id": "arctic", "name": "ARCTIC"},
		{"id": "night", "name": "NIGHT HUNTER", "hull": Color("46587f"), "shade": Color("2f3b5c"), "accent": Color("27d3ea"), "glass": Color("0e6478")},
		{"id": "wasp", "name": "WASP", "hull": Color("ffc21f"), "shade": Color("2a2830"), "accent": Color("26242c"), "glass": Color("3a2a10"),
			"pattern": "stripes", "mix": [Color("ffc21f"), Color("26242c")], "width": 2.6},
		{"id": "glacier", "name": "GLACIER", "shade": Color("4f8fc0"), "accent": Color("f4fbff"), "glass": Color("123a66"),
			"pattern": "shards", "mix": [Color("8fd0ee"), Color("5fa9d8"), Color("c9ecfa"), Color("3d82b8")]},
		{"id": "ember", "name": "EMBER", "shade": Color("33262b"), "accent": Color("ffb52e"), "glass": Color("5a1a10"), "fire": Color("ff9a3d"),
			"pattern": "fade", "mix": [Color("ff6a1f"), Color("b02a25"), Color("2c2128")]},
		{"id": "neon", "name": "NEON", "hull": Color("7446c0"), "shade": Color("4a2c86"), "accent": Color("ff3da5"), "glass": Color("12a08e"), "fire": Color("ff6ac8")},
	],
	"kestrel": [
		{"id": "arctic", "name": "ARCTIC"},
		{"id": "desert", "name": "DESERT", "shade": Color("8d7556"), "accent": Color("1fa39a"), "glass": Color("20404a"),
			"pattern": "camo", "mix": [Color("d9bd8a"), Color("b08d5c"), Color("8a6a45")]},
		{"id": "jungle", "name": "JUNGLE", "shade": Color("3d4a34"), "accent": Color("ff8a2b"), "glass": Color("3a2c12"),
			"pattern": "camo", "mix": [Color("9ab565"), Color("668a4a"), Color("42593f")]},
		{"id": "tiger", "name": "TIGER", "shade": Color("2b2628"), "accent": Color("fff3dc"), "glass": Color("1c3b2a"),
			"pattern": "stripes", "mix": [Color("ff8420"), Color("27211f")], "width": 1.9},
		{"id": "aurora", "name": "AURORA", "shade": Color("2c3a6b"), "accent": Color("d8fff0"), "glass": Color("123052"), "fire": Color("7dffc8"),
			"pattern": "fade", "mix": [Color("45e8ba"), Color("46a5e6"), Color("9a5ae0")]},
		{"id": "ace", "name": "RED BARON", "hull": Color("c4202e"), "shade": Color("7d1a26"), "accent": Color("f6f1e6"), "glass": Color("1c1a22")},
	],
	"condor": [
		{"id": "arctic", "name": "ARCTIC"},
		{"id": "gunmetal", "name": "GUNMETAL", "hull": Color("98a3b0"), "shade": Color("626c7a"), "accent": Color("ffd02e"), "glass": Color("5c4510")},
		{"id": "tundra", "name": "TUNDRA", "shade": Color("6f8296"), "accent": Color("2f6fd0"), "glass": Color("10294a"),
			"pattern": "camo", "mix": [Color("eef4f8"), Color("aebccb"), Color("6d8095")]},
		{"id": "magma", "name": "MAGMA", "shade": Color("2a2024"), "accent": Color("ff5a1f"), "glass": Color("6a2408"), "fire": Color("ff8a3a"),
			"pattern": "shards", "mix": [Color("2b2226"), Color("3a2a2c"), Color("231c20"), Color("2b2226"), Color("c23c16")]},
		{"id": "royal", "name": "ROYAL", "hull": Color("3f63d0"), "shade": Color("2c4592"), "accent": Color("ffc84a"), "glass": Color("5a3a0c")},
		{"id": "orca", "name": "ORCA", "shade": Color("20242e"), "accent": Color("f4fafc"), "glass": Color("0c4a5a"),
			"pattern": "belly", "mix": [Color("343b4c"), Color("f2f6f8")]},
	],
}
## The AI's paint, not offered to players.
const RIVAL := {"id": "rival", "name": "RIVAL", "accent": Color(0.90, 0.16, 0.24)}


static func find(ship: String, id: String) -> Dictionary:
	for skin: Dictionary in BY_SHIP[ship]:
		if skin.id == id:
			return skin
	return BY_SHIP[ship][0]


static func step(ship: String, id: String, way: int) -> String:
	var all: Array = BY_SHIP[ship]
	return all[posmod(all.find(find(ship, id)) + way, all.size())].id


## Three colours that stand for the skin in a menu.
static func swatch(skin: Dictionary) -> Array[Color]:
	var mix: Array = skin.get("mix", [skin.get("hull", ShipModel.HULL)])
	return [mix[0], mix[1] if mix.size() > 1 else skin.get("shade", ShipModel.SHADE), skin.get("accent", ShipModel.ORANGE)]


## Prepares a mesh builder to paint a ship in this skin.
static func dress(kit: MeshKit, skin: Dictionary, length: float) -> void:
	var swap := {
		ShipModel.HULL: skin.get("hull", ShipModel.HULL), ShipModel.SHADE: skin.get("shade", ShipModel.SHADE),
		ShipModel.GLASS: skin.get("glass", ShipModel.GLASS), ShipModel.FIRE: skin.get("fire", ShipModel.FIRE),
		ShipModel.ORANGE: skin.get("accent", ShipModel.ORANGE),
	}
	var pattern: String = skin.get("pattern", "")
	var mix: Array = skin.get("mix", [])
	var noise := FastNoiseLite.new()
	noise.seed = hash(skin.id) % 1000
	noise.frequency = 0.16
	noise.fractal_octaves = 2
	if pattern != "": # small faces, so that the pattern has something to colour
		kit.fine_color = ShipModel.HULL
		kit.fine_edge = length * 0.075
	kit.painter = func(color: Color, at: Vector3, normal: Vector3) -> Color:
		if color != ShipModel.HULL or pattern == "":
			return swap.get(color, color)
		var p := Vector3(absf(at.x), at.y, at.z) # the same on both sides
		match pattern:
			"camo":
				var n := noise.get_noise_3dv(p * 1.3)
				return mix[0] if n > 0.08 else mix[1] if n > -0.12 else mix[2]
			"stripes":
				var bend := noise.get_noise_3dv(p) * 1.6 + p.x * 0.35
				return mix[0] if fposmod((p.z + bend) / float(skin.width), 1.0) < 0.62 else mix[1]
			"shards":
				return mix[absi(hash(Vector3i((p * 40.0).round()))) % mix.size()]
			"fade":
				var t := clampf(p.z / length + 0.5 + noise.get_noise_3dv(p * 3.0) * 0.12, 0.0, 1.0) * (mix.size() - 1)
				var i := mini(int(t), mix.size() - 2)
				return (mix[i] as Color).lerp(mix[i + 1], roundf((t - i) * 4.0) / 4.0)
			"belly":
				return mix[1] if normal.y + noise.get_noise_3dv(p * 2.0) * 0.5 < -0.12 else mix[0]
		return color
