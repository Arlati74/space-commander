class_name Maps
extends RefCounted
## Every map: its name, its sky, and what stands in it. Those of Missions can't be picked for anything else.

const IDS: Array[String] = ["relay", "wreck", "yard", "moon", "drift", "dome", "titan", "clockwork", "horizon"]
## Sky: `base` is empty space, `cloud` two nebula colours, `planet` a gradient,
## `sun` the light's direction, `rock` tints loose rocks and `hull` structures.
## `fill` brightens the shadows of the realistic style.
const ALL := {
	"relay": {"name": "RELAY RING", "blurb": "A broken relay station in open rock.",
		"sky": {"seed": 8, "base": Color(0.030, 0.042, 0.095), "cloud": [Color(0.44, 0.22, 0.62), Color(0.08, 0.50, 0.58)], "thick": 0.95,
			"planet": ["1f3a63", "3b6592", "6f9cc0", "b3d0e2", "f2f9fb"], "at": Vector3(-3300, -900, -6000), "size": 1750.0, "ring": true,
			"sun": Vector3(0.55, 0.42, 0.72), "light": Color(1.0, 0.95, 0.86), "rock": Color.WHITE, "hull": Color.WHITE}},
	"wreck": {"name": "THE WRECK", "blurb": "A warship broken in two. Its hull is open from end to end.",
		"sky": {"seed": 31, "base": Color(0.075, 0.030, 0.045), "cloud": [Color(0.66, 0.20, 0.16), Color(0.62, 0.38, 0.14)], "thick": 0.9,
			"planet": ["3a1512", "6e2a1a", "a94f28", "d98d4c", "f3cf96"], "at": Vector3(4200, 700, -5200), "size": 2100.0, "ring": false,
			"sun": Vector3(-0.6, 0.35, 0.6), "light": Color(1.0, 0.86, 0.70), "rock": Color(1.0, 0.80, 0.68), "hull": Color(0.92, 0.88, 0.86)}},
	"yard": {"name": "SHIPYARD", "blurb": "Two lanes of dock frames, with cargo stacked in between.",
		"sky": {"seed": 52, "base": Color(0.020, 0.060, 0.070), "cloud": [Color(0.10, 0.48, 0.36), Color(0.56, 0.50, 0.18)], "thick": 0.75,
			"planet": ["17473f", "2f7a63", "86b987", "d9d9a0", "fbf3d2"], "at": Vector3(-4600, 1500, -4300), "size": 1500.0, "ring": false,
			"sun": Vector3(0.35, 0.65, -0.55), "light": Color(1.0, 0.98, 0.84), "rock": Color(0.88, 1.0, 0.92), "hull": Color(1.0, 0.97, 0.84)}},
	"moon": {"name": "BROKEN MOON", "blurb": "Giant fragments with tight gaps around a glowing core.",
		"sky": {"seed": 77, "base": Color(0.028, 0.030, 0.085), "cloud": [Color(0.20, 0.26, 0.66), Color(0.50, 0.24, 0.56)], "thick": 0.55,
			"planet": ["14234a", "2648a0", "3f8fd0", "8fd6e6", "ffffff"], "at": Vector3(2600, -2600, -6500), "size": 900.0, "ring": false,
			"sun": Vector3(-0.35, 0.55, 0.75), "light": Color(0.90, 0.95, 1.0), "rock": Color(0.86, 0.86, 1.0), "hull": Color(0.55, 0.95, 1.0)}},
	"drift": {"name": "ICE DRIFT", "blurb": "A crowded belt of small ice. Dive in to hide, climb out to hunt.",
		"sky": {"seed": 19, "base": Color(0.075, 0.035, 0.090), "cloud": [Color(0.72, 0.28, 0.52), Color(0.86, 0.46, 0.32)], "thick": 0.8,
			"planet": ["3a2258", "6d3f8f", "a86ab4", "e0a8cc", "fff0ee"], "at": Vector3(-1200, -1700, -6800), "size": 2300.0, "ring": true,
			"sun": Vector3(0.8, 0.25, 0.3), "light": Color(1.0, 0.88, 0.86), "rock": Color(1.12, 1.12, 1.18), "hull": Color.WHITE}},
	"dome": {"name": "SHATTERED DOME", "blurb": "A farming colony under broken glass. Its ground is split in two.",
		"sky": {"seed": 63, "base": Color(0.040, 0.034, 0.050), "cloud": [Color(0.50, 0.32, 0.20), Color(0.18, 0.30, 0.46)], "thick": 0.7,
			"planet": ["7a4a30", "b27a4e", "d9ab7c", "efd3ae", "fbeedd"], "at": Vector3(3000, 1500, -7000), "size": 2700.0, "ring": false,
			"sun": Vector3(-0.45, 0.62, 0.50), "light": Color(1.0, 0.93, 0.82), "rock": Color(0.92, 0.88, 0.86), "hull": Color.WHITE}},
	"titan": {"name": "FALLEN TITAN", "blurb": "A giant warship in pieces. Fly its decks, or fight in between.",
		"sky": {"seed": 44, "base": Color(0.022, 0.040, 0.075), "cloud": [Color(0.12, 0.34, 0.62), Color(0.60, 0.30, 0.22)], "thick": 0.85,
			"planet": ["0f2430", "1d4a58", "3d8088", "8cc0b8", "e6f5ea"], "at": Vector3(-5200, -1500, -4200), "size": 2000.0, "ring": false, "fill": 1.7,
			"sun": Vector3(0.62, 0.38, 0.50), "light": Color(1.0, 0.94, 0.86), "rock": Color(0.90, 0.92, 1.0), "hull": Color.WHITE}},
	"clockwork": {"name": "CLOCKWORK", "blurb": "Giant rings turn around a reactor. Gaps open and close as you fight.",
		"sky": {"seed": 91, "base": Color(0.026, 0.034, 0.062), "cloud": [Color(0.16, 0.34, 0.52), Color(0.58, 0.36, 0.18)], "thick": 0.8,
			"planet": ["2a2036", "5a3a48", "a06a4c", "dba56a", "f8e2b8"], "at": Vector3(4300, -1900, -5600), "size": 2200.0, "ring": true, "fill": 1.5,
			"sun": Vector3(-0.55, 0.50, 0.58), "light": Color(1.0, 0.94, 0.84), "rock": Color(0.96, 0.92, 0.90), "hull": Color.WHITE}},
	"horizon": {"name": "EVENT HORIZON", "blurb": "Twin black holes slowly swallow a dead station. Mind the pull.",
		"sky": {"seed": 27, "base": Color(0.016, 0.018, 0.040), "cloud": [Color(0.46, 0.20, 0.30), Color(0.12, 0.26, 0.56)], "thick": 0.8,
			"planet": ["000000", "000000", "000000", "000000", "000000"], "at": Vector3(0, 0, -8000), "size": 0.0, "ring": false, "fill": 0.9,
			"sun": Vector3(0.25, 0.80, 0.45), "light": Color(0.86, 0.90, 1.0), "rock": Color(0.92, 0.88, 0.88), "hull": Color.WHITE}},
	"carrier": {"name": "ALIEN CARRIER", "blurb": "Break its shield, then break the ship.",
		"sky": {"seed": 105, "base": Color(0.034, 0.022, 0.060), "cloud": [Color(0.52, 0.16, 0.40), Color(0.10, 0.40, 0.46)], "thick": 0.95,
			"planet": ["2a1030", "5c2040", "a8483c", "e09a58", "fbe6b4"], "at": Vector3(-5200, -1300, -3300), "size": 1750.0, "ring": true, "fill": 2.4,
			"sun": Vector3(0.50, 0.52, 0.62), "light": Color(1.0, 0.92, 0.86), "rock": Color(0.90, 0.84, 0.94), "hull": Color.WHITE}},
	"leviathan": {"name": "THE LEVIATHAN", "blurb": "Something swims among the asteroids. It is hungry.",
		"sky": {"seed": 118, "base": Color(0.012, 0.040, 0.062), "cloud": [Color(0.06, 0.46, 0.50), Color(0.30, 0.22, 0.60)], "thick": 0.95,
			"planet": ["04202c", "0c4654", "2a8c86", "8fd6b4", "f0fbdc"], "at": Vector3(4300, -2100, -5200), "size": 1900.0, "ring": true, "fill": 2.0,
			"sun": Vector3(-0.42, 0.70, 0.55), "light": Color(0.92, 1.0, 0.96), "rock": Color(0.82, 0.94, 0.96), "hull": Color.WHITE}},
	"jupiter": {"name": "JUPITER 2011", "blurb": "A dead ship over Jupiter. Its last recording is still playing.",
		"sky": {"seed": 73, "base": Color(0.007, 0.008, 0.014), "cloud": [Color(0.24, 0.12, 0.08), Color(0.05, 0.20, 0.24)], "thick": 0.65,
			"planet": ["843c22", "b4663a", "dfb886", "f1dfbd", "f3e6cb"], "at": Vector3(0, 0, -8000), "size": 0.0, "ring": false, "fill": 1.7,
			"sun": Vector3(-0.80, 0.42, 0.42), "light": Color(1.0, 0.93, 0.83), "rock": Color(1.0, 0.82, 0.68), "hull": Color(1.0, 0.97, 0.92)}},
}


## A real map for "random", or the one asked for.
static func resolve(id: String) -> String:
	return id if id in IDS else IDS.pick_random()


## Under which name lap times on a map are kept. A new one makes a clean start when its
## course has changed so much that old times can't be compared.
static func course(id: String) -> String:
	return {"clockwork": "clockworkwide"}.get(id, id)


static func title(id: String) -> String:
	return ALL[id].name if ALL.has(id) else "RANDOM"


static func picture(id: String, real := false) -> Texture2D:
	return load("res://art/maps/%s%s.png" % ["real_" if real else "", id if ALL.has(id) else "random"])


static func build(a: Arena) -> void:
	match a.map:
		"wreck": _wreck(a)
		"yard": _yard(a)
		"moon": _moon(a)
		"drift": _drift(a)
		"dome": Dome.build(a)
		"titan": Titan.build(a)
		"clockwork": Clockwork.build(a)
		"horizon": Horizon.build(a)
		"carrier": Carrier.build_map(a)
		"leviathan": Leviathan.build_map(a)
		"jupiter": Vault.build_map(a)
		"surface": pass # endless; see Surface
		_: _relay(a)


static func face_off(a: Arena, one: Vector3, other: Vector3) -> void:
	a.duel_spawns = [Transform3D(Basis.looking_at(other - one), one), Transform3D(Basis.looking_at(one - other), other)]


## A broken relay ring: fly through the middle, or through the gap in it.
static func _relay(a: Arena) -> void:
	face_off(a, Vector3(0, 0, 1500), Vector3(1300, 150, 1400))
	a.add_gates([
		Vector3(0, 0, 1050), Vector3(260, 60, 620), Vector3(700, 240, 200),
		Vector3(820, 80, -420), Vector3(420, -120, -900), Vector3(0, 40, -640),
		Vector3(0, 40, 60), Vector3(-460, -160, 320), Vector3(-880, 60, -60),
		Vector3(-760, 260, 560), Vector3(-320, 120, 960),
	], {5: Vector3.BACK, 6: Vector3.BACK}) # the pair either side of the ring
	var center := Vector3(0, 40, -300)
	var ring := 150.0
	for i in 16:
		if i == 3 or i == 4:
			continue
		var basis := Basis(Vector3.BACK, TAU * i / 16)
		var out := basis * Vector3.RIGHT
		a.add_block(center + out * ring, basis, Vector3(26, 56, 60), 0)
		a.add_block(center + out * (ring - 14.5), basis, Vector3(3, 40, 10), 2)
		if i % 2 == 0:
			a.add_block(center + out * (ring + 17), basis, Vector3(8, 30, 84), 1)
	for side: float in [-1.0, 1.0]:
		var spine := center + Vector3(side * 235, 0, 0)
		a.add_block(spine, Basis.IDENTITY, Vector3(34, 34, 230), 0)
		a.add_block(spine + Vector3(0, 0, 60), Basis.IDENTITY, Vector3(10, 190, 34), 1)
		a.add_block(spine + Vector3(0, 0, -122), Basis.IDENTITY, Vector3(20, 20, 14), 2)
		a.add_block(center + Vector3(side * 191, 0, 0), Basis.IDENTITY, Vector3(56, 12, 16), 1)
	a.clearings = [Vector4(center.x, center.y, center.z, 430.0)]
	for n in 11: # the opening line of fire stays free of rocks
		var p := a.duel_spawns[0].origin.lerp(a.duel_spawns[1].origin, n / 10.0)
		a.clearings.append(Vector4(p.x, p.y, p.z, 95.0))
	a.scatter_rocks(2026, 110)


static func _wreck(a: Arena) -> void:
	face_off(a, Vector3(-800, 40, -90), Vector3(800, 40, -90)) # either side of the break
	var front := Transform3D(Basis.IDENTITY, Vector3(0, 0, 260))
	var back := Transform3D(Basis.from_euler(Vector3(0.10, -0.24, 0.30)), Vector3(110, -50, -470))
	_hull(a, front, 5, [[1, 0], [2, 3], [4, 1], [3, 0]])
	_hull(a, back, 6, [[0, 2], [1, 1], [3, 3], [4, 0], [2, 1]])
	# The bow plate split open, the bridge, and engines around the open stern
	for side: float in [-1.0, 1.0]:
		a.add_block(front * Vector3(side * 112, 0, 330), front.basis * Basis(Vector3.UP, side * 0.35), Vector3(20, 90, 130), 0)
		a.add_block(front * Vector3(side * 104, 0, -20), front.basis, Vector3(44, 26, 300), 1)
		a.add_block(back * Vector3(side * 125, 0, -250), back.basis, Vector3(80, 80, 170), 0)
		a.add_block(back * Vector3(side * 125, 0, -340), back.basis, Vector3(56, 56, 12), 2)
		a.add_block(back * Vector3(side * 150, 8, 40), back.basis * Basis(Vector3.UP, side * 0.5), Vector3(130, 12, 110), 1)
	a.add_block(back * Vector3(0, 96, 60), back.basis, Vector3(64, 50, 120), 0)
	a.add_block(back * Vector3(0, 134, 40), back.basis, Vector3(96, 26, 50), 1)
	a.add_block(back * Vector3(0, 134, 66), back.basis, Vector3(80, 8, 4), 2)
	# Plates drifting in the break
	for n in 9:
		var angle := TAU * n / 9
		a.add_block(Vector3(50 + cos(angle) * 190, sin(angle) * 170, -110 + (n % 3) * 34), Basis.from_euler(Vector3(n, n * 2.1, n * 0.7)), Vector3(44, 6, 30), n % 2)
	a.add_gates([
		Vector3(0, 0, 1050), Vector3(0, 0, 690), front.origin, back * Vector3(0, 0, 330), back.origin, back * Vector3(0, 0, -440),
		Vector3(620, 160, -1150), Vector3(1050, 260, -520), Vector3(820, -120, 180), Vector3(480, 60, 760),
	], {2: Vector3.FORWARD, 3: back.basis * Vector3.FORWARD, 4: back.basis * Vector3.FORWARD, 5: back.basis * Vector3.FORWARD})
	a.clearings = [Vector4(0, 0, 260, 460), Vector4(110, -50, -470, 480)]
	a.scatter_rocks(31, 75, 12.0, 110.0)


## A square tube of `length` sections, open at both ends. `holes` lists missing
## walls as [section, wall].
static func _hull(a: Arena, at: Transform3D, length: int, holes: Array) -> void:
	var step := 104.0
	for s in length:
		var z := (s - (length - 1) * 0.5) * step
		for wall in 4: # right, top, left, bottom
			if [s, wall] in holes:
				continue
			var sideways := wall % 2 == 0
			var out := Vector3(82, 0, 0) if sideways else Vector3(0, 66, 0)
			out *= 1.0 if wall < 2 else -1.0
			a.add_block(at * (out + Vector3(0, 0, z)), at.basis, Vector3(14, 146, step - 6) if sideways else Vector3(150, 14, step - 6), 0)
		for wall in 4: # a rib between sections
			var out: Vector3 = [Vector3(94, 0, 0), Vector3(0, 78, 0), Vector3(-94, 0, 0), Vector3(0, -78, 0)][wall]
			a.add_block(at * (out + Vector3(0, 0, z + step * 0.5)), at.basis, Vector3(12, 168, 12) if wall % 2 == 0 else Vector3(200, 12, 12), 1)
		a.add_block(at * Vector3(0, 57.5, z), at.basis, Vector3(50, 3, 8), 2)


static func _yard(a: Arena) -> void:
	face_off(a, Vector3(-950, 0, -200), Vector3(950, 0, -200))
	for side: float in [-1.0, 1.0]:
		for n in 5:
			var at := Vector3(side * 280, 0, 400 - n * 300)
			for turn in 4:
				var basis := Basis(Vector3.BACK, TAU * turn / 4)
				a.add_block(at + basis * Vector3(105, 0, 0), basis, Vector3(24, 234, 34), 0)
				a.add_block(at + basis * Vector3(91, 0, 0), basis, Vector3(4, 90, 8), 2)
			for y: float in [-105.0, 105.0]: # rails joining the frames
				if n < 4 and (n + int(y > 0)) % 2 == 0:
					a.add_block(at + Vector3(side * 105, y, -150), Basis.IDENTITY, Vector3(14, 14, 266), 1)
		# A crane reaching over each lane
		a.add_block(Vector3(side * 280, 190, 100), Basis.IDENTITY, Vector3(26, 146, 26), 1)
		a.add_block(Vector3(side * 190, 262, 100), Basis.IDENTITY, Vector3(250, 18, 26), 0)
	# Cargo in the middle, the same seen from either side
	var rng := RandomNumberGenerator.new()
	rng.seed = 6
	for n in 16:
		var spot := Vector3(rng.randf_range(10, 105), rng.randf_range(-150, 150), rng.randf_range(-850, 420))
		var size: Vector3 = [Vector3(36, 30, 86), Vector3(60, 24, 40), Vector3(30, 60, 30)][n % 3]
		for side: float in [-1.0, 1.0]:
			a.add_block(Vector3(spot.x * side, spot.y, spot.z), Basis.IDENTITY, size, [0, 1, 0, 1, 0][n % 5])
	a.add_gates([
		Vector3(0, 0, 1050), Vector3(-280, 0, 700), Vector3(-280, 0, 250), Vector3(-280, 0, -350), Vector3(-280, 0, -950), Vector3(0, 60, -1300),
		Vector3(280, 0, -950), Vector3(280, 0, -350), Vector3(280, 0, 250), Vector3(280, 0, 700),
	], {1: Vector3.FORWARD, 2: Vector3.FORWARD, 3: Vector3.FORWARD, 4: Vector3.FORWARD, 6: Vector3.BACK, 7: Vector3.BACK, 8: Vector3.BACK, 9: Vector3.BACK})
	a.clearings = [Vector4(0, 0, 200, 600), Vector4(0, 0, -600, 600)]
	a.scatter_rocks(52, 60, 14.0, 120.0)


static func _moon(a: Arena) -> void:
	var heart := Vector3(0, 0, -350)
	face_off(a, heart + Vector3(-1050, 0, 0), heart + Vector3(1050, 0, 0))
	var n := 0
	for x: float in [-1.0, 1.0]:
		for y: float in [-1.0, 1.0]:
			for z: float in [-1.0, 1.0]:
				# Opposite shards match, so that neither side has better cover.
				var size := 205.0 + 12.0 * float((n if n < 4 else 7 - n) % 4)
				a.add_rock(heart + Vector3(x, y, z) * 255.0, size, 5, Basis.from_euler(Vector3(n, n * 1.7, n * 0.6)))
				n += 1
	for i in 7:
		a.add_block(heart, Basis.from_euler(Vector3(i * 0.9, i * 1.7, i * 0.5)), Vector3(9, 9, 110 - i * 8), 2)
	a.add_gates([
		Vector3(0, 0, 1050), Vector3(-90, 40, 560), heart + Vector3(0, 0, 480), heart + Vector3(115, 0, 115), heart + Vector3(480, 0, 0),
		Vector3(960, 160, -700), Vector3(1080, 120, 0), Vector3(760, -80, 560), Vector3(340, 0, 960),
	], {2: Vector3.FORWARD, 4: Vector3.RIGHT})
	a.clearings = [Vector4(heart.x, heart.y, heart.z, 720)]
	a.scatter_rocks(77, 70, 10.0, 80.0)


static func _drift(a: Arena) -> void:
	face_off(a, Vector3(0, 260, 850), Vector3(0, 260, -850))
	a.add_gates([
		Vector3(0, 0, 1050), Vector3(330, 30, 700), Vector3(560, -60, 250), Vector3(420, 40, -260), Vector3(700, 0, -760), Vector3(200, 200, -1050),
		Vector3(-260, -20, -700), Vector3(-120, 30, -150), Vector3(-560, -40, 150), Vector3(-820, 120, 620), Vector3(-380, 40, 980),
	])
	a.scatter_rocks(19, 170, 10.0, 95.0, 0.09, 120.0)
