class_name Vault
extends RefCounted
## The map of Jupiter 2011 and all that moves on it: the dead Persephone, the lock as large as
## a city, the swarms, the key and the giant key. Breach decides what they do. No nodes.

const WRECK := Vector3(0, 10, 760)
const LOCK := Vector3(0, 0, -1500) ## the middle of the keyhole. It looks along +Z
const PLUG := 372.0 ## radius of the part that turns with the key
const RIM := 800.0
const BACK := -2420.0
const AIRLOCK := Vector3(-560, 60, -1330) ## where someone has to leave the ship
const AIRLOCK_WIDE := 62.0
const LATCH := Vector3(-470, 20, -1458) ## and what they have to hold
const DOCKED := Vector3(0, 0, -1060) ## where the giant key is with its teeth all inside
const DOOR := Vector3(0, 0, -130) ## and right before it goes in
const SHOALS := 4
const KEY_SIZE := 0.115
const SPOT := Vector3(0, -4600, -9430) ## the Great Red Spot, as far as the eye can tell

const STEEL := Color(0.60, 0.62, 0.66)
const DARK := Color(0.20, 0.21, 0.25)
const RUST := Color(0.52, 0.30, 0.20)
const IRON := Color(0.44, 0.40, 0.38)
const BRASS := Color(0.78, 0.58, 0.28)
const GLOW := Color(1.0, 0.66, 0.20)

var key := KeyBody.new(KEY_SIZE, 1.35, false)
var giant := KeyBody.new(1.0, 1.0, true)
var shoals: Array[Shoal] = []
var hulks: Array[Hulk] = []
var plug := Plug.new(self)
var boulders: Array[Arena.Rock] = []


## Half of the Persephone. It drifts off once the key has burst out between the two.
class Hulk extends MapMover:
	var side := 1.0
	var broke_at := INF

	func pose(time: float) -> Transform3D:
		var t := maxf(time - broke_at, 0.0)
		var far := side * (minf(t, 4.0) * 26.0 + 14.0 * t) if t < 60.0 else side * 944.0
		var turned := Basis.from_euler(Vector3(0.12, side * 0.10, side * 0.16) * minf(t, 60.0) * 0.35)
		return Transform3D(Basis.from_euler(Vector3(0.10, 1.25, 0.22)) * turned, WRECK + Vector3(far, side * t * -1.5, minf(t, 60.0) * 2.0))


## The round part of the lock. It turns with whatever key is in it.
class Plug extends MapMover:
	var vault: Vault

	func _init(of: Vault) -> void:
		vault = of

	func pose(time: float) -> Transform3D:
		return Transform3D(Basis(Vector3.BACK, vault.turned(time)), LOCK)


func _init() -> void:
	for n in SHOALS:
		shoals.append(Shoal.new(n))
	for side: float in [-1.0, 1.0]:
		hulks.append(_hulk(side))
	_build_plug()


## How far the lock has been turned, in radians.
func turned(time: float) -> float:
	if not giant.here or giant.course.legs.is_empty():
		return 0.0
	var leg := giant.course.on(time)
	return leg.roll(time) if leg.place(time).distance_to(DOCKED) < 60.0 else 0.0


func reset(a: Arena) -> void:
	key.reset()
	giant.reset()
	for s in shoals:
		s.reset()
	break_up(INF)
	if a.rocks.size() != boulders.size():
		a.rocks.clear()
		a.rocks.append_array(boulders)


func break_up(time: float) -> void:
	for h in hulks:
		h.broke_at = time
		h._settled = Vector2(INF, INF)
		h._seen_at = INF


func forget() -> void:
	key.forget()
	giant.forget()
	plug._settled = Vector2(INF, INF)
	plug._seen_at = INF


func crush(a: Arena, index: int) -> void:
	a.rocks.erase(boulders[index])


# What stands there ----------------------------------------------------------------------------

static func build_map(a: Arena) -> void:
	var v := Vault.new()
	a.vault = v
	a.movers.append_array(v.hulks)
	for m: MapMover in [v.plug, v.key, v.giant]:
		a.movers.append(m)
	Carrier.build_home(a)
	_build_lock(a)
	a.spawn = Carrier.launch(0)
	a.duel_spawns = [Carrier.launch(0), Carrier.launch(1)]
	var home := Carrier.HOME
	a.clearings = [Vector4(home.x, home.y, home.z, 330), Vector4(0, -40, 1700, 190), Vector4(0, 0, 1250, 170), Vector4(WRECK.x, WRECK.y, WRECK.z, 330),
		Vector4(0, 0, -1500, 930), Vector4(0, 0, -2100, 900), Vector4(0, 0, -500, 430), Vector4(0, 0, 100, 380), Vector4(AIRLOCK.x, AIRLOCK.y, AIRLOCK.z + 300, 330)]
	var rng := RandomNumberGenerator.new() # plenty round the wreck, for the key to run into
	rng.seed = 730
	for n in 400:
		var at := WRECK + Vector3(rng.randfn(), rng.randfn() * 0.55, rng.randfn()).normalized() * rng.randf_range(370.0, 860.0)
		var radius := rng.randf_range(36.0, 66.0)
		if a._is_clear(at, radius):
			a.add_rock(at, radius, rng.randi_range(0, 4), Basis.from_euler(Vector3(rng.randf(), rng.randf(), rng.randf()) * TAU))
		if a.rocks.size() >= 30:
			break
	a.scatter_rocks(2011, 46, 34.0, 120.0, 0.45, 330.0)
	v.boulders = a.rocks.duplicate()


## Half a disc's worth of the plug on each side of the slot, and what closes it above and below.
func _build_plug() -> void:
	const SLOT := 76.0
	const HIGH := 150.0
	const LOW := -300.0
	var p := plug.solids.pieces
	for side: float in [-1.0, 1.0]:
		var outline := PackedVector3Array()
		var most := acos(SLOT / PLUG)
		for n in 13:
			var a := lerpf(-most, most, n / 12.0)
			outline.append(Vector3(cos(a) * PLUG * side, sin(a) * PLUG, -34))
		p.append(Piece.plate(outline, Vector3.BACK, 60).painted(BRASS))
		for n in 5: # worn grooves round it, and light that leaks out of the slot
			var a := lerpf(-0.95, 0.95, n / 4.0)
			plug.decor.append(Piece.box(Vector3(cos(a) * 300.0 * side, sin(a) * 300.0, -2), Basis(Vector3.BACK, a * side), Vector3(52, 16, 6)).painted(DARK))
		plug.decor.append(Piece.box(Vector3(side * (SLOT + 4.0), (HIGH + LOW) * 0.5, -2), Basis.IDENTITY, Vector3(9, HIGH - LOW, 7)).painted(GLOW, true))
	var above := PackedVector3Array([Vector3(-SLOT, HIGH, -34), Vector3(SLOT, HIGH, -34), Vector3(SLOT, sqrt(PLUG * PLUG - SLOT * SLOT), -34), Vector3(-SLOT, sqrt(PLUG * PLUG - SLOT * SLOT), -34)])
	p.append(Piece.plate(above, Vector3.BACK, 60).painted(BRASS.darkened(0.12)))
	var below := PackedVector3Array([Vector3(-SLOT, LOW, -34), Vector3(SLOT, LOW, -34), Vector3(SLOT, -sqrt(PLUG * PLUG - SLOT * SLOT), -34), Vector3(-SLOT, -sqrt(PLUG * PLUG - SLOT * SLOT), -34)])
	p.append(Piece.plate(below, Vector3.BACK, 60).painted(BRASS.darkened(0.12)))
	plug.decor.append(Piece.box(Vector3(0, HIGH - 2.0, -2), Basis.IDENTITY, Vector3(SLOT * 2.0 + 16.0, 9, 7)).painted(GLOW, true))
	plug.measure()


static func _build_lock(a: Arena) -> void:
	const SIDES := 16
	var at := func(r: float, n: float, z: float) -> Vector3: return Vector3(cos(TAU * n / SIDES) * r, sin(TAU * n / SIDES) * r, z)
	for n in SIDES:
		var face := func(z: float, inner: float, outer: float) -> PackedVector3Array:
			return PackedVector3Array([at.call(inner, n, z), at.call(outer, n, z), at.call(outer, n + 1, z), at.call(inner, n + 1, z)])
		var tall := 26.0 if n % 2 else 0.0
		a.pieces.append(Piece.between(face.call(-1500.0 + tall, 384.0, 560.0), face.call(-1590.0, 384.0, 580.0)).painted(IRON if n % 2 else STEEL.darkened(0.2)))
		a.pieces.append(Piece.between(face.call(-1524.0 + tall, 560.0, RIM * 0.96), face.call(-1610.0, 560.0, RIM)).painted(STEEL if n % 2 else IRON))
		a.pieces.append(Piece.between(face.call(-1610.0, RIM * 0.9, RIM), face.call(BACK, RIM * 0.86, RIM * 0.95)).painted(DARK if n % 2 else IRON))
		# Rivets as large as houses, and the lights of whoever built it
		var mid: Vector3 = at.call(660.0, n + 0.5, -1520.0 + tall)
		a.pieces.append(Piece.drum(mid, mid + Vector3(0, 0, 34), 34, 26, 8).painted(BRASS))
		for k in 3:
			a.decor.append(Piece.box(at.call(RIM * 0.965, n + 0.22 + k * 0.28, -1700.0 - k * 130.0), Basis(Vector3.BACK, TAU * (n + 0.5) / SIDES), Vector3(14, 26, 80)).painted(GLOW.darkened(0.1 * k), true))
		a.decor.append(Piece.box(at.call(566.0, n + 0.5, -1500.0 + tall * 0.5), Basis(Vector3.BACK, TAU * (n + 0.5) / SIDES), Vector3(7, 120, 10)).painted(GLOW.darkened(0.35), true))
	var outline := PackedVector3Array()
	for n in SIDES:
		outline.append(at.call(RIM * 0.9, n, BACK))
	a.pieces.append(Piece.plate(outline, Vector3.BACK, 40).painted(DARK))
	# The airlock beside the keyhole: a frame to fly into, on two arms
	for n in 10:
		var turn := TAU * n / 10
		var out := Vector3(cos(turn), sin(turn), 0)
		a.pieces.append(Piece.box(AIRLOCK + out * (AIRLOCK_WIDE + 8.0), Basis(Vector3.BACK, turn), Vector3(12, 44, 26)).painted(Color(0.80, 0.82, 0.86) if n % 2 else Color(0.90, 0.46, 0.14)))
		a.decor.append(Piece.box(AIRLOCK + out * (AIRLOCK_WIDE + 1.6), Basis(Vector3.BACK, turn), Vector3(2.4, 30, 8)).painted(Color(0.5, 0.95, 1.0), true))
	for y: float in [-1.0, 1.0]:
		a.pieces.append(Piece.beam(AIRLOCK + Vector3(0, y * (AIRLOCK_WIDE + 10.0), -8), Vector3(AIRLOCK.x, AIRLOCK.y + y * 78.0, -1510), 13).painted(STEEL))
	# The latch: a lever thicker than a pilot, on a block beside the plug
	a.pieces.append(Piece.box(LATCH + Vector3(0, -7, -14), Basis.IDENTITY, Vector3(9, 10, 16)).painted(STEEL.darkened(0.3)))
	for x: float in [-3.6, 3.6]:
		a.decor.append(Piece.box(LATCH + Vector3(x, -1.95, -14), Basis.IDENTITY, Vector3(0.5, 0.12, 15)).painted(Color(1.0, 0.78, 0.2), true))
	for x: float in [-4.2, 4.2]: # lamps, so that whoever stands there can be seen
		a.decor.append(Piece.box(LATCH + Vector3(x, 1, -17), Basis.IDENTITY, Vector3(0.4, 6, 0.4)).painted(Color(0.75, 0.95, 1.0), true))


static func _hulk(side: float) -> Hulk:
	var h := Hulk.new()
	h.side = side
	var p := h.solids.pieces
	var z := side # the bow lies toward -Z
	if side < 0.0:
		p.append(Piece.between(Carrier._rib(-26, 30, 24, 22, 5), Carrier._rib(-92, 40, 32, 28)).painted(STEEL))
		p.append(Piece.between(Carrier._rib(-92, 40, 32, 28), Carrier._rib(-186, 34, 26, 24)).painted(IRON))
		p.append(Piece.between(Carrier._rib(-186, 34, 26, 24), Carrier._rib(-262, 13, 9, 11)).painted(STEEL))
		p.append(Piece.box(Vector3(0, 36, -130), Basis.IDENTITY, Vector3(30, 20, 74)).painted(STEEL.lightened(0.12)))
		p.append(Piece.box(Vector3(0, 52, -142), Basis(Vector3.RIGHT, 0.10), Vector3(22, 13, 34)).painted(DARK))
		h.decor.append(Piece.box(Vector3(0, 53, -159.6), Basis(Vector3.RIGHT, 0.10), Vector3(18, 4, 1.4)).painted(Color(1.0, 0.24, 0.16), true))
		p.append(Piece.beam(Vector3(16, 28, -196), Vector3(30, 74, -214), 5).painted(DARK))
	else:
		p.append(Piece.between(Carrier._rib(24, 28, 26, 20, -5), Carrier._rib(84, 42, 32, 30)).painted(IRON))
		p.append(Piece.between(Carrier._rib(84, 42, 32, 30), Carrier._rib(208, 46, 34, 34)).painted(STEEL))
		for x: float in [-28.0, 0.0, 28.0]:
			p.append(Piece.drum(Vector3(x, 0, 204), Vector3(x, 0, 252), 13, 18, 8).painted(DARK))
		for x: float in [-1.0, 1.0]: # panels that caught what little sun there is
			p.append(Piece.box(Vector3(x * 74, 4, 130), Basis(Vector3.RIGHT, 0.2 * x), Vector3(64, 5, 46)).painted(Color(0.16, 0.22, 0.38)))
			p.append(Piece.beam(Vector3(x * 36, 2, 130), Vector3(x * 48, 3, 130), 7).painted(DARK))
	for n in 5: # torn frames where it was opened from the inside
		var a := TAU * n / 5.0 + 0.4
		p.append(Piece.beam(Vector3(cos(a) * 24, sin(a) * 19, z * 34), Vector3(cos(a) * (34 + n * 3), sin(a) * (30 + n * 2), z * (4 + n * 2)), 5).painted(RUST))
	for n in 7:
		h.decor.append(Piece.box(Vector3((38.5 if n % 2 else -38.5), 4, z * (98 + n * 13)), Basis.IDENTITY, Vector3(4, 2.4, 6)).painted(Color(1.0, 0.72, 0.36) if n % 3 else Color(1.0, 0.2, 0.12), true))
	h.measure()
	return h
