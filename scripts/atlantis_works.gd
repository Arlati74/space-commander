class_name AtlantisWorks
extends StationWorks
## The machines and monuments of the drowned city, from solid parts. As on the battle
## station every kind is one function, Planets lists them with weights, and each leaves
## a way through a canal at least 90 m wide or high whatever its moving parts do. The
## last ones stand in the glass tunnel under the sea and leave half of it open.

const MARBLE := Color("efe9dc")
const SHADE := Color("cfc7ba")
const SAND := Color("d9c3a0")
const GOLD := Color("e8b54a")
const BRONZE := Color("b07a3e")
const PATINA := Color("4fae9f")
const LAPIS := Color("2f5fa8")
const CLOTH := Color("fbf3e4")
const LEAF := Color("6fae4e")
const CRYSTAL := Color("4fd8ff")
const SUN := Color("ffd977")
const FOAM := Color("e9fbf7")
const SEA := Color("2fb6bd")
## What things are made of, for the shaders. Everything else is marble.
const STUFF := {CLOTH: 0, GOLD: 3, BRONZE: 3, PATINA: 3, LAPIS: 0, LEAF: 5, SEA: 4, FOAM: 4}


# Tools --------------------------------------------------------------------------------------

## A ring of bars. `flat` lays it level; otherwise it stands across the way.
func _ring(middle: Vector3, radius: float, thick: float, color := GOLD, n := 12, level := false, how: Solid.Motion = null, glow := 0.0) -> void:
	for k in n:
		var spots: Array[Vector3] = []
		for turn: float in [TAU * k / n, TAU * (k + 1) / n]:
			var way := Vector3(cos(turn), 0, sin(turn)) if level else Vector3(cos(turn), sin(turn), 0)
			spots.append(middle + way * radius)
		var s := _pipe(spots[0], spots[1], thick, color, glow)
		s.sides = 6
		s.buried = 4 # inside the next ones, but for a slit
		if glow > 0.0:
			s.soft()
		if how:
			s.moving(how)


## A column with its foot and head.
func _column(aside: float, low: float, high: float, forward: float, radius: float, how: Solid.Motion = null) -> void:
	var made: Array[Solid] = [_pipe(Vector3(aside, low, forward), Vector3(aside, high, forward), radius, MARBLE, 0.0, radius * 0.84).with_buried(3),
		_box(aside, low + radius * 0.4, forward, Vector3(radius * 1.35, radius * 0.5, radius * 1.35), SHADE),
		_box(aside, high - radius * 0.3, forward, Vector3(radius * 1.35, radius * 0.4, radius * 1.35), MARBLE),
		_pipe(Vector3(aside, high - radius * 1.3, forward), Vector3(aside, high - radius * 0.8, forward), radius * 1.02, GOLD).with_buried(4)]
	if how:
		for s in made:
			s.moving(how)


## Two sloping slabs, a low triangle between wall and wall.
func _gable(low: float, half: float, tall: float, forward: float, deep: float, color := MARBLE) -> void:
	var slope := atan2(tall, half)
	for side: float in [-1.0, 1.0]:
		var s := _box(side * half * 0.5, low + tall * 0.5, forward, Vector3(sqrt(half * half + tall * tall) * 0.5 + 2.0, 5, deep), color)
		s.basis = _turn(forward) * Basis(Vector3.BACK, -side * slope)
	for n in 4: # the wall under it
		var x := half * (n + 0.5) / 4.0
		var up := tall * (1.0 - (n + 1.0) / 4.0)
		if up > 1.0:
			for side: float in [-1.0, 1.0]:
				_box(side * x, low + up * 0.5, forward, Vector3(half / 8.0 + 0.1, up * 0.5, deep * 0.7), SHADE)


func _spin(middle: Vector3, axle: Vector3, pace: float, phase := -1.0) -> Solid.Motion:
	var m := Solid.Motion.new()
	m.hub = _spot(middle.x, middle.y, middle.z)
	m.axle = (_turn(middle.z) * axle).normalized()
	m.spin = pace
	m.phase = rng.randf() * TAU if phase < 0.0 else phase
	return m


func _swing(middle: Vector3, axle: Vector3, far: float, pace: float, phase: float) -> Solid.Motion:
	var m := _spin(middle, axle, 0.0, phase)
	m.swing = far
	m.pace = pace
	return m


## Light that flashes: the beam itself, or with `charge` the glow that swells before it.
func _flash(middle: Vector3, line: Vector3, beat: float, phase: float, charge := false) -> Solid.Motion:
	var m := Solid.Motion.new()
	m.hub = _spot(middle.x, middle.y, middle.z)
	m.turned = _turn(middle.z)
	m.axle = line
	m.beat = beat
	m.phase = phase
	m.charge = charge
	return m


## A person in stone or metal, `size` metres tall, looking against the way. Not its arms.
func _person(aside: float, low: float, forward: float, size: float, color := MARBLE) -> void:
	var u := size / 10.0
	var first := parts.size()
	for side: float in [-1.0, 1.0]:
		_pipe(Vector3(aside + side * u * 0.75, low, forward), Vector3(aside + side * u * 0.7, low + u * 4.4, forward), u * 0.62, color, 0.0, u * 0.8)
		_box(aside + side * u * 0.75, low + u * 0.25, forward - u * 0.4, Vector3(u * 0.6, u * 0.3, u * 1.1), color)
	_pipe(Vector3(aside, low + u * 2.6, forward), Vector3(aside, low + u * 4.8, forward), u * 1.75, SHADE, 0.0, u * 1.25)
	_pipe(Vector3(aside, low + u * 4.7, forward), Vector3(aside, low + u * 7.6, forward), u * 1.2, color, 0.0, u * 1.75)
	_pipe(Vector3(aside, low + u * 4.6, forward), Vector3(aside, low + u * 5.0, forward), u * 1.35, GOLD)
	for side: float in [-1.0, 1.0]:
		parts.append(Solid.ball(_spot(aside + side * u * 1.85, low + u * 7.35, forward), u * 0.72).painted(GOLD))
	_pipe(Vector3(aside, low + u * 7.5, forward), Vector3(aside, low + u * 8.3, forward), u * 0.55, color)
	var head := Solid.ball(_spot(aside, low + u * 8.95, forward), u * 0.95).painted(color)
	head.sides = 10
	parts.append(head)
	_pipe(Vector3(aside, low + u * 7.7, forward - u * 0.55), Vector3(aside, low + u * 8.6, forward - u * 0.6), u * 0.35, SHADE, 0.0, u * 0.62)
	_pipe(Vector3(aside, low + u * 9.3, forward), Vector3(aside, low + u * 9.65, forward), u * 1.02, GOLD, 0.0, u * 1.1)
	for k in 5:
		var a := PI * k / 4.0
		_pipe(Vector3(aside + cos(a) * u, low + u * 9.6, forward - sin(a) * u), Vector3(aside + cos(a) * u * 1.25, low + u * 10.5, forward - sin(a) * u * 1.25), u * 0.16, GOLD, 0.0, u * 0.05)
	for n in range(first, parts.size()): # one limb hides the end of the next
		parts[n].buried = 4


## Water that falls. Fly through it.
func _falls(aside: float, high: float, low: float, forward: float, half: float) -> void:
	var s := _box(aside, (high + low) * 0.5, forward, Vector3(half, (high - low) * 0.5, 1.2), FOAM).soft()
	s.rough = 3.0 # drawn by the shader for falling water
	parts.append(Solid.ball(_spot(aside, low + 2.0, forward), half * 0.4).painted(FOAM).soft())


func _vine(aside: float, high: float, forward: float, long: float) -> void:
	_pipe(Vector3(aside, high, forward), Vector3(aside, high - long, forward), 2.6, LEAF, 0.0, 0.7).soft()


func _bush(aside: float, up: float, forward: float, radius: float) -> void:
	parts.append(Solid.ball(_spot(aside, up, forward), radius).painted(LEAF).soft())


# In the canals ------------------------------------------------------------------------------

## Bronze gears as tall as houses at both walls, turning against each other.
func _gears() -> void:
	var pace := rng.randf_range(0.28, 0.45) * _coin()
	for n in 4:
		var side := -1.0 if n % 2 else 1.0
		var f := (n - 1.5) * 105.0
		var r := rng.randf_range(70, 88)
		var up := rng.randf_range(70, 150)
		var x := side * (room + 6.0)
		var hub := Vector3(x, up, f)
		var how := _spin(hub, Vector3.BACK, pace * side * 80.0 / r)
		var color: Color = [BRONZE, GOLD, PATINA][rng.randi() % 3]
		_ring(hub, r, 7.0, color, 14, false, how)
		_ring(hub, r * 0.5, 4.0, GOLD, 10, false, how)
		for k in 14: # teeth
			var way := Vector3.UP.rotated(Vector3.BACK, TAU * (k + 0.5) / 14.0)
			var tooth := _box(x + way.x * (r + 9.0), up + way.y * (r + 9.0), f, Vector3(6, 7, 8), color).moving(how)
			tooth.basis = _turn(f) * Basis(Vector3.BACK, TAU * (k + 0.5) / 14.0)
		for k in 6:
			var way := Vector3.UP.rotated(Vector3.BACK, TAU * k / 6.0)
			_pipe(hub + way * 10.0, hub + way * r, 4.0, color).moving(how)
		_pipe(hub - Vector3(0, 0, 14), hub + Vector3(0, 0, 14), 14, GOLD)
		_pipe(hub - Vector3(0, 0, 16), hub + Vector3(0, 0, 16), 7, CRYSTAL, 1.0)
		_box(side * (room + 2.0), up, f, Vector3(10, 22, 18), MARBLE)


## Golden rings hung over the water that keep turning. Thread them when they open.
func _ring_gates() -> void:
	var side := _coin()
	for n in 3:
		var f := (n - 1) * 150.0
		var r := 50.0
		var x := side * (room - r - 14.0)
		var up := rng.randf_range(82, 150)
		side = -side
		var how := _spin(Vector3(x, up, f), Vector3.UP, rng.randf_range(0.7, 1.1) * _coin())
		_ring(Vector3(x, up, f), r, 5.0, GOLD, 14, false, how)
		_ring(Vector3(x, up, f), r - 6.0, 1.4, CRYSTAL, 14, false, how, 1.0)
		for k: float in [-1.0, 1.0]:
			parts.append(Solid.ball(_spot(x, up + k * (r + 6.0), f), 8.0).painted(LAPIS))
		_pipe(Vector3(x, -6, f), Vector3(x, up - r - 8.0, f), 7, MARBLE, 0.0, 4)
		_pipe(Vector3(x, 0, f), Vector3(x, 7, f), 17, SHADE, 0.0, 13)


## Columns that rise out of the water and sink again, one after another.
func _colonnade() -> void:
	var pace := rng.randf_range(0.9, 1.25)
	var phase := rng.randf() * TAU
	for n in 7:
		var f := (n - 3) * 62.0
		for side: float in [-1.0, 1.0]:
			var how := _slide(0, 68, 0, pace, phase + n * 0.75 + (PI if side > 0.0 else 0.0))
			var x := side * (room * 0.36)
			_column(x, -150, 96, f, 11, how)
			_ring(Vector3(x, 101, f), 9.0, 1.6, CRYSTAL, 6, true, how, 1.0)
			_ring(Vector3(x, 0.8, f), 17.0, 2.4, GOLD, 8, true)


## Blades that swing from arches across the canal.
func _pendulums() -> void:
	var phase := rng.randf() * TAU
	var pace := rng.randf_range(0.95, 1.3)
	for n in 3:
		var f := (n - 1) * 140.0
		for side: float in [-1.0, 1.0]:
			_column(side * (room - 9.0), -8, 216, f, 11)
		_box(0, 224, f, Vector3(wall, 10, 13), MARBLE)
		_box(0, 236, f, Vector3(wall, 3, 16), GOLD)
		var how := _swing(Vector3(0, 214, f), Vector3.BACK, 0.62, pace, phase + n * 1.6)
		_pipe(Vector3(0, 214, f), Vector3(0, 84, f), 2.6, BRONZE).moving(how)
		var disc := _pipe(Vector3(0, 66, f - 4.0), Vector3(0, 66, f + 4.0), 27, GOLD).moving(how)
		disc.sides = 14
		_pipe(Vector3(0, 66, f - 5.5), Vector3(0, 66, f + 5.5), 11, CRYSTAL, 1.0).moving(how)
		var edge := _box(0, 38, f, Vector3(15, 5, 2.4), PATINA).moving(how)
		edge.rough = 0.0
		_pipe(Vector3(0, 214, f - 15.0), Vector3(0, 214, f + 15.0), 8, GOLD)


## Bronze doors that open and close in a steady rhythm.
func _great_doors() -> void:
	var pace := rng.randf_range(0.7, 1.0)
	var travel := minf(58.0, room - 62.0)
	for n in 2:
		var f := (n - 0.5) * 190.0
		var phase := n * PI * 0.5
		for side: float in [-1.0, 1.0]:
			var how := _slide(side * travel * 0.5, 0, 0, pace, phase)
			var from := side * (56.0 + travel * 0.5)
			var to := side * (wall + travel * 0.5)
			_slab(minf(from, to), maxf(from, to), -6, 204, f, 8, BRONZE).moving(how)
			_box(from + side * 5.0, 100, f, Vector3(6, 104, 11), GOLD).moving(how)
			for up: float in [40.0, 100.0, 160.0]:
				_pipe(Vector3(from + side * 34.0, up, f - 10.0), Vector3(from + side * 34.0, up, f + 10.0), 17, PATINA).moving(how)
				_pipe(Vector3(from + side * 34.0, up, f - 11.5), Vector3(from + side * 34.0, up, f + 11.5), 7, CRYSTAL, 1.0).moving(how)
			_column(side * (room - 8.0), -8, 208, f - 26.0, 10)
			_column(side * (room - 8.0), -8, 208, f + 26.0, 10)
		_box(0, 216, f, Vector3(wall, 9, 38), MARBLE)
		_box(0, 227, f, Vector3(wall, 3, 41), GOLD)


## A giant who stands astride the canal and sweeps a trident across it.
func _colossus() -> void:
	var side := _coin()
	var x := side * (room - 40.0)
	_box(x, 4, 0, Vector3(38, 12, 38), SHADE)
	_box(x, 18, 0, Vector3(30, 4, 30), GOLD)
	_person(x, 20, 0, 190)
	# The arm on the wall's side rests; the other one sweeps, low to high
	_pipe(Vector3(x + side * 35.0, 160, 0), Vector3(x + side * 42.0, 95, -8), 11, MARBLE, 0.0, 9)
	var how := _swing(Vector3(x - side * 34.0, 160, 0), Vector3.BACK, 0.75, rng.randf_range(0.5, 0.7), rng.randf() * TAU)
	var hand := Vector3(x - side * 74.0, 118, -4)
	_pipe(Vector3(x - side * 34.0, 160, 0), hand, 11, MARBLE, 0.0, 8).moving(how)
	parts.append(Solid.ball(_spot(hand.x, hand.y, hand.z), 10.0).painted(GOLD).moving(how))
	var far := hand + Vector3(-side * 46.0, -42, 0)
	_pipe(hand + Vector3(side * 26.0, 24, 0), far, 3.0, GOLD).moving(how)
	var way := (far - hand).normalized()
	var over := Vector3(-way.y, way.x, 0)
	_pipe(far - over * 15.0, far + over * 15.0, 3, GOLD).moving(how)
	for k: float in [-1.0, 0.0, 1.0]:
		_pipe(far + over * 14.0 * k, far + over * 14.0 * k + way * 24.0, 2.8, SUN, 1.0, 0.5).moving(how)


## A hall of columns with a roof of glass.
func _hall() -> void:
	var up := rng.randf_range(136, 160)
	for n in 7:
		var f := (n - 3) * 60.0
		for side: float in [-1.0, 1.0]:
			_column(side * (room - 26.0), -8, up, f, 9)
			_box(side * (room - 8.0), up + 5.0, f, Vector3(24, 6, 12), MARBLE)
		_box(0, up + 7.0, f, Vector3(wall, 5, 4), GOLD)
	for side: float in [-1.0, 1.0]:
		for n in 4:
			_box(side * (room - 26.0), up + 6.0, (n - 1.5) * 98.0, Vector3(9, 7, 49.5), MARBLE)
			_light(side * (room - 26.0), up - 1.6, (n - 1.5) * 98.0, Vector3(1.6, 0.8, 46), CRYSTAL)
			_box(side * room * 0.4, up + 9.0, (n - 1.5) * 98.0, Vector3(1.4, 2.4, 49.5), GOLD)
	for n in 6: # the panes
		var pane := _box(0, up + 9.0, (n - 2.5) * 60.0, Vector3(room - 14.0, 0.8, 28), CRYSTAL)
		pane.rough = 2.0
	for f: float in [-196.0, 196.0]:
		_gable(up + 12.0, room, 54, f, 8)
		_pipe(Vector3(0, up + 30.0, f - 10.0), Vector3(0, up + 30.0, f + 10.0), 13, SUN, 1.0)


## Arches that carry water across, and lose a lot of it.
func _aqueduct() -> void:
	for n in 2:
		var f := (n - 0.5) * 190.0
		var up := 150.0 + 28.0 * n
		var gap := room * 2.0 / 3.0
		for k in 4:
			var x := (k - 1.5) * gap
			if k in [1, 2] and (n == 1 or gap < 90.0): # one wide arch, and always where the canal is narrow
				continue
			_box(x, up * 0.5 - 6.0, f, Vector3(9, up * 0.5 + 2.0, 15), MARBLE)
			_box(x, 4, f, Vector3(14, 9, 20), SHADE)
			_box(x, up - 24.0, f, Vector3(13, 4, 18), GOLD)
			for side: float in [-1.0, 1.0]:
				var brace := _box(x + side * 17.0, up - 10.0, f, Vector3(14, 4, 13), MARBLE)
				brace.basis = _turn(f) * Basis(Vector3.BACK, side * 0.8)
		_box(0, up + 6.0, f, Vector3(wall, 9, 19), MARBLE)
		_box(0, up + 17.0, f - 17.0, Vector3(wall, 4, 2.5), GOLD)
		_box(0, up + 17.0, f + 17.0, Vector3(wall, 4, 2.5), GOLD)
		_box(0, up + 16.2, f, Vector3(wall, 1.5, 15), SEA).soft()
		for k in 3 if n == 0 else 2:
			_falls((k - 1.0) * gap if n == 0 else (k - 0.5) * gap * 1.3, up + 17.0, 0, f - 20.5, 11)


## Towers with a crystal that charges, then throws a beam of light across to its twin.
## A golden line on the water shows where. They fire one after another.
func _oracles() -> void:
	var beat := rng.randf_range(2.0, 2.5)
	var start := rng.randf()
	var levels := [52.0, 104.0, 156.0]
	for n in 5:
		var f := (n - 2) * 84.0
		var phase := start - n * 0.2
		var x := room - 13.0
		for side: float in [-1.0, 1.0]:
			_box(side * x, 5, f, Vector3(13, 10, 13), SHADE)
			_pipe(Vector3(side * x, 8, f), Vector3(side * x, 184, f), 9, MARBLE, 0.0, 6)
			_pipe(Vector3(side * x, 184, f), Vector3(side * x, 204, f), 7, GOLD, 0.0, 1)
		_light(0, 0.9, f, Vector3(x, 0.5, 2.2), SUN)
		var pair := [levels[n % 3], levels[(n + 1) % 3]] if n % 2 else [levels[(n + 1) % 3]]
		for up: float in pair:
			for side: float in [-1.0, 1.0]:
				_ring(Vector3(side * (x - 8.0), up, f), 9.0, 1.8, GOLD, 8, false)
				var eye := Solid.ball(_spot(side * (x - 10.0), up, f), 10.0).painted(CRYSTAL, 0.0, 1.0).soft().moving(_flash(Vector3(side * (x - 10.0), up, f), Vector3.UP, beat, phase, true))
				eye.sides = 8
				parts.append(eye)
			var beam := _pipe(Vector3(-x + 8.0, up, f), Vector3(x - 8.0, up, f), 4.0, SUN, 1.0).soft().moving(_flash(Vector3(0, up, f), Vector3.RIGHT, beat, phase))
			beam.burns = true


## Islands that float, with gardens on top and water running off.
func _islands() -> void:
	var side := _coin()
	for n in 4:
		var f := (n - 1.5) * 112.0
		var r := rng.randf_range(32, 42)
		var x := side * rng.randf_range(room * 0.38, room - r)
		var up := rng.randf_range(78, 165)
		side = -side
		var how := _slide(0, rng.randf_range(9, 16), 0, rng.randf_range(0.5, 0.8), rng.randf() * TAU)
		_pipe(Vector3(x, up - r * 1.15, f), Vector3(x, up, f), r * 0.18, SAND, 0.0, r).moving(how)
		_pipe(Vector3(x, up, f), Vector3(x, up + 5.0, f), r * 1.04, LEAF, 0.0, r * 0.98).moving(how)
		_pipe(Vector3(x, up - 3.0, f), Vector3(x, up + 1.0, f), r * 1.07, MARBLE).moving(how)
		parts.append(Solid.ball(_spot(x, up - r * 1.2, f), 7.0).painted(CRYSTAL, 0.0, 1.0).moving(how))
		for k in 6: # a little round temple
			var a := TAU * k / 6.0
			_pipe(Vector3(x + cos(a) * 12.0, up + 4.0, f + sin(a) * 12.0), Vector3(x + cos(a) * 12.0, up + 24.0, f + sin(a) * 12.0), 1.9, MARBLE).moving(how)
		_pipe(Vector3(x, up + 24.0, f), Vector3(x, up + 27.0, f), 16, MARBLE).moving(how)
		_pipe(Vector3(x, up + 27.0, f), Vector3(x, up + 38.0, f), 15, GOLD, 0.0, 2).moving(how)
		for k in 4:
			var a := TAU * (k + 0.4) / 4.0
			parts.append(Solid.ball(_spot(x + cos(a) * r * 0.75, up + 9.0, f + sin(a) * r * 0.75), 6.5).painted(LEAF).soft().moving(how))
			_pipe(Vector3(x + cos(a) * r, up, f + sin(a) * r), Vector3(x + cos(a) * r, up - rng.randf_range(12, 30), f + sin(a) * r), 2.4, LEAF, 0.0, 0.6).soft().moving(how)


## Bridges high and low, with gardens on them.
func _bridges() -> void:
	var heights := [46.0, 108.0, 168.0, 212.0]
	var last := -1
	for n in 4:
		var pick := rng.randi() % 4
		if pick == last:
			pick = (pick + 2) % 4
		last = pick
		var f := (n - 1.5) * 96.0
		var up: float = heights[pick]
		_box(0, up, f, Vector3(wall, 6, 13), MARBLE)
		for z: float in [-12.0, 12.0]:
			_box(0, up + 8.0, f + z, Vector3(wall, 2.2, 1.6), GOLD)
		for side: float in [-1.0, 1.0]:
			_box(side * (room - 10.0), up - 9.0, f, Vector3(14, 10, 11), SHADE)
			var brace := _box(side * (room - 36.0), up - 12.0, f, Vector3(20, 4.5, 9), MARBLE)
			brace.basis = _turn(f) * Basis(Vector3.BACK, -side * 0.42)
		for k in 7:
			var x := (k - 3) * room / 3.4
			_bush(x, up + 9.0, f + rng.randf_range(-6, 6), rng.randf_range(4, 6.5))
			_vine(x + rng.randf_range(-9, 9), up - 4.0, f + _coin() * 13.0, rng.randf_range(12, 30))
		_light(0, up - 6.6, f, Vector3(room * 0.55, 0.7, 1.6), CRYSTAL)


## Obelisks to weave between, with crystals that hover over them.
func _obelisks() -> void:
	var side := _coin()
	for n in 5:
		var f := (n - 2) * 84.0
		var x := side * minf(rng.randf_range(38, 58), room - 32.0)
		side = -side
		var tall := rng.randf_range(140, 196)
		_box(x, 4, f, Vector3(24, 9, 24), SHADE)
		_box(x, 17, f, Vector3(18, 5, 18), GOLD)
		var s := _pipe(Vector3(x, 20, f), Vector3(x, tall, f), 17, MARBLE, 0.0, 9)
		s.sides = 4
		var tip := _pipe(Vector3(x, tall, f), Vector3(x, tall + 15.0, f), 9.5, GOLD, 0.0, 0.5)
		tip.sides = 4
		for up: float in [0.35, 0.62]:
			_pipe(Vector3(x, tall * up, f), Vector3(x, tall * up + 4.0, f), 16.0 - 5.0 * up, LAPIS).sides = 8
		var how := _spin(Vector3(x, tall + 28.0, f), Vector3.UP, 1.2)
		for up: float in [-1.0, 1.0]:
			_pipe(Vector3(x, tall + 28.0, f), Vector3(x, tall + 28.0 + up * 11.0, f), 7, CRYSTAL, 1.0, 0.3).moving(how).sides = 5


## The sun and its planets on golden arms.
func _orrery() -> void:
	var side := _coin()
	var x := side * (room - 62.0)
	var up := rng.randf_range(108, 134)
	var sun := Solid.ball(_spot(x, up, 0), 19).painted(SUN, 0.0, 1.0)
	sun.sides = 12
	parts.append(sun)
	_pipe(Vector3(x, -6, 0), Vector3(x, up - 16.0, 0), 11, MARBLE, 0.0, 6)
	_box(x, 5, 0, Vector3(26, 10, 26), SHADE)
	_pipe(Vector3(x, up - 26.0, 0), Vector3(x, up - 20.0, 0), 12, GOLD)
	var tones: Array[Color] = [PATINA, LAPIS, BRONZE, MARBLE]
	for k in 4:
		var far := [34.0, 46.0, 57.0, 51.0][k] as float
		var tilt := Vector3(rng.randf_range(-0.35, 0.35), 1, rng.randf_range(-0.35, 0.35)).normalized()
		var how := _spin(Vector3(x, up, 0), tilt, [1.3, -0.95, 0.65, -0.5][k])
		var way := Vector3.RIGHT.slide(tilt).normalized()
		_pipe(Vector3(x, up, 0) + way * 17.0, Vector3(x, up, 0) + way * far, 1.6, GOLD).moving(how)
		parts.append(Solid.ball(_spot(x + way.x * far, up + way.y * far, way.z * far), [7.0, 9.0, 11.0, 6.0][k]).painted(tones[k]).moving(how))
		if k == 2:
			_ring(Vector3(x + way.x * far, up + way.y * far, way.z * far), 17.0, 1.4, GOLD, 10, true, how)
	_ring(Vector3(x, up, 0), 60.0, 2.2, GOLD, 16, true)


## Waterwheels at the walls, half in the canal.
func _wheels() -> void:
	var side := _coin()
	for n in 3:
		var f := (n - 1) * 152.0
		var r := 68.0
		var x := side * (room - 22.0)
		var up := 56.0
		var how := _spin(Vector3(x, up, f), Vector3.RIGHT, -0.55 * side)
		for edge: float in [-17.0, 17.0]:
			for k in 12:
				var a := TAU * k / 12.0
				var b := TAU * (k + 1) / 12.0
				_pipe(Vector3(x + edge, up + sin(a) * r, f + cos(a) * r), Vector3(x + edge, up + sin(b) * r, f + cos(b) * r), 3.6, BRONZE).moving(how)
				if k % 2 == 0:
					_pipe(Vector3(x + edge, up, f), Vector3(x + edge, up + sin(a) * r, f + cos(a) * r), 2.6, GOLD).moving(how)
		for k in 12:
			var a := TAU * k / 12.0
			var paddle := _box(x, up + sin(a) * (r - 2.0), f + cos(a) * (r - 2.0), Vector3(17, 1.8, 10), PATINA).moving(how)
			paddle.basis = _turn(f) * Basis(Vector3.RIGHT, -a)
		_pipe(Vector3(x - 24.0, up, f), Vector3(side * wall, up, f), 8, GOLD) if side > 0.0 else _pipe(Vector3(x + 24.0, up, f), Vector3(side * wall, up, f), 8, GOLD)
		_box(x - side * 24.0, up * 0.5 - 4.0, f, Vector3(5, up * 0.5 + 6.0, 9), MARBLE)
		_falls(side * (room - 6.0), 176, 112, f + 30.0, 8)
		side = -side


## Three triumphal arches in a row, with light along the inside.
func _arches() -> void:
	var half := minf(72.0, room - 18.0)
	var aside := rng.randf_range(-1, 1) * (room - half - 18.0)
	var top := rng.randf_range(122, 155)
	for n in 3:
		var f := (n - 1) * 118.0
		for side: float in [-1.0, 1.0]:
			_box(aside + side * (half + 11.0), top * 0.5, f, Vector3(11, top * 0.5 + 6.0, 16), MARBLE)
			_box(aside + side * (half + 11.0), 7, f, Vector3(14, 10, 20), SHADE)
			_light(aside + side * half, top * 0.48, f, Vector3(0.9, top * 0.44, 2.2), CRYSTAL)
			_box(aside + side * (half + 11.0), top * 0.72, f, Vector3(12.4, 3, 17.4), GOLD)
			var brace := _box(aside + side * (half - 9.0), top - 8.0, f, Vector3(18, 6, 14), MARBLE)
			brace.basis = _turn(f) * Basis(Vector3.BACK, -side * 0.75)
		_box(aside, top + 11.0, f, Vector3(half + 24.0, 11, 17), MARBLE)
		_box(aside, top + 25.0, f, Vector3(half + 28.0, 3.4, 21), GOLD)
		_box(aside, top + 38.0, f, Vector3(half * 0.55, 10, 12), SHADE)
		_pipe(Vector3(aside, top + 38.0, f - 13.5), Vector3(aside, top + 38.0, f + 13.5), 8, SUN, 1.0)


## Barges with sails that go up and down the canal.
func _fleet() -> void:
	for n in 4:
		var x := (n - 1.5) * room * 0.46
		var how := _slide(0, 0, 130, rng.randf_range(0.3, 0.5), n * 1.9 + rng.randf())
		var tall := rng.randf_range(62, 104)
		var f := rng.randf_range(-70, 70)
		_box(x, 5, f, Vector3(9, 7, 32), BRONZE).moving(how)
		_box(x, 13, f, Vector3(11, 1.8, 35), GOLD).moving(how)
		for end: float in [-1.0, 1.0]:
			_pipe(Vector3(x, 8, f + end * 32.0), Vector3(x, 32, f + end * 47.0), 5, GOLD, 0.0, 1.4).moving(how)
		_pipe(Vector3(x, 10, f), Vector3(x, tall, f), 1.8, BRONZE).moving(how)
		_box(x, tall * 0.62, f - 2.4, Vector3(24, tall * 0.27, 0.8), [CLOTH, LAPIS, CLOTH][n % 3]).moving(how)
		_box(x, tall * 0.9, f - 2.0, Vector3(23, 1.3, 1.3), GOLD).moving(how)
		_pipe(Vector3(x, tall * 0.62, f - 4.0), Vector3(x, tall * 0.62, f - 3.2), 9, SUN, 1.0).soft().moving(how)
		_box(x, 19, f + 22.0, Vector3(7, 5, 8), MARBLE).moving(how)
	for n in 6:
		_bush((n - 2.5) * room * 0.3, 1.5, rng.randf_range(-200, 200), 4)


## A sun as wide as the canal. Pass between its rays.
func _sun_wheel() -> void:
	var up := 120.0
	var how := _spin(Vector3(0, up, 0), Vector3.BACK, rng.randf_range(0.35, 0.6) * _coin())
	var long := minf(room - 6.0, 116.0)
	for n in 4:
		var turn := TAU * n / 4.0
		var way := Vector3.UP.rotated(Vector3.BACK, turn)
		var ray := _pipe(Vector3(0, up, 0) + way * 18.0, Vector3(0, up, 0) + way * long, 9, GOLD, 0.0, 2).moving(how)
		ray.sides = 4
		parts.append(Solid.ball(_spot(way.x * (long + 1.0), up + way.y * (long + 1.0), 0), 4.5).painted(CRYSTAL, 0.0, 1.0).moving(how))
	var disc := _pipe(Vector3(0, up, -7), Vector3(0, up, 7), 25, GOLD).moving(how)
	disc.sides = 16
	var eye := _pipe(Vector3(0, up, -9), Vector3(0, up, 9), 15, SUN, 1.0)
	eye.sides = 12
	_pipe(Vector3(0, up, 14), Vector3(0, TOP, 14), 5, MARBLE)
	_pipe(Vector3(0, up, 4), Vector3(0, up, 18), 9, BRONZE)
	_box(0, TOP - 3.0, 14, Vector3(wall, 8, 9), MARBLE)
	_box(0, TOP + 7.0, 14, Vector3(wall, 2.5, 11), GOLD)
	for side: float in [-1.0, 1.0]:
		_column(side * (room - 6.0), -6, TOP - 8.0, 14, 10)


## Slabs that push out of the walls by turns.
func _jaws() -> void:
	var pace := rng.randf_range(0.8, 1.15)
	for n in 4:
		var f := (n - 1.5) * 112.0
		var side := -1.0 if n % 2 else 1.0
		var reach := minf(52.0, room * 0.4)
		var how := _slide(side * reach * 0.5, 0, 0, pace, n * 1.4)
		var from := side * (room * 0.32)
		var to := side * (wall + reach)
		_slab(minf(from, to), maxf(from, to), 14, 190, f, 15, MARBLE).moving(how)
		_box(from, 102, f, Vector3(5, 90, 18), GOLD).moving(how)
		for up: float in [52.0, 102.0, 152.0]: # a face
			_pipe(Vector3(from + side * 28.0, up, f - 17.0), Vector3(from + side * 28.0, up, f + 17.0), 12, LAPIS).moving(how)
			_pipe(Vector3(from + side * 28.0, up, f - 18.0), Vector3(from + side * 28.0, up, f + 18.0), 5, SUN, 1.0).moving(how)
		_slab(side * room - 9.0, side * room + 9.0, -6, 214, f, 26, SHADE)
		_light(from * 0.2, 0.9, f, Vector3(room * 0.6, 0.5, 1.6), SUN)


## Great waves that come up out of the canal and roll along it. Climb over them.
func _waves() -> void:
	var pace := rng.randf_range(0.55, 0.7)
	var phase := rng.randf() * TAU
	for n in 2:
		var how := Solid.Motion.new()
		how.course = _turn(0.0) * Vector3(0, 0, 228)
		how.sink = 125.0
		how.pace = pace
		how.phase = phase + n * PI
		# Seen from the side: up the back, over the lip and down the hollow front
		var line := [Vector2(-105, -12), Vector2(-62, 24), Vector2(-28, 66), Vector2(-2, 94), Vector2(26, 98), Vector2(14, 80), Vector2(6, 50), Vector2(12, 18), Vector2(34, -12)]
		for k in line.size() - 1:
			var a: Vector2 = line[k]
			var b: Vector2 = line[k + 1]
			var slab := _box(0, (a.y + b.y) * 0.5, (a.x + b.x) * 0.5, Vector3(wall, 4, a.distance_to(b) * 0.5 + 2.0), SEA).moving(how)
			slab.basis = _turn(0.0) * Basis(Vector3.RIGHT, -atan2(b.y - a.y, b.x - a.x))
		var crest := _box(0, 97, 30, Vector3(wall, 4.5, 4.5), FOAM).moving(how)
		crest.basis = _turn(0.0) * Basis(Vector3.RIGHT, 0.6)
		for k in 9:
			parts.append(Solid.ball(_spot((k - 4) * wall / 4.5, 99 + (k % 3) * 2.0, 31 + (k % 2) * 4.0), 6.5).painted(FOAM).soft().moving(how))
			parts.append(Solid.ball(_spot((k - 4) * wall / 4.5, 2, 22 + (k % 2) * 8.0), 10.0).painted(FOAM).soft().moving(how))
	for f: float in [-215.0, 215.0]:
		for side: float in [-1.0, 1.0]:
			_column(side * (room - 12.0), -8, 150, f, 9)
			parts.append(Solid.ball(_spot(side * (room - 12.0), 162, f), 10.0).painted(SUN, 0.0, 1.0))


# The way under the sea --------------------------------------------------------------------------

func _sea_gate() -> void:
	_temple_gate(1.0)


func _sea_gate_back() -> void:
	_temple_gate(-1.0)


## A temple across the canal at the foot of a ramp. The only way on is under it.
func _temple_gate(way: float) -> void:
	var f := way * (Station.SIDE * 0.5 - 22.0)
	var w := room + 16.0
	_box(0, 28, f, Vector3(w, 33, 20), MARBLE) # from -5 up
	_box(0, 142, f + way * 9.0, Vector3(w, 82, 10), SHADE)
	_box(0, 62, f - way * 4.0, Vector3(w, 3, 25), GOLD)
	for k in 8:
		var x := (k - 3.5) * room / 4.0
		_column(x, 64, 188, f - way * 12.0, 9)
		if k < 7:
			_box(x + room / 8.0, 112, f - way * 0.5, Vector3(9, 42, 2), LAPIS)
	_box(0, 197, f - way * 5.0, Vector3(w, 10, 24), MARBLE)
	_box(0, 209, f - way * 5.0, Vector3(w, 3, 27), GOLD)
	_gable(211, room, 52, f - way * 8.0, 14)
	_pipe(Vector3(0, 232, f - way * 24.0), Vector3(0, 232, f - way * 4.0), 15, SUN, 1.0)
	_ring(Vector3(0, 232, f - way * 23.0), 19, 3, GOLD, 12)
	for side: float in [-1.0, 1.0]: # who watches the way down
		_box(side * (Atlantis.BESIDE + 13.0), 16, f - way * 62.0, Vector3(12, 10, 14), SHADE)
		_person(side * (Atlantis.BESIDE + 13.0), 26, f - way * 62.0, 92, GOLD)
		_falls(side * (Atlantis.BESIDE + 30.0), 60, 0, f - way * 26.0, 14)
	for n in 5: # lamps down the ramp
		var into := 50.0 + n * 78.0
		for side: float in [-1.0, 1.0]:
			var z := -way * (Station.SIDE * 0.5 - into)
			_pipe(Vector3(side * (Atlantis.BESIDE + 10.0), 10, z), Vector3(side * (Atlantis.BESIDE + 10.0), 30, z), 2.6, GOLD, 0.0, 1.8)
			parts.append(Solid.ball(_spot(side * (Atlantis.BESIDE + 10.0), 34, z), 5.5).painted(CRYSTAL, 0.0, 1.0))
	_light(0, -5.8, f - way * 14.0, Vector3(Atlantis.BESIDE - 8.0, 0.8, 2), SUN)


## Half a disc that turns: the other half of the tunnel is open.
func _iris() -> void:
	for n in 2:
		var f := (n - 0.5) * 190.0
		var how := _spin(Vector3(0, 0, f), Vector3.BACK, rng.randf_range(0.3, 0.48) * (1.0 if n else -1.0))
		for k in 5: # bars side by side, as long as the round allows
			var y := 22.0 + k * 12.0
			var half := sqrt(maxf(76.0 * 76.0 - (y + 5.0) * (y + 5.0), 0.0))
			_box(0, y, f, Vector3(half, 5.8, 3.5), [BRONZE, GOLD][k % 2]).moving(how)
		_box(0, 15.4, f, Vector3(74, 2.4, 5), GOLD).moving(how)
		_light(0, 12.4, f, Vector3(72, 0.8, 4), CRYSTAL).moving(how)
		_ring(Vector3(0, 0, f), 78, 4, GOLD, 18)


## Blades that swing through the tunnel from above.
func _tolling() -> void:
	var phase := rng.randf() * TAU
	for n in 3:
		var f := (n - 1) * 120.0
		_ring(Vector3(0, 0, f), 78, 4, GOLD, 18)
		var how := _swing(Vector3(0, 74, f), Vector3.BACK, 0.7, 1.35, phase + n * 1.5)
		_pipe(Vector3(0, 74, f), Vector3(0, 6, f), 2.6, BRONZE).moving(how)
		var bell := _pipe(Vector3(0, -14, f), Vector3(0, 14, f), 21, GOLD, 0.0, 9).moving(how)
		bell.sides = 12
		parts.append(Solid.ball(_spot(0, -17, f), 7.0).painted(CRYSTAL, 0.0, 1.0).moving(how))


## Beams across the tunnel, now this way, now that.
func _sunlines() -> void:
	var beat := rng.randf_range(1.9, 2.3)
	var start := rng.randf()
	for n in 5:
		var f := (n - 2) * 78.0
		_ring(Vector3(0, 0, f), 78, 3.4, GOLD, 18)
		var upright := n % 2 == 1
		for k: float in ([-34.0, 34.0] if n % 4 < 2 else [0.0]):
			var long := sqrt(76.0 * 76.0 - k * k)
			var from := Vector3(k, -long, f) if upright else Vector3(-long, k, f)
			var to := Vector3(k, long, f) if upright else Vector3(long, k, f)
			var middle := (from + to) * 0.5
			for end: Vector3 in [from, to]:
				parts.append(Solid.ball(_spot(end.x, end.y, end.z), 9.0).painted(CRYSTAL, 0.0, 1.0).soft().moving(_flash(end, Vector3.UP, beat, start - n * 0.2, true)))
			var beam := _pipe(from, to, 3.6, SUN, 1.0).soft().moving(_flash(middle, Vector3.UP if upright else Vector3.RIGHT, beat, start - n * 0.2))
			beam.burns = true


## Rings inside the tunnel that slide from side to side.
func _hoops() -> void:
	for n in 4:
		var f := (n - 1.5) * 96.0
		var upright := n % 2 == 0
		var how := _slide(0.0 if upright else 20.0, 20.0 if upright else 0.0, 0, 1.0, n * 1.1 + rng.randf())
		_ring(Vector3(0, 0, f), 54, 3.6, [GOLD, PATINA][n % 2], 14, false, how)
		_ring(Vector3(0, 0, f), 50, 1.0, CRYSTAL, 14, false, how, 1.0)


# In the city --------------------------------------------------------------------------------------

## A temple on its steps, columns all round.
func _temple() -> void:
	for n in 3:
		_box(0, 3.0 + n * 6.0, 0, Vector3(74 - n * 7.0, 4, 50 - n * 7.0), [SHADE, MARBLE, SHADE][n])
	for k in 7:
		for z: float in [-28.0, 28.0]:
			_column((k - 3) * 16.5, 18, 68, z, 4.2)
	for k in 2:
		for x: float in [-49.5, 49.5]:
			_column(x, 18, 68, (k - 0.5) * 19.0, 4.2)
	_box(0, 42, 0, Vector3(36, 24, 16), SHADE)
	_box(0, 72, 0, Vector3(57, 4.5, 34), MARBLE)
	_box(0, 78, 0, Vector3(59, 1.6, 36), GOLD)
	for side: float in [-1.0, 1.0]:
		var roof := _box(0, 88, side * 17.5, Vector3(58, 2.2, 20), PATINA)
		roof.basis = _turn(0.0) * Basis(Vector3.RIGHT, side * 0.5)
	_box(0, 84, 0, Vector3(52, 6, 14), MARBLE)
	parts.append(Solid.ball(_spot(0, 103, 0), 6).painted(SUN, 0.0, 1.0))


## A great dome with a lantern of crystal.
func _great_dome() -> void:
	_pipe(Vector3(0, -6, 0), Vector3(0, 12, 0), 62, SHADE).sides = 16
	for k in 12:
		var a := TAU * k / 12.0
		_column(cos(a) * 52.0, 10, 50, sin(a) * 52.0, 4)
	_pipe(Vector3(0, 10, 0), Vector3(0, 52, 0), 42, MARBLE).sides = 14
	_pipe(Vector3(0, 50, 0), Vector3(0, 58, 0), 58, MARBLE).sides = 16
	_pipe(Vector3(0, 58, 0), Vector3(0, 61, 0), 60, GOLD).sides = 16
	var dome := Solid.ball(_spot(0, 58, 0), 48).painted(PATINA)
	dome.sides = 16
	parts.append(dome)
	_pipe(Vector3(0, 102, 0), Vector3(0, 116, 0), 10, MARBLE)
	_pipe(Vector3(0, 116, 0), Vector3(0, 138, 0), 9, CRYSTAL, 1.0, 1)


## Steps up to a fire of light.
func _ziggurat() -> void:
	var tall := 22.0
	for n in 5:
		var half := 78.0 - n * 14.0
		_box(0, tall * (n + 0.5) - 2.0, 0, Vector3(half, tall * 0.5 + 2.0, half), [MARBLE, SAND][n % 2])
		_box(0, tall * (n + 1.0), 0, Vector3(half + 1.5, 1.6, half + 1.5), GOLD)
		for k in 4:
			var a := TAU * k / 4.0 + 0.785
			_bush(cos(a) * (half * 1.25 - 4.0), tall * (n + 1.0) + 4.0, sin(a) * (half * 1.25 - 4.0), 6)
	_pipe(Vector3(0, tall * 5.0, 0), Vector3(0, tall * 5.0 + 34.0, 0), 10, CRYSTAL, 1.0, 1)


## A hero on a plinth.
func _statue() -> void:
	_box(0, 14, 0, Vector3(30, 20, 30), SHADE)
	_box(0, 36, 0, Vector3(24, 4, 24), GOLD)
	_person(0, 40, 0, 130, [MARBLE, GOLD, PATINA][rng.randi() % 3])
	_pipe(Vector3(24, 134, 0), Vector3(50, 158, -10), 8, MARBLE, 0.0, 6)
	_pipe(Vector3(50, 60, -10), Vector3(50, 200, -10), 2.4, GOLD)
	_pipe(Vector3(50, 200, -10), Vector3(50, 224, -10), 6, CRYSTAL, 1.0, 0.5)
	_pipe(Vector3(-24, 134, 0), Vector3(-34, 92, -4), 8, MARBLE, 0.0, 6)


## A ring that stands over the city and turns, held up by nothing.
func _sky_ring() -> void:
	var up := rng.randf_range(112, 140)
	var how := _spin(Vector3(0, up, 0), Vector3.UP, rng.randf_range(0.3, 0.5) * _coin())
	_ring(Vector3(0, up, 0), 78, 7, GOLD, 18, false, how)
	_ring(Vector3(0, up, 0), 70, 1.8, CRYSTAL, 18, false, how, 1.0)
	var other := _spin(Vector3(0, up, 0), Vector3.RIGHT, 0.4)
	_ring(Vector3(0, up, 0), 100, 4, PATINA, 20, true, other)
	_pipe(Vector3(0, -4, 0), Vector3(0, 10, 0), 40, SHADE, 0.0, 32)
	_pipe(Vector3(0, 10, 0), Vector3(0, 20, 0), 12, CRYSTAL, 1.0, 2)


## A lighthouse whose light goes round.
func _lighthouse() -> void:
	_box(0, 22, 0, Vector3(32, 28, 32), MARBLE)
	_box(0, 51, 0, Vector3(34, 2, 34), GOLD)
	_pipe(Vector3(0, 50, 0), Vector3(0, 130, 0), 22, MARBLE, 0.0, 15)
	_pipe(Vector3(0, 130, 0), Vector3(0, 134, 0), 20, GOLD)
	for k in 6:
		var a := TAU * k / 6.0
		_pipe(Vector3(cos(a) * 12.0, 134, sin(a) * 12.0), Vector3(cos(a) * 12.0, 156, sin(a) * 12.0), 1.8, MARBLE)
	parts.append(Solid.ball(_spot(0, 146, 0), 8).painted(SUN, 0.0, 1.0))
	_pipe(Vector3(0, 156, 0), Vector3(0, 176, 0), 17, PATINA, 0.0, 1)
	var how := _spin(Vector3(0, 146, 0), Vector3.UP, 0.8)
	for side: float in [-1.0, 1.0]:
		_pipe(Vector3(side * 12.0, 146, 0), Vector3(side * 190.0, 146, 0), 2, SUN, 1.0, 5).soft().moving(how)


## Crystals grown through the pavement.
func _crystals() -> void:
	for n in 9:
		var a := n * 2.4
		var far := 9.0 * sqrt(n) * 2.0
		var tall := rng.randf_range(50, 150) * (1.0 - n * 0.06)
		var lean := Vector3(cos(a), 0, sin(a)) * far
		var s := _pipe(lean + Vector3(0, -8, 0), lean * 1.8 + Vector3(0, tall, 0), 11 - n * 0.6, CRYSTAL, 0.62, 5)
		s.sides = 5
		_pipe(lean * 1.8 + Vector3(0, tall, 0), lean * 1.95 + Vector3(0, tall + 14.0, 0), 5, CRYSTAL, 0.8, 0.3).sides = 5
	_pipe(Vector3(0, -4, 0), Vector3(0, 4, 0), 58, GOLD).sides = 14
