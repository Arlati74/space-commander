class_name Landmarks
extends RefCounted
## Things that belong to one planet or were left there by people, made of Solids.
## The same rule as for RockFeatures: always leave a way through at least 90 m wide.
## On the plains there is no floor to fit into, so things stand as if in a wide canyon.

const KINDS: Array[String] = ["hulk", "pipeline", "ice_gate", "radar", "giant_trees", "viaduct", "turbines",
	"crystals", "floaters", "ring_gate", "refinery", "basalt", "lava_spire", "pylons"]

const AMBER := Color("ffb340")
const RED := Color("ff4a38")
const CYAN := Color("62f0ff")
const LAVA := Color("ff6a1e")


static func make(kind: String, site: Features.Site, rng: RandomNumberGenerator) -> Array[Solid]:
	if site.room <= 0.0 and not _level(site, 150.0 if kind in ["turbines", "giant_trees", "lava_spire", "floaters"] else 50.0):
		return []
	match kind:
		"hulk": return _hulk(site, rng)
		"pipeline": return _pipeline(site, rng)
		"ice_gate": return _ice_gate(site, rng)
		"radar": return _radar(site, rng)
		"giant_trees": return _giant_trees(site, rng)
		"viaduct": return _viaduct(site, rng)
		"turbines": return _turbines(site, rng)
		"crystals": return _crystals(site, rng)
		"floaters": return _floaters(site, rng)
		"ring_gate": return _ring_gate(site, rng)
		"refinery": return _refinery(site, rng)
		"basalt": return _basalt(site, rng)
		"lava_spire": return _lava_spire(site, rng)
		"pylons": return _pylons(site, rng)
	return []


# Pieces that many of them use ---------------------------------------------------------------

## Nobody builds on a cliff: is the land around no steeper than this from low to high?
static func _level(site: Features.Site, most: float) -> bool:
	var low := 0.0
	var high := 0.0
	for way: Vector3 in [site.across, -site.across, site.along, -site.along]:
		var g := site.ground(way * 110.0)
		low = minf(low, g)
		high = maxf(high, g)
	return high - low < most


## Half the width to fill.
static func _room(site: Features.Site) -> float:
	return site.room if site.room > 0.0 else 120.0


static func _side(rng: RandomNumberGenerator) -> float:
	return -1.0 if rng.randf() < 0.5 else 1.0


## A place on the ground beside the canyon's middle line, which bends: metres across and along.
static func _spot(site: Features.Site, aside: float, forward: float, up := 0.0) -> Vector3:
	if site.room <= 0.0 or absf(forward) < 20.0:
		return site.spot(aside, forward, up)
	var here := Vector2(site.at.x, site.at.z)
	var middle := here
	var along := Vector2(site.along.x, site.along.z) * signf(forward)
	var left := absf(forward)
	while left > 0.0:
		middle = site.land._middle(middle + along * minf(left, 70.0))
		var next := site.land._slope(middle).normalized().orthogonal()
		along = next if next.dot(along) > 0.0 else -next
		left -= 70.0
	var beside := middle + along.orthogonal() * signf(forward) * aside - here
	var flat := Vector3(beside.x, 0, beside.y)
	return Vector3(flat.x, site.ground(flat) + up, flat.z)


## How far aside the wall reaches this height, or as far as an obstacle may go.
static func _meet(site: Features.Site, side: float, high: float) -> float:
	var aside := _room(site)
	while aside < 205.0 and site.ground(site.across * side * aside) < high:
		aside += 12.0
	return aside + 8.0


static func _beam(from: Vector3, to: Vector3, thick: float, color: Color) -> Solid:
	var s := Solid.bar(from, to, thick, thick).painted(color)
	s.sides = 4
	return s


static func _lamp(at: Vector3, color: Color, size := 2.6) -> Solid:
	var s := Solid.ball(at, size).painted(color, 0.0, 1.0).soft()
	s.sides = 6
	return s


## A flat plate between two edges that run along `way`.
static func _plate(from: Vector3, to: Vector3, way: Vector3, half: float, thick: float) -> Solid:
	var x := (to - from).normalized()
	return Solid.block((from + to) / 2.0, Vector3(from.distance_to(to) / 2.0, thick, half), Basis(x, way.cross(x), way))


static func _turned(site: Features.Site) -> Basis:
	return Basis(site.across, Vector3.UP, site.across.cross(Vector3.UP))


# Mesa -----------------------------------------------------------------------------------------

## A crashed starship, broken open: fly in at the engines and out between the bare ribs.
static func _hulk(site: Features.Site, rng: RandomNumberGenerator) -> Array[Solid]:
	var out: Array[Solid] = []
	var hull := Color("e6e0d2")
	var steel := Color("8a90a0")
	var stripe := Color("e8742f")
	var way := (site.along * _side(rng)).rotated(Vector3.UP, rng.randf_range(-0.12, 0.12))
	var right := way.cross(Vector3.UP)
	var middle := right * rng.randf_range(-12, 12)
	var heart := Vector3(0, 48, 0) # the hull's axis above the ground
	const GAP := 56.0
	var hoops: Array[PackedVector3Array] = []
	for i in 4:
		var along := i * GAP - 100.0
		var hoop := PackedVector3Array()
		for n in 7:
			var a := lerpf(-0.7, PI + 0.7, n / 6.0)
			var p := middle + way * along + heart + (right * cos(a) + Vector3.UP * sin(a)) * (68.0 - i * 1.2)
			if n == 0 or n == 6:
				p.y = site.ground(p) - 6.0
			hoop.append(p)
		hoops.append(hoop)
		for n in 6:
			if i < 3 or n < 2 or n == 5: # the last one is snapped off
				out.append(_beam(hoop[n], hoop[n + 1], 4.0, steel))
	for n: int in [2, 4]:
		out.append(_beam(hoops[0][n], hoops[3 if n == 2 else 2][n] + way * 14.0, 3.0, steel))
	# Hull still hangs on the stern; forward it is torn away
	for spot: Array in [[0, 0], [0, 1], [0, 2], [0, 3], [0, 4], [1, 1], [1, 2], [1, 4], [2, 1]]:
		var ring := hoops[spot[0]]
		var next := hoops[spot[0] + 1]
		var a := ring[spot[1]].lerp(next[spot[1]], 0.5)
		var b := ring[spot[1] + 1].lerp(next[spot[1] + 1], 0.5)
		var off := ((a + b) / 2.0 - middle - heart).slide(way).normalized() * 4.5
		out.append(_plate(a + off, b + off, way, GAP / 2.0 - 1.0, 1.6).painted(stripe if spot[1] in [1, 4] else hull))
	# Engines, one of them still warm
	for side: float in [-1.0, 1.0]:
		var at := middle - way * 100.0 + right * side * 74.0 + Vector3(0, 88, 0)
		var bell := Solid.drum(at + way * 52.0, at - way * 16.0, 13.0, 21.0).painted(steel)
		bell.sides = 10
		out.append(bell)
		var fire := Solid.drum(at - way * 15.0, at - way * 17.0, 16.0, 16.0).painted(Color("ff8a3c") if side > 0.0 else Color("6a4238"), 0.0, 1.0 if side > 0.0 else 0.1)
		fire.sides = 10
		out.append(fire)
	var top := hoops[0][3] + way * 22.0
	out.append(Solid.block(top + Vector3(0, 28, 0) - way * 10.0, Vector3(2.6, 34, 17), Basis(right, Vector3.UP, right.cross(Vector3.UP)) * Basis(Vector3.RIGHT, 0.4 * signf(way.dot(-right.cross(Vector3.UP))))).painted(stripe))
	# The bow lies against the wall
	var aside := _side(rng) * (_room(site) - 14.0)
	var nose := _spot(site, aside, 118.0 * signf(way.dot(site.along)), 20.0)
	for piece: Array in [[-18.0, 14.0, 36.0, 32.0, hull], [14.0, 22.0, 32.6, 30.0, stripe], [22.0, 66.0, 30.0, 7.0, hull]]:
		var ring := Solid.drum(nose + way * piece[0] - Vector3(0, piece[0] * 0.12, 0), nose + way * piece[1] - Vector3(0, piece[1] * 0.12, 0), piece[2], piece[3]).painted(piece[4])
		ring.sides = 9
		out.append(ring)
	out.append(Solid.block(nose + way * 32.0 + Vector3(0, 21, 0), Vector3(10, 5, 9), Basis(right, Vector3.UP, right.cross(Vector3.UP))).painted(Color("2c4a66")))
	for i in 2:
		out.append(_lamp(hoops[i + 1][3] - Vector3(0, 8, 0), AMBER, 3.4))
	return out


## Two old pipes on trestles from wall to wall.
static func _pipeline(site: Features.Site, rng: RandomNumberGenerator) -> Array[Solid]:
	var out: Array[Solid] = []
	var pipe := Color("6cb8ae")
	var rust := Color("b0704a")
	var high := rng.randf_range(112, 138)
	var from := -site.across * _meet(site, -1.0, high) + Vector3(0, high, 0)
	var to := site.across * _meet(site, 1.0, high) + Vector3(0, high, 0)
	for z: float in [-9.0, 9.0]:
		var one := Solid.bar(from + site.along * z, to + site.along * z, 6.0, 6.0).painted(pipe.darkened(0.12 if z > 0.0 else 0.0))
		one.sides = 8
		out.append(one)
	out.append(_beam(from + Vector3(0, -17, 0), to + Vector3(0, -17, 0), 2.4, rust))
	var last := -64.0
	for i in 8: # a zigzag of struts holds the pipes over the wide gap
		var next := -64.0 + (i + 1) * 16.0
		out.append(_beam(site.across * last + Vector3(0, high - (17.0 if i % 2 == 0 else 5.0), 0), site.across * next + Vector3(0, high - (5.0 if i % 2 == 0 else 17.0), 0), 1.5, rust))
		last = next
	for side: float in [-1.0, 1.0]:
		for aside: float in [66.0, 118.0]:
			var foot := site.ground(site.across * side * aside)
			if foot > high - 35.0:
				continue
			var head := site.across * side * aside + Vector3(0, high - 6.0, 0)
			for z: float in [-1.0, 1.0]:
				var stand := site.spot(side * aside, z * 32.0, -5.0)
				out.append(_beam(stand, head + site.along * z * 7.0, 3.2, rust))
			for t: float in [0.3, 0.62]:
				var wide := lerpf(32.0, 7.0, t)
				var level := site.across * side * aside + Vector3(0, lerpf(foot, high, t), 0)
				out.append(_beam(level - site.along * wide, level + site.along * wide, 1.8, rust))
			var joint := Solid.drum(head - site.across * 3.0 + Vector3(0, 6, 0) - site.along * 9.0, head + site.across * 3.0 + Vector3(0, 6, 0) - site.along * 9.0, 8.5, 8.5).painted(rust)
			joint.sides = 8
			out.append(joint)
		for z: float in [-1.0, 1.0]:
			out.append(_lamp(site.across * side * 62.0 + site.along * z * 14.0 + Vector3(0, high - 22.0, 0), AMBER, 3.2))
	return out


# Frost ----------------------------------------------------------------------------------------

## Two arches of ice, one behind the other, hung with icicles that part in the middle.
static func _ice_gate(site: Features.Site, rng: RandomNumberGenerator) -> Array[Solid]:
	var out: Array[Solid] = []
	var ice := Color("9fdcf2")
	var clear := Color("d2f4ff")
	for row in 2:
		var forward := row * 90.0 - 45.0
		var half := _room(site) * rng.randf_range(0.86, 1.0)
		var tall := rng.randf_range(128, 165) - row * 18.0
		var thick := rng.randf_range(9, 13)
		var last := Vector3.ZERO
		for i in 9:
			var t := i / 4.0 - 1.0
			var p := _spot(site, t * half, forward)
			p.y = lerpf(p.y - 10.0, tall, 1.0 - pow(absf(t), 2.8))
			if i > 0:
				out.append(Solid.bar(last, p, thick * (1.0 + 0.7 * absf(t - 0.25)), thick * (1.0 + 0.7 * absf(t))).painted(ice, 0.8, 0.12))
			last = p
		for i in 10:
			var t := (i + rng.randf_range(0.2, 0.8)) / 5.0 - 1.0
			t *= 0.86
			var top := _spot(site, t * half, forward)
			top.y = lerpf(0.0, tall, 1.0 - pow(absf(t), 2.8)) - thick * 0.6
			var long := rng.randf_range(12, 24) if absf(t) * half < 58.0 else rng.randf_range(40, 82)
			var drip := Solid.bar(top, top - Vector3(0, long, 0), clampf(long * 0.13, 2.5, 6.5), 0.4).painted(clear, 0.1, 0.35)
			drip.sides = 5
			out.append(drip)
	return out


## A listening station: a big dish on one side of the canyon, masts on the other.
static func _radar(site: Features.Site, rng: RandomNumberGenerator) -> Array[Solid]:
	var out: Array[Solid] = []
	var side := _side(rng)
	var white := Color("eef2f5")
	var orange := Color("e8662e")
	var grey := Color("66727f")
	var room := _room(site)
	var foot := _spot(site, side * (room - 22.0), 0.0)
	var head := foot + Vector3(0, 62, 0)
	out.append(Solid.drum(foot - Vector3(0, 8, 0), foot + Vector3(0, 14, 0), 19.0, 16.0).painted(grey))
	out.append(Solid.drum(foot + Vector3(0, 14, 0), head, 9.0, 6.0).painted(white))
	# Looks up the canyon and over the far wall
	var look := (-site.across * side * 0.55 + site.along * _side(rng) * 0.75 + Vector3(0, 0.62, 0)).normalized()
	var across := look.cross(Vector3.UP).normalized()
	var up := across.cross(look)
	var middle := head + look * 9.0
	for n in 8:
		var a := TAU * n / 8.0
		var arm := across * cos(a) + up * sin(a)
		var rim := (across * -sin(a) + up * cos(a))
		var from := middle + arm * 5.0
		var to := middle + arm * 45.0 + look * 17.0
		out.append(_plate(from, to, rim, 17.5, 1.0).painted(white if n % 2 else white.darkened(0.08)))
	for n in 3:
		var a := TAU * n / 3.0 + 0.5
		out.append(_beam(middle + (across * cos(a) + up * sin(a)) * 34.0 + look * 12.0, middle + look * 46.0, 1.1, orange))
	out.append(_lamp(middle + look * 46.0, RED, 4.0))
	# Masts with stripes and lamps
	for n in 2:
		var base := _spot(site, -side * (room - 26.0 + n * 14.0), n * 90.0 - 45.0, -4.0)
		var tall := rng.randf_range(120, 150)
		for level in 3:
			var stripe := Solid.bar(base + Vector3(0, tall * level / 3.0, 0), base + Vector3(0, tall * (level + 1) / 3.0, 0), 4.6 - level * 1.2, 3.4 - level * 1.2).painted(orange if level % 2 == 0 else white)
			stripe.sides = 4
			out.append(stripe)
		for level: float in [0.55, 0.85]:
			out.append(_beam(base + Vector3(0, tall * level, 0) - site.along * 13.0, base + Vector3(0, tall * level, 0) + site.along * 13.0, 1.0, grey))
		out.append(_lamp(base + Vector3(0, tall + 3.0, 0), RED, 3.6))
	# A dome and huts with lit windows
	var dome := _spot(site, side * (room - 14.0), 74.0, 5.0)
	var ball := Solid.ball(dome, 21.0).painted(white)
	ball.sides = 10
	out.append(ball)
	for n in 2:
		var hut := _spot(site, -side * (room - 12.0), n * 34.0 - 8.0, 6.0)
		out.append(Solid.block(hut, Vector3(9, 9, 13), _turned(site)).painted(orange if n else grey))
		out.append(Solid.block(hut + Vector3(0, 3, 0), Vector3(9.4, 1.6, 10), _turned(site)).painted(AMBER, 0.0, 0.9).soft())
	return out


# Highland ---------------------------------------------------------------------------------------

## Trees as tall as towers. The trunks are hard, the leaves are not.
static func _giant_trees(site: Features.Site, rng: RandomNumberGenerator) -> Array[Solid]:
	var out: Array[Solid] = []
	var bark := Color("946c4a")
	var leaves: Array[Color] = [Color("4f8a3c"), Color("6ba548"), Color("3f7638")]
	var side := _side(rng)
	for n in 3:
		var foot := _spot(site, side * rng.randf_range(72, 88), n * 105.0 - 105.0, -6.0)
		var inward := -site.across * side
		var tall := rng.randf_range(125, 155)
		var bend := foot + Vector3(0, tall * 0.55, 0) + inward * rng.randf_range(-8, 4) + site.along * rng.randf_range(-8, 8)
		var top := foot + Vector3(0, tall, 0) + inward * rng.randf_range(4, 14)
		out.append(Solid.bar(foot, bend, 12.0, 7.5).painted(bark, 0.8))
		out.append(Solid.bar(bend, top, 7.5, 3.0).painted(bark, 0.8))
		for i in 2: # roots
			var out_way := inward.rotated(Vector3.UP, i * 2.6 - 1.3 + rng.randf_range(-0.4, 0.4))
			out.append(Solid.bar(foot + Vector3(0, 22, 0), foot + out_way * 26.0, 6.0, 3.0).painted(bark, 0.8))
		var turn := rng.randf_range(-0.4, 0.4)
		for i in 3:
			var reach := inward.rotated(Vector3.UP, turn + i * TAU / 3.0)
			var start := bend.lerp(top, 0.1 + i * 0.22)
			var end := start + reach * (46.0 if i == 0 else 34.0) + Vector3(0, 26, 0)
			out.append(Solid.bar(start, end, 4.2, 2.0).painted(bark, 0.8))
			out.append(Solid.ball(end + Vector3(0, 6, 0), rng.randf_range(20, 26)).painted(leaves[(i + n) % 3], 1.0).soft())
		out.append(Solid.ball(top + Vector3(0, 8, 0), rng.randf_range(27, 33)).painted(leaves[n % 3].lightened(0.06), 1.0).soft())
		out.append(Solid.ball(bend.lerp(top, 0.65) - inward * 17.0, 20.0).painted(leaves[(n + 1) % 3], 1.0).soft())
		side = -side
	return out


## An old railway bridge of stone whose middle has fallen in.
static func _viaduct(site: Features.Site, rng: RandomNumberGenerator) -> Array[Solid]:
	var out: Array[Solid] = []
	var stone := Color("e2d6ba")
	var dark := Color("c2b494")
	var moss := Color("5f8f45")
	var high := rng.randf_range(116, 138)
	const SPAN := 58.0
	const FIRST := 68.0
	for side: float in [-1.0, 1.0]:
		for n in 3:
			var aside := FIRST + SPAN * n
			var foot := site.ground(site.across * side * aside)
			var pier := high - 32.0
			if foot < pier:
				out.append(Solid.block(site.across * side * aside + Vector3(0, (foot - 8.0 + pier) / 2.0, 0), Vector3(7.5, (pier - foot + 8.0) / 2.0, 11), _turned(site)).painted(stone, 0.22))
			if n == 2:
				continue
			# The arch to the next pier, and the road over it
			var last := Vector3.ZERO
			for i in 5:
				var a := PI * i / 4.0
				var p := site.across * side * (aside + SPAN / 2.0 - cos(a) * SPAN / 2.0) + Vector3(0, pier + sin(a) * 25.0, 0)
				if i > 0 and maxf(p.y, last.y) > site.ground(p):
					out.append(_plate(last, p, site.along, 10.0, 5.0).painted(dark, 0.2))
				last = p
			var from := site.across * side * (aside - 9.0) + Vector3(0, high, 0)
			var to := site.across * side * (aside + SPAN - 9.0) + Vector3(0, high, 0)
			out.append(_plate(from, to, site.along, 13.0, 4.5).painted(stone, 0.2))
			for z: float in [-1.0, 1.0]:
				var rail := Vector3(0, 7, 0) + site.along * z * 11.5
				out.append(_plate(from + rail, to + rail, site.along, 1.4, 3.0).painted(dark, 0.2))
		# The broken end and what fell from it
		var stub := site.across * side
		out.append(Solid.block(stub * (FIRST - 7.0) + Vector3(0, high - 13.0, 0), Vector3(8, 11, 9.5), _turned(site) * Basis(Vector3.BACK, side * 0.4)).painted(dark, 0.9))
		out.append(Solid.block(site.spot(side * rng.randf_range(30, 52), rng.randf_range(-30, 30), 3.0), Vector3(10, 7, 9), Basis.from_euler(Vector3(0.4, rng.randf() * TAU, 0.3))).painted(stone, 0.8))
		out.append(Solid.ball(stub * (FIRST + 4.0) + Vector3(0, high + 2.0, 0) + site.along * 8.0, 9.0).painted(moss, 1.0).soft())
		out.append(Solid.bar(stub * (FIRST + 30.0) + Vector3(0, high + 3.0, 0) - site.along * 12.0, stub * (FIRST + 30.0) + Vector3(0, high - 26.0, 0) - site.along * 13.0, 8.0, 2.0).painted(moss, 1.0).soft())
	return out


## Wind turbines, taking turns left and right.
static func _turbines(site: Features.Site, rng: RandomNumberGenerator) -> Array[Solid]:
	var out: Array[Solid] = []
	var white := Color("f1f3f2")
	var side := _side(rng)
	var front := site.along * _side(rng)
	for n in 3:
		var foot := _spot(site, side * (_room(site) * 0.5 + 24.0), n * 125.0 - 125.0, -5.0)
		var hub := Vector3(foot.x, foot.y + rng.randf_range(125, 145), foot.z)
		var tower := Solid.bar(foot, hub, 6.5, 3.6).painted(white)
		tower.sides = 8
		out.append(tower)
		out.append(Solid.block(hub - front * 3.0, Vector3(4.6, 4.6, 11), Basis(front.cross(Vector3.UP), Vector3.UP, -front)).painted(Color("c9d0d3")))
		var nose := hub + front * 11.0
		out.append(Solid.ball(nose, 5.5).painted(RED))
		var turn := rng.randf() * TAU
		var spinning := Solid.Motion.new()
		spinning.hub = nose
		spinning.axle = front
		spinning.spin = -rng.randf_range(0.9, 1.2) # clockwise, seen from the front
		for i in 3:
			var arm := Vector3.UP.rotated(front, turn + TAU * i / 3.0)
			var flat := arm.cross(front)
			# A blade: broad near the hub, slim and red at the tip
			out.append(_plate(nose + arm * 4.0, nose + arm * 34.0, flat, 3.8, 1.0).painted(white).moving(spinning))
			out.append(_plate(nose + arm * 34.0, nose + arm * 56.0, flat, 2.5, 0.8).painted(white).moving(spinning))
			out.append(_plate(nose + arm * 56.0, nose + arm * 65.0, flat, 1.7, 0.7).painted(RED).moving(spinning))
		out.append(_lamp(hub + Vector3(0, 7, 0), RED, 2.4))
		side = -side
	return out


# Dusk ----------------------------------------------------------------------------------------

## Clusters of glowing crystals growing out of both walls.
static func _crystals(site: Features.Site, rng: RandomNumberGenerator) -> Array[Solid]:
	var out: Array[Solid] = []
	var colors: Array[Color] = [Color("ff5fc4"), Color("9a6bff"), Color("4fd8ff")]
	var first := rng.randi() % 3
	for n in 4:
		var side := 1.0 if n % 2 else -1.0
		var root_ := _spot(site, side * (_room(site) + 6.0), n * 62.0 - 93.0 + rng.randf_range(-12, 12), -6.0)
		var color := colors[(first + n) % 3]
		for i in 6:
			var big := i < 2
			var way := (-site.across * side * rng.randf_range(0.15, 0.55) + site.along * ((i % 3) - 1.0) * rng.randf_range(0.25, 0.55) + Vector3.UP * rng.randf_range(0.7, 1.0)).normalized()
			var foot := root_ + site.along * ((i % 3) - 1.0) * 14.0 - site.across * side * (0.0 if big else rng.randf_range(4, 20))
			var long := rng.randf_range(85, 130) if big else rng.randf_range(28, 55)
			var inward := -(way * long).dot(site.across * side)
			if inward > 52.0: # the middle stays open
				long *= 52.0 / inward
			var thick := long * rng.randf_range(0.10, 0.13) + 1.5
			var tone := color.lightened(rng.randf_range(0.0, 0.18))
			var shoulder := foot + way * long * 0.78
			var stem := Solid.bar(foot, shoulder, thick * 0.8, thick).painted(tone, 0.0, 0.45)
			stem.sides = 6
			var point := Solid.bar(shoulder, foot + way * long, thick, 0.3).painted(tone.lightened(0.25), 0.0, 0.5)
			point.sides = 6
			out.append_array([stem, point] as Array[Solid])
	return out


## Islands of rock that hang in the air, with lights beneath, left and right of the way.
static func _floaters(site: Features.Site, rng: RandomNumberGenerator) -> Array[Solid]:
	var out: Array[Solid] = []
	var rock := Color("8f6a9c")
	var moss := Color("d9a0b8")
	var side := _side(rng)
	for n in 9:
		var size := rng.randf_range(13, 27)
		var aside := side * (50.0 + size + rng.randf_range(0, 22))
		var up := rng.randf_range(62, 150)
		if n == 4: # the largest hangs over the middle
			size = 34.0
			aside = 0.0
			up = 212.0
		var p := _spot(site, aside, n * 41.0 - 164.0)
		p.y = maxf(p.y + size * 2.0, up)
		out.append(Solid.drum(p, p - Vector3(rng.randf_range(-4, 4), size * 1.5, rng.randf_range(-4, 4)), size, size * 0.3).painted(rock.lightened(rng.randf_range(0.0, 0.15)), 1.0))
		out.append(Solid.drum(p, p + Vector3(0, size * 0.22, 0), size * 0.99, size * 0.6).painted(moss, 0.4)) # what grows on top
		var tip := p - Vector3(0, size * 1.45, 0)
		var gem := Solid.bar(tip, tip - Vector3(0, size * 1.1, 0), size * 0.32, 0.3).painted(CYAN if n % 2 else Color("ff7ad0"), 0.0, 0.6)
		gem.sides = 5
		out.append(gem)
		if n % 2 == 0: # what is left of a temple
			for i in 2:
				var stand := p + Vector3(size * (i - 0.5) * 0.6, size * 0.15, size * 0.1)
				out.append(Solid.block(stand + Vector3(0, 8.0 - i * 3.0, 0), Vector3(2.4, 9.0 - i * 3.0, 2.4)).painted(Color("e6c6b4"), 0.2))
		side = -side
	return out


## A ring of stone from another age, still lit. Fly through it.
static func _ring_gate(site: Features.Site, rng: RandomNumberGenerator) -> Array[Solid]:
	var out: Array[Solid] = []
	var stone := Color("9a7cb4")
	var pale := Color("dcbcd8")
	var light := CYAN if rng.randf() < 0.6 else Color("ffc46a")
	var size := 84.0 if site.room > 0.0 else 112.0
	var middle := Vector3(0, size - 8.0, 0)
	var turned := site.across.rotated(Vector3.UP, rng.randf_range(-0.2, 0.2))
	var way := turned.cross(Vector3.UP)
	const COUNT := 14
	for n in COUNT:
		var a := TAU * n / COUNT - PI / 2.0
		var b := TAU * (n + 1) / COUNT - PI / 2.0
		var from := middle + (turned * cos(a) + Vector3.UP * sin(a)) * size
		var to := middle + (turned * cos(b) + Vector3.UP * sin(b)) * size
		if n != 8: # one stone is missing
			out.append(_plate(from.lerp(to, 0.02), from.lerp(to, 0.98), way, 11.0, 7.5).painted(stone if n % 2 else pale.lerp(stone, 0.4), 0.2))
			var inner := (middle - (from + to) / 2.0).normalized() * 7.8
			out.append(_plate(from.lerp(to, 0.12) + inner, from.lerp(to, 0.88) + inner, way, 4.0, 1.0).painted(light, 0.0, 1.0))
	for side: float in [-1.0, 1.0]:
		var foot := turned * side * (size * 0.86)
		foot.y = site.ground(foot)
		out.append(Solid.block(foot + Vector3(0, 8, 0), Vector3(19, 18, 21), Basis(turned, Vector3.UP, way * -1.0)).painted(stone, 0.2))
		out.append(Solid.block(foot + turned * side * 8.0 + Vector3(0, 30, 0), Vector3(11, 12, 15), Basis(turned, Vector3.UP, way * -1.0)).painted(pale, 0.2))
		for z: float in [-1.0, 1.0]: # lit posts before and behind it show the way
			var post := _spot(site, side * 66.0, z * 90.0, -4.0)
			out.append(Solid.block(post + Vector3(0, 16, 0), Vector3(4, 20, 4), Basis(turned, Vector3.UP, way * -1.0)).painted(stone, 0.2))
			out.append(_lamp(post + Vector3(0, 41, 0), light, 4.0))
	return out


# Ash -----------------------------------------------------------------------------------------------

## A refinery astride the canyon. The way through is under its deck.
static func _refinery(site: Features.Site, rng: RandomNumberGenerator) -> Array[Solid]:
	var out: Array[Solid] = []
	var steel := Color("7d8794")
	var yellow := Color("e6a52c")
	var tank := Color("b9bcc0")
	var turned := _turned(site)
	var high := rng.randf_range(122, 140)
	var side := _side(rng)
	for s: float in [-1.0, 1.0]:
		for z: float in [-15.0, 15.0]:
			var foot := site.spot(s * 72.0, z, -6.0)
			out.append(_beam(foot, Vector3(foot.x, high, foot.z), 3.4, yellow))
		for i in 3:
			var low := site.across * s * 72.0 + Vector3(0, 4.0 + i * 40.0, 0)
			var flip := 15.0 if i % 2 else -15.0
			out.append(_beam(low + site.along * flip, low - site.along * flip + Vector3(0, 38, 0), 1.7, steel))
		for z: float in [-1.0, 1.0]: # lights up the legs and below the deck
			out.append(Solid.block(site.across * s * 67.6 + site.along * z * 15.0 + Vector3(0, high * 0.55, 0), Vector3(0.9, high * 0.36, 1.4), turned).painted(AMBER, 0.0, 1.0).soft())
	out.append(Solid.block(Vector3(0, high + 4.0, 0), Vector3(96, 5, 19), turned).painted(steel))
	for z: float in [-1.0, 1.0]:
		out.append(Solid.block(site.along * z * 19.6 + Vector3(0, high + 3.0, 0), Vector3(58, 1.4, 0.8), turned).painted(AMBER, 0.0, 1.0).soft())
		out.append(_beam(site.along * z * 17.0 - site.across * 94.0 + Vector3(0, high + 15.0, 0), site.along * z * 17.0 + site.across * 94.0 + Vector3(0, high + 15.0, 0), 1.4, yellow))
	out.append(Solid.block(site.across * side * -34.0 + Vector3(0, high + 18.0, 0), Vector3(20, 10, 13), turned).painted(tank))
	out.append(Solid.block(site.across * side * -34.0 + Vector3(0, high + 21.0, 0), Vector3(17, 2.4, 13.5), turned).painted(Color("ffd890"), 0.0, 0.9).soft())
	for n in 2: # chimneys with gas burning off
		var stack := site.across * side * (28.0 + n * 28.0) + Vector3(0, high + 8.0, 0)
		var tall := 58.0 - n * 16.0
		var pipe := Solid.bar(stack, stack + Vector3(0, tall, 0), 5.5, 4.0).painted(steel.darkened(0.25))
		pipe.sides = 8
		out.append(pipe)
		var flame := Solid.bar(stack + Vector3(0, tall, 0), stack + Vector3(0, tall + 20.0, 0) + site.across * 7.0, 5.0, 0.6).painted(LAVA.lightened(0.15), 0.4, 1.0).soft()
		flame.sides = 6
		out.append(flame)
	for n in 3: # tanks at the foot of the wall, tied to the deck
		var foot := _spot(site, side * (_room(site) + 4.0), n * 52.0 - 52.0, -8.0)
		var round_ := Solid.drum(foot, foot + Vector3(0, 48.0 + n % 2 * 16.0, 0), 20.0, 20.0).painted(tank.darkened(0.1 * (n % 2)))
		round_.sides = 12
		out.append(round_)
	var bend := site.across * side * 96.0 + Vector3(0, high + 2.0, 0)
	var feed := _spot(site, side * (_room(site) + 4.0), 0.0, 50.0)
	out.append(Solid.bar(feed, bend, 3.6, 3.6).painted(yellow))
	return out


## Six-sided columns like organ pipes on both sides, with lava running down between them.
static func _basalt(site: Features.Site, rng: RandomNumberGenerator) -> Array[Solid]:
	var out: Array[Solid] = []
	var dark := Color("807a8a")
	for side: float in [-1.0, 1.0]:
		var crest := rng.randf_range(-50, 50)
		for row in 2:
			for n in 7:
				var forward := (n - 3.0 + row * 0.5) * 23.0
				var foot := _spot(site, side * (69.0 + row * 20.0), forward, -8.0)
				var tall := (62.0 + row * 72.0) * (1.0 - absf(forward - crest) / 260.0) + rng.randf_range(-14, 14)
				if row == 0:
					tall *= 0.45 + 0.55 * absf(sin(n * 1.7 + crest))
				var column := Solid.drum(foot, foot + Vector3(0, tall + 8.0, 0), 13.0, 12.6).painted(dark.lightened(rng.randf_range(0.0, 0.12)), 0.2)
				column.sides = 6
				out.append(column)
		# A lava fall over the front columns, and its glow in the cracks
		var at := crest * 0.6
		var spring := _spot(site, side * 88.0, at)
		spring.y = 136.0
		var ledge := _spot(site, side * 56.0, at)
		ledge.y = 62.0
		var foot := _spot(site, side * 53.0, at, -3.0)
		out.append(_plate(spring, ledge, site.along, 9.0, 3.0).painted(LAVA, 0.0, 0.95).soft())
		out.append(_plate(ledge, foot, site.along, 11.0, 3.0).painted(LAVA.lightened(0.15), 0.0, 1.0).soft())
		for n in 6:
			var crack := _spot(site, side * 60.0, (n - 2.5) * 23.0)
			out.append(Solid.block(crack + Vector3(0, 10, 0), Vector3(1.6, 14.0 + 9.0 * (n % 3), 3.0), _turned(site)).painted(LAVA, 0.0, 0.9).soft())
	return out


## A spire that is splitting open around a core of lava.
static func _lava_spire(site: Features.Site, rng: RandomNumberGenerator) -> Array[Solid]:
	var out: Array[Solid] = []
	var side := _side(rng)
	var crust := Color("79717e")
	for n in 2: # and a small one on the other side, further on
		var size := 1.0 if n == 0 else 0.55
		var foot := _spot(site, side * (_room(site) - 38.0 * size), n * 130.0 - 50.0, -6.0)
		var tall := rng.randf_range(150, 185) * size
		var tip := foot + Vector3(0, tall, 0) + site.across * rng.randf_range(-6, 6)
		out.append(Solid.bar(foot, tip - Vector3(0, tall * 0.12, 0), 25.0 * size, 5.0 * size).painted(LAVA.lightened(0.08), 0.5, 0.95))
		for i in 5:
			var a := TAU * i / 5.0 + rng.randf_range(-0.12, 0.12)
			var out_way := site.across.rotated(Vector3.UP, a)
			var knee := foot + out_way * 18.0 * size + Vector3(0, tall * 0.42, 0)
			out.append(Solid.bar(foot + out_way * 27.0 * size, knee, 14.0 * size, 9.5 * size).painted(crust, 1.0))
			out.append(Solid.bar(knee, tip.lerp(foot, 0.12) + out_way * (7.0 + i % 2 * 6.0) * size + Vector3(0, tall * (i % 3) * 0.08, 0), 9.5 * size, 1.5).painted(crust.lightened(0.06), 1.0))
		for i in 4: # sparks on their way up
			out.append(_lamp(tip + Vector3(rng.randf_range(-12, 12), 6.0 + i * 11.0, rng.randf_range(-12, 12)) * Vector3(size, 1, size), LAVA.lightened(0.1 * i), 2.8 - i * 0.45))
		side = -side
	return out


# Anywhere ------------------------------------------------------------------------------------------

## Pylons of an old race course, in pairs. Between each pair is the way.
static func _pylons(site: Features.Site, rng: RandomNumberGenerator) -> Array[Solid]:
	var out: Array[Solid] = []
	var red := Color("e2432f")
	var white := Color("f4f1ea")
	for n in 3:
		var tall := rng.randf_range(78, 92)
		var tops: Array[Vector3] = []
		for side: float in [-1.0, 1.0]:
			var foot := _spot(site, side * 68.0, n * 140.0 - 140.0, -5.0)
			var last := foot
			var lean := site.across * side * 11.0
			for level in 4:
				var t := (level + 1) / 4.0
				var next := foot + Vector3(0, tall * t, 0) + lean * t * t
				var piece := Solid.bar(last, next, 7.5 - level * 1.3, 6.2 - level * 1.3).painted(red if level % 2 == 0 else white)
				piece.sides = 6
				out.append(piece)
				last = next
			tops.append(last)
			out.append(_lamp(last + Vector3(0, 4, 0), CYAN if side > 0.0 else AMBER, 4.4))
		if n == 1: # the start banner; its rope is too thin to crash into fairly
			out.append(_beam(tops[0], tops[1], 0.8, Color("4a4d57")).soft())
			for i in 5:
				var at := tops[0].lerp(tops[1], (i + 1.0) / 6.0)
				out.append(Solid.block(at - Vector3(0, 8, 0), Vector3(8.5, 7, 0.5), _turned(site)).painted(red if i % 2 else white).soft())
	return out
