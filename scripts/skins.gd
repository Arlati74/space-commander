class_name Skins
extends RefCounted
## Decals: the designs a ship can be painted with. Each ship has its own set; the first
## is what it comes with. Players choose a decal and then its three colours, see `look`.
##
## Here are the colours each was drawn in; `Liveries` draws the shapes on top.
##   swatch: the three colours the player can change; all others follow them, see Paint
##   hull, shade, accent, glass, fire: the main colours
##   band (rings on body and engines), strip, tip, spine, trim: details, else accent or shade
##   covered: details that are painted like the hull, shapes included
##   finish: how the paint shines, see FINISHES
##   number: colours of the player's number and of its edge

## No shapes at all, only the three colours on the parts of the ship.
const PLAIN := {"id": "plain", "name": "PLAIN", "hull": Color("dfe7ee"), "shade": Color("4b5d78"), "accent": Color("ff781f"),
	"finish": "gloss", "number": [Color("23365c"), Color("f4f7fa")], "swatch": [Color("dfe7ee"), Color("4b5d78"), Color("ff781f")]}
const BY_SHIP := {
	"skua": [
		{"id": "arctic", "name": "STRIPES", "number": [Color("1d2b4a"), Color("f4f8fb")], "swatch": [Color("e6f0f7"), Color("23365c"), Color("ff781f")]},
		{"id": "night", "name": "STEALTH", "hull": Color("4f639c"), "shade": Color("3a4a78"), "accent": Color("27d3ea"), "glass": Color("0e6478"),
			"covered": ["band", "tip"], "finish": "matte", "number": [Color("27d3ea"), Color("1c2540")], "swatch": [Color("4f639c"), Color("334273"), Color("27d3ea")]},
		{"id": "wasp", "name": "WASP", "hull": Color("ffc21f"), "shade": Color("33303a"), "accent": Color("2b2930"), "glass": Color("3a2a10"),
			"covered": ["band", "tip"], "finish": "gloss", "number": [Color("2b2930"), Color("fff2c8")], "swatch": [Color("ffc21f"), Color("2b2930"), Color("ff8a1a")]},
		{"id": "glacier", "name": "CRYSTAL", "hull": Color("c9ecfa"), "shade": Color("4f8fc0"), "accent": Color("f4fbff"), "glass": Color("123a66"),
			"covered": ["band", "tip", "spine"], "finish": "pearl", "sheen": Color("8fd8ff"), "number": [Color("f7fdff"), Color("315a86")], "swatch": [Color("e4f7ff"), Color("8fd0ee"), Color("3d82b8")]},
		{"id": "ember", "name": "FLAMES", "hull": Color("33272e"), "shade": Color("2b2127"), "accent": Color("ffb52e"), "glass": Color("5a1a10"), "fire": Color("ff9a3d"),
			"covered": ["band", "tip"], "finish": "gloss", "number": [Color("ffe08a"), Color("7a1d16")], "swatch": [Color("33272e"), Color("e8401f"), Color("ffc23a")]},
		{"id": "neon", "name": "NEON", "hull": Color("4a2f92"), "shade": Color("34206c"), "accent": Color("ff3da5"), "glass": Color("12a08e"), "fire": Color("ff6ac8"),
			"covered": ["band", "tip"], "finish": "pearl", "sheen": Color("ff4fc0"), "number": [Color("5ff4ff"), Color("28164f")], "swatch": [Color("4a2f92"), Color("ff3da5"), Color("38e0f0")]},
		{"id": "koi", "name": "KOI", "hull": Color("f8f4ec"), "shade": Color("d8d2c8"), "accent": Color("f2561d"), "glass": Color("20242e"),
			"covered": ["band", "tip", "spine"], "finish": "pearl", "sheen": Color("ffd9a8"), "number": [Color("26242c"), Color("f8f4ec")], "swatch": [Color("f8f4ec"), Color("f2561d"), Color("2a2830")]},
		{"id": "checkmate", "name": "CHECKERS", "hull": Color("f3f5f6"), "shade": Color("3a3f4a"), "accent": Color("d9202e"), "glass": Color("16181f"),
			"covered": ["band", "tip"], "finish": "gloss", "number": [Color("d9202e"), Color("ffffff")], "swatch": [Color("f3f5f6"), Color("25272e"), Color("d9202e")]},
		PLAIN,
	],
	"kestrel": [
		{"id": "arctic", "name": "STRIPES", "number": [Color("1d2b4a"), Color("f4f8fb")], "swatch": [Color("e6f0f7"), Color("23365c"), Color("ff781f")]},
		{"id": "desert", "name": "CAMO", "hull": Color("dcc190"), "shade": Color("a08660"), "accent": Color("1fa39a"), "glass": Color("20404a"),
			"covered": ["spine", "trim", "strip"], "finish": "matte", "number": [Color("f6ead0"), Color("5a4430")], "swatch": [Color("dcc190"), Color("a87f50"), Color("6e5238")]},
		{"id": "jungle", "name": "CAMO JAWS", "hull": Color("8fae5c"), "shade": Color("4d5d3e"), "accent": Color("ff8a2b"), "glass": Color("3a2c12"),
			"covered": ["spine", "trim", "strip", "band"], "finish": "matte", "number": [Color("fbf3d4"), Color("26331f")], "swatch": [Color("8fae5c"), Color("55773f"), Color("2f4230")]},
		{"id": "tiger", "name": "TIGER", "hull": Color("ff8a24"), "shade": Color("2f292a"), "accent": Color("fff3dc"), "glass": Color("1c3b2a"),
			"covered": ["band", "strip", "spine"], "finish": "gloss", "number": [Color("fff3dc"), Color("27211f")], "swatch": [Color("ff8a24"), Color("27211f"), Color("fff0d6")]},
		{"id": "aurora", "name": "AURORA", "hull": Color("27356e"), "shade": Color("232c56"), "accent": Color("7dffd8"), "glass": Color("123052"), "fire": Color("7dffc8"),
			"covered": ["band", "strip", "tip", "spine", "trim"], "finish": "pearl", "sheen": Color("62ffc8"), "number": [Color("eafff8"), Color("202650")], "swatch": [Color("27356e"), Color("45e8ba"), Color("a45cf0")]},
		{"id": "ace", "name": "SUNBURST", "hull": Color("c8202e"), "shade": Color("8a1a26"), "accent": Color("f6f1e6"), "glass": Color("1c1a22"),
			"covered": ["band", "strip", "tip", "spine"], "finish": "gloss", "number": [Color("f6f1e6"), Color("2a1a1e")], "swatch": [Color("c8202e"), Color("f6f1e6"), Color("2a2226")]},
		{"id": "shark", "name": "SHARK", "hull": Color("5f7f9c"), "shade": Color("48637e"), "accent": Color("e8eef2"), "glass": Color("16212c"),
			"covered": ["band", "strip", "tip", "spine", "trim"], "finish": "satin", "number": [Color("ffffff"), Color("2a3d50")], "swatch": [Color("5f7f9c"), Color("e8eef2"), Color("d3202c")]},
		{"id": "raptor", "name": "FEATHERS", "hull": Color("b9793f"), "shade": Color("7a5236"), "accent": Color("f2b53a"), "glass": Color("33230e"),
			"covered": ["band", "strip", "tip", "spine", "trim"], "finish": "satin", "number": [Color("fbeecb"), Color("3e281c")], "swatch": [Color("b9793f"), Color("f3e3c2"), Color("4a3024")]},
		PLAIN,
	],
	"condor": [
		{"id": "arctic", "name": "STRIPES", "number": [Color("1d2b4a"), Color("f4f8fb")], "swatch": [Color("e6f0f7"), Color("23365c"), Color("ff781f")]},
		{"id": "gunmetal", "name": "HAZARD", "hull": Color("98a3b0"), "shade": Color("626c7a"), "accent": Color("ffd02e"), "glass": Color("5c4510"),
			"covered": ["tip", "band"], "finish": "metal", "number": [Color("ffd02e"), Color("2c3038")], "swatch": [Color("98a3b0"), Color("2c3038"), Color("ffd02e")]},
		{"id": "tundra", "name": "CAMO", "hull": Color("eef4f8"), "shade": Color("8496a8"), "accent": Color("2f6fd0"), "glass": Color("10294a"),
			"covered": ["spine", "strip", "trim", "tip"], "finish": "matte", "number": [Color("2f6fd0"), Color("f2f6f9")], "swatch": [Color("eef4f8"), Color("a9b8c8"), Color("5f7388")]},
		{"id": "magma", "name": "LAVA", "hull": Color("33282d"), "shade": Color("2a2024"), "accent": Color("ff5a1f"), "glass": Color("6a2408"), "fire": Color("ff8a3a"),
			"covered": ["spine", "strip", "tip", "band"], "finish": "matte", "number": [Color("ffb060"), Color("2a1a1a")], "swatch": [Color("33282d"), Color("ff5a1f"), Color("ffb03a")]},
		{"id": "royal", "name": "ROYAL", "hull": Color("2f51c0"), "shade": Color("243f8e"), "accent": Color("ffc84a"), "glass": Color("5a3a0c"),
			"covered": ["band", "tip", "strip", "spine"], "finish": "gloss", "number": [Color("ffd873"), Color("24305f")], "swatch": [Color("2f51c0"), Color("ffc84a"), Color("f6f1e2")]},
		{"id": "orca", "name": "ORCA", "hull": Color("3d455b"), "shade": Color("30374a"), "accent": Color("f4fafc"), "glass": Color("0c4a5a"),
			"covered": ["band", "tip", "strip", "spine", "trim"], "finish": "gloss", "number": [Color("f4fafc"), Color("1d212c")], "swatch": [Color("3d455b"), Color("f4fafc"), Color("8d98aa")]},
		{"id": "dragon", "name": "DRAGON", "hull": Color("1f6a4c"), "shade": Color("184a3a"), "accent": Color("e8b23c"), "glass": Color("5a1c12"), "fire": Color("9dff8a"),
			"covered": ["band", "tip", "strip", "spine"], "finish": "pearl", "sheen": Color("e8d050"), "number": [Color("ffd769"), Color("0f3328")], "swatch": [Color("1f6a4c"), Color("35a06a"), Color("e8b23c")]},
		{"id": "starliner", "name": "RETRO", "hull": Color("f7eedb"), "shade": Color("c9bda6"), "accent": Color("e4632a"), "glass": Color("123c46"),
			"covered": ["band", "tip", "strip", "spine"], "finish": "gloss", "number": [Color("26626a"), Color("f7eedb")], "swatch": [Color("f7eedb"), Color("e4632a"), Color("2f8086")]},
		PLAIN,
	],
}
## Won by beating these opponents in a duel with the ship. Their paint moves: colours
## marked with LIVE_PAINT, and lights marked with LIVE_LIGHT, follow the effect named by
## "living", which mixes the three colours of the swatch.
const PRIZES := {
	"skua": {
		"pilot": {"id": "gridrunner", "name": "GRID RUNNER", "living": "pulse", "hull": Color(0.200, 0.247, 0.400, LIVE_PAINT), "shade": Color("171c2e"), "accent": Color("1fd6ff"), "glass": Color("0b4a66"), "fire": Color("5fe6ff"),
			"covered": ["band", "tip", "strip", "spine", "trim"], "finish": "gloss", "number": [Color("ff5fc0"), Color("171c2e")], "swatch": [Color("333f66"), Color("1fd6ff"), Color("ff4fb8")]},
		"ace": {"id": "phoenix", "name": "PHOENIX", "living": "fire", "hull": Color(0.478, 0.086, 0.149, LIVE_PAINT), "shade": Color("3d1018"), "accent": Color("ffd65a"), "glass": Color("6a2408"), "fire": Color("ffb03a"),
			"covered": ["band", "tip", "strip", "spine", "trim"], "finish": "satin", "number": [Color("ffe9a8"), Color("3d1018")], "swatch": [Color("7a1626"), Color("ff5a1c"), Color("ffd65a")]},
	},
	"kestrel": {
		"pilot": {"id": "thunderhead", "name": "THUNDERHEAD", "living": "lightning", "hull": Color(0.204, 0.239, 0.369, LIVE_PAINT), "shade": Color("232840"), "accent": Color("ffe14d"), "glass": Color("4a4210"), "fire": Color("ffe98a"),
			"covered": ["band", "tip", "strip", "spine", "trim"], "finish": "satin", "number": [Color("fff3b0"), Color("1d2136")], "swatch": [Color("343d5e"), Color("8f9dc8"), Color("ffe14d")]},
		"ace": {"id": "galaxy", "name": "GALAXY", "living": "nebula", "hull": Color(0.165, 0.102, 0.400, LIVE_PAINT), "shade": Color("191338"), "accent": Color("ffffff"), "glass": Color("2a1a5a"), "fire": Color("e08aff"),
			"covered": ["band", "tip", "strip", "spine", "trim"], "finish": "pearl", "sheen": Color("38c8ff"), "number": [Color("f4f7fa"), Color("191338")], "swatch": [Color("2a1a66"), Color("c23bd6"), Color("38c8ff")]},
	},
	"condor": {
		"pilot": {"id": "leviathan", "name": "LEVIATHAN", "living": "waves", "hull": Color(0.110, 0.310, 0.420, LIVE_PAINT), "shade": Color("0f2433"), "accent": Color("7dffd6"), "glass": Color("0c4a5a"), "fire": Color("7dffd6"),
			"covered": ["band", "tip", "strip", "spine", "trim"], "finish": "gloss", "number": [Color("d8fff2"), Color("0c2130")], "swatch": [Color("1c4f6b"), Color("1fa59a"), Color("7dffd6")]},
		"ace": {"id": "prism", "name": "PRISM", "living": "crystal", "hull": Color(0.416, 0.239, 0.941, LIVE_PAINT), "shade": Color("2a1f4a"), "accent": Color("ffffff"), "glass": Color("3a1a5a"), "fire": Color("ff9ad8"),
			"covered": ["band", "tip", "strip", "spine", "trim"], "finish": "gloss", "number": [Color("f4f7fa"), Color("241a40")], "swatch": [Color("6a3df0"), Color("18d0e8"), Color("ff5fb8")]},
	},
}
const LIVE_PAINT := 0.95
const LIVE_LIGHT := 0.3
const LIVING := {"": 0, "pulse": 1, "fire": 2, "lightning": 3, "nebula": 4, "waves": 5, "crystal": 6}
## The AI's paint, not offered to players.
const RIVAL := {"id": "rival", "name": "RIVAL", "swatch": [Color("3a3c47"), Color("22232b"), Color("e6293d")], "hull": Color("3a3c47"), "shade": Color("2a2b34"), "accent": Color("e6293d"), "glass": Color("5a0f18"), "fire": Color("ff6a5a"),
	"covered": ["band", "tip", "strip"], "finish": "satin", "number": [Color("f2f2f4"), Color("8a1420")]}
## And that of the alien fighters.
const HIVE := {"id": "hive", "name": "HIVE", "swatch": [Color("4a2f6c"), Color("2c1c44"), Color("9a86b8")], "hull": Color("5a3a80"), "shade": Color("38244f"), "accent": Color("a792c4"), "glass": Color("2c1c44"), "fire": Color("40ffcc"),
	"finish": "pearl", "sheen": Color("40ffcc"), "number": [Color("f2f2f4"), Color("2c1c44")]}
const MITE := {"id": "mite", "name": "MITE", "swatch": [Color("7a5a4a"), Color("3a2a2c"), Color("c8c09a")], "hull": Color("8a5548"), "shade": Color("4a2f33"), "accent": Color("d0c69c"), "glass": Color("3a2a2c"), "fire": Color("c8ff40"),
	"finish": "gloss", "number": [Color("f2f2f4"), Color("3a2a2c")]}
const KEYLING := {"id": "keyling", "name": "KEY", "swatch": [KeyArt.BRASS, KeyArt.OLD_BRASS, KeyArt.PALE_BRASS], "hull": KeyArt.BRASS, "shade": KeyArt.OLD_BRASS, "accent": KeyArt.PALE_BRASS, "glass": KeyArt.GROOVE, "fire": Color("ffb347"),
	"finish": "gloss", "number": [Color("f2f2f4"), KeyArt.GROOVE]}
const BY_CREATURE := {"stinger": HIVE, "mite": MITE, "keyling": KEYLING} ## the ships nobody can choose
const HIGHEST := 99 ## of the players' own numbers

## metal, gloss and sheen of the paint, 0 to 1. The realistic look shows them best.
const FINISHES := {"satin": [0.0, 0.0, 0.0], "matte": [-0.7, -0.6, 0.0], "gloss": [0.0, 1.0, 0.0], "metal": [1.0, 0.4, 0.0], "pearl": [0.3, 0.8, 1.0]}


## The colours of a skin, and what they are when it does not say.
const PARTS := {"hull": ShipModel.HULL, "shade": ShipModel.SHADE, "accent": ShipModel.ORANGE, "glass": ShipModel.GLASS,
	"fire": null, "sheen": null}


## Every decal of a ship, the ones to win last.
static func all(ship: String) -> Array:
	return BY_SHIP[ship] + PRIZES[ship].values()


## The opponent to beat for a decal, or "".
static func prize_for(ship: String, id: String) -> String:
	for skill: String in PRIZES[ship]:
		if PRIZES[ship][skill].id == id:
			return skill
	return ""


static func find(ship: String, id: String) -> Dictionary:
	for skin: Dictionary in all(ship):
		if skin.id == id:
			return skin
	return BY_SHIP[ship][0]


static func step(ship: String, id: String, way: int) -> String:
	var choices := all(ship)
	return choices[posmod(choices.find(find(ship, id)) + way, choices.size())].id


## A decal as a player has it: in three colours of their own, where not "", and with
## their number; 0 is none.
static func look(skin: Dictionary, colors: Array = Paint.NONE, number := 0) -> Dictionary:
	if number < 1 or number > HIGHEST:
		number = 0
	colors = Paint.check(colors)
	if colors == Paint.NONE and number == 0:
		return skin
	var out := skin.duplicate(true)
	# Whatever is kept for a skin is kept for each way of painting it
	out.id = "%s %s #%d" % [skin.id, ",".join(colors), number]
	out.paint = skin.id
	out.shown = number
	if colors != Paint.NONE:
		out.own = skin.swatch
		for i in 3:
			if colors[i] != "":
				out.swatch[i] = Color(colors[i])
		for part: String in PARTS:
			if skin.has(part) or PARTS[part] != null:
				out[part] = Paint.carry(skin.get(part, PARTS[part]), out.own, out.swatch)
		out.glass = Paint.tinted(out.glass)
		out.number = Paint.readable(out.swatch)
	return out


## Prepares a mesh builder to paint a ship in this skin, with shapes if a ship is given.
## Without, as for the cockpit's frame, the paint stays still too: nothing may move there.
static func dress(kit: MeshKit, skin: Dictionary, ship := "") -> void:
	if ship == "" and skin.has("living"):
		skin = skin.duplicate()
		skin.hull = Color(skin.hull, 1.0)
	var covered: Array = skin.get("covered", [])
	kit.painter = func(color: Color, zone: String) -> Color:
		match color:
			ShipModel.HULL: return skin.get("hull", color)
			ShipModel.GLASS: return skin.get("glass", color)
			ShipModel.FIRE: return skin.get("fire", color)
			ShipModel.ORANGE, ShipModel.SHADE:
				var part := Livery.kind(color, zone)
				if part in covered:
					return skin.get("hull", ShipModel.HULL)
				return skin.get(part, skin.get("accent" if color == ShipModel.ORANGE else "shade", color))
		return color
	if ship:
		kit.livery = Liveries.make(ship, skin)


## How the paint shines, for a ship's material.
static func polish(material: ShaderMaterial, skin: Dictionary) -> void:
	var finish: Array = FINISHES[skin.get("finish", "satin")]
	material.set_shader_parameter("marked_glass", true)
	material.set_shader_parameter("metal", finish[0])
	material.set_shader_parameter("gloss", finish[1])
	material.set_shader_parameter("sheen", finish[2])
	material.set_shader_parameter("sheen_color", skin.get("sheen", Color.WHITE))
	material.set_shader_parameter("living", LIVING[skin.get("living", "")])
	if skin.has("living"):
		for i in 3:
			material.set_shader_parameter(["living_a", "living_b", "living_c"][i], skin.swatch[i])
