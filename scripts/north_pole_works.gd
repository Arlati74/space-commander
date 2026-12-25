class_name NorthPoleWorks
extends RefCounted
## What stands and moves at the North Pole, made of Solids. The same rule as for RockFeatures: always
## leave a way through at least 90 m wide or high, whatever moves. What moves keeps well apart, so that
## it can be dodged at full speed. Bright toys on white snow can be told from afar.

const KINDS: Array[String] = ["train", "cannons", "canes", "candy_arches", "wreaths", "baubles", "nutcrackers", "bulbs",
	"bear", "walruses", "presses", "cranes", "hoops", "great_tree", "gingerbread", "snowmen"]

const RED := Color("d8303c")
const GREEN := Color("2f9450")
const GOLD := Color("ffc93c")
const WHITE := Color("f8f6f2")
const SNOW := Color("dbe4f4")
const WALL := Color("b8383a")
const WOOD := Color("a86a42")
const DARK := Color("4a3a48")
const GLOW := Color("ffc766")
const SKIN := Color("f2c09c")
const ICE := Color("a9dcf0")
const PINE := Color("2c7048")
const GINGER := Color("c07a42")
const TOYS: Array[Color] = [Color("d8303c"), Color("2f9450"), Color("3f78d8"), Color("ffc93c"), Color("b45ad0"), Color("f07ab0")]

const BELT_SECONDS := 1.7 ## for a present from one place in the workshop to the next


static func make(kind: String, site: Features.Site, rng: RandomNumberGenerator) -> Array[Solid]:
	if site.room <= 0.0 and not Landmarks._level(site, 60.0):
		return []
	var out: Array[Solid] = []
	match kind:
		"train": _train(out, site, rng)
		"cannons": _cannons(out, site, rng)
		"canes": _canes(out, site, rng)
		"candy_arches": _candy_arches(out, site, rng)
		"wreaths": _wreaths(out, site, rng)
		"baubles": _baubles(out, site, rng)
		"nutcrackers": _nutcrackers(out, site, rng)
		"bulbs": _bulbs(out, site, rng)
		"bear": _bear(out, site, rng)
		"walruses": _walruses(out, site, rng)
		"presses": _presses(out, site, rng)
		"cranes": _cranes(out, site, rng)
		"hoops": _hoops(out, site, rng)
		"great_tree": _great_tree(out, site, rng)
		"gingerbread": _gingerbread(out, site, rng)
		"snowmen": _snowmen(out, site, rng)
	return out


# Pieces -------------------------------------------------------------------------------------------

static func _box(out: Array[Solid], middle: Vector3, half: Vector3, turned: Basis, color: Color, light := 0.0, by: Solid.Motion = null) -> Solid:
	return MineWorks._box(out, middle, half, turned, color, light, by)


static func _drum(out: Array[Solid], from: Vector3, to: Vector3, ra: float, rb: float, color: Color, by: Solid.Motion = null, sides := 10) -> Solid:
	return MineWorks._drum(out, from, to, ra, rb, color, by, sides)


static func _ball(out: Array[Solid], at: Vector3, size: float, color: Color, by: Solid.Motion = null, light := 0.0) -> Solid:
	var s := Solid.ball(at, size).painted(color, 0.0, light).moving(by)
	out.append(s)
	return s


static func _bar(out: Array[Solid], from: Vector3, to: Vector3, ra: float, rb: float, color: Color, by: Solid.Motion = null, sides := 7) -> Solid:
	var s := Solid.bar(from, to, ra, rb).painted(color).moving(by)
	s.sides = sides
	out.append(s)
	return s


## Bars from place to place, red and white by turns, as on a candy cane.
static func _striped(out: Array[Solid], points: PackedVector3Array, thick: float, by: Solid.Motion = null, color := RED) -> void:
	for n in points.size() - 1:
		var s := _bar(out, points[n], points[n + 1], thick, thick, WHITE if n % 2 else color, by, 8)
		if n > 0 and n < points.size() - 2:
			s.with_buried(3)


## An upright candy cane, its hook bent over to one side.
static func _cane(out: Array[Solid], foot: Vector3, tall: float, toward: Vector3, thick: float, by: Solid.Motion = null, color := RED) -> void:
	var round_ := tall * 0.21
	var points := PackedVector3Array()
	var straight := tall - round_
	for n in 8:
		points.append(foot + Vector3(0, straight * n / 7.0, 0))
	for n in range(1, 8):
		var a := PI * 1.12 * n / 7.0
		points.append(foot + Vector3(0, straight + sin(a) * round_, 0) + toward * round_ * (1.0 - cos(a)))
	_striped(out, points, thick, by, color)


## A box with a ribbon round it and a bow on top.
static func _present(out: Array[Solid], middle: Vector3, half: Vector3, turned: Basis, n: int, by: Solid.Motion = null, bow := true) -> void:
	var paper := TOYS[posmod(n, TOYS.size())]
	var ribbon := WHITE if posmod(n, TOYS.size()) in [0, 1, 4] else RED
	_box(out, middle, half, turned, paper, 0.12, by)
	_box(out, middle, Vector3(half.x * 0.16, half.y * 1.03, half.z * 1.03), turned, ribbon, 0.2, by).soft()
	_box(out, middle, Vector3(half.x * 1.03, half.y * 1.03, half.z * 0.16), turned, ribbon, 0.2, by).soft()
	if bow:
		var top := middle + turned.y * half.y
		for side: float in [-1.0, 1.0]:
			_bar(out, top, top + turned.x * side * half.x * 0.5 + turned.y * half.y * 0.32, half.x * 0.08, half.x * 0.2, ribbon, by, 6).soft()


## One of Santa's helpers, `tall` metres with the hat. Returns how high its hands are.
static func _elf(out: Array[Solid], foot: Vector3, facing: Vector3, tall: float, n: int, by: Solid.Motion = null, waving := -1.0) -> void:
	var s := tall / 14.0
	var right := facing.cross(Vector3.UP)
	var coat: Color = [GREEN, RED, Color("3f78d8")][n % 3]
	var first := out.size()
	for side: float in [-1.0, 1.0]:
		_bar(out, foot + right * side * 1.2 * s, foot + (right * side * 1.0 + Vector3.UP * 3.5) * s, 0.9 * s, 0.8 * s, WHITE, by, 5)
	_drum(out, foot + Vector3(0, 3.0, 0) * s, foot + Vector3(0, 7.6, 0) * s, 2.7 * s, 1.3 * s, coat, by, 7)
	_ball(out, foot + Vector3(0, 9.0, 0) * s, 1.9 * s, SKIN, by).sides = 7
	_drum(out, foot + Vector3(0, 10.0, 0) * s, foot + Vector3(0, 14.0, 0) * s - facing * 1.2 * s, 1.9 * s, 0.2 * s, coat, by, 7)
	_ball(out, foot + Vector3(0, 14.0, 0) * s - facing * 1.2 * s, 0.6 * s, WHITE, by).sides = 5
	for side: float in [-1.0, 1.0]: # ears, and arms up
		_bar(out, foot + (Vector3.UP * 9.2 + right * side * 1.6) * s, foot + (Vector3.UP * 10.0 + right * side * 3.4) * s, 0.6 * s, 0.1 * s, SKIN, by, 4)
		var arm := by
		var shoulder := foot + (Vector3.UP * 7.0 + right * side * 1.3) * s
		if waving >= 0.0:
			arm = Solid.Motion.new()
			arm.rides = by
			arm.hub = shoulder
			arm.axle = right
			arm.swing = 0.6
			arm.pace = 5.0
			arm.phase = waving
			arm.lively = true
		_bar(out, shoulder, foot + (Vector3.UP * 9.6 + right * side * 2.6 + facing * 2.4) * s, 0.7 * s, 0.55 * s, coat, arm, 5)
	for k in range(first, out.size()):
		out[k].soft()


static func _side(rng: RandomNumberGenerator) -> float:
	return -1.0 if rng.randf() < 0.5 else 1.0


static func _alarm(site: Features.Site, kind: String, middle: Vector3) -> Solid.Alarm:
	return Solid.alarm(hash([site.land.dice, site.at.snapped(Vector3.ONE), kind]), kind, middle, 0.0)


# In the settled canyons ------------------------------------------------------------------------------

## The toy train. It comes out of one wall, over a humpback bridge of candy and into the other wall;
## and back over a second bridge farther on. Under them, over them or between the cars.
static func _train(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	var side := _side(rng)
	var first := rng.randf()
	var seconds := rng.randf_range(7.0, 8.5)
	for bridge in 2:
		var cut := RockFeatures.Cut.new(site, bridge * 190.0 - 95.0)
		var turned := MineWorks._turned(cut.across)
		var base := cut.foot(0.0).y + rng.randf_range(84, 94)
		var ends := [cut.edge(-1.0, base + 10.0) - 12.0, cut.edge(1.0, base + 10.0) + 12.0]
		var track := PackedVector3Array()
		for n in 13:
			var t := n / 12.0
			track.append(cut.flat(lerpf(ends[0], ends[1], t), base + 27.0 * sin(PI * t)))
		for n in 12:
			var a := track[n]
			var b := track[n + 1]
			var slab := Landmarks._plate(a, b, cut.along, 9.0, 3.0).painted(WHITE if n % 2 else RED)
			out.append(slab)
			for z: float in [-9.5, 9.5]:
				_bar(out, a + cut.along * z + Vector3(0, 5, 0), b + cut.along * z + Vector3(0, 5, 0), 1.5, 1.5, RED if n % 2 else WHITE, null, 5).soft()
		for s in 2: # a portal in the snow, and gumdrops on it
			var way: float = s * 2.0 - 1.0
			var gate := cut.flat(ends[s] - way * 8.0, base + 12.0)
			_box(out, gate + Vector3(0, 6, 0), Vector3(8, 26, 20), turned, GINGER)
			_box(out, gate - cut.across * way * 8.4 + Vector3(0, 3, 0), Vector3(0.6, 15, 12), turned, DARK).soft()
			_box(out, gate + Vector3(0, 34, 0), Vector3(11, 3.5, 23), turned, SNOW)
			for z: float in [-15.0, 0.0, 15.0]:
				_ball(out, gate + Vector3(0, 39, 0) + cut.along * z, 4.0, TOYS[int(z / 15.0) + 1 + s], null, 0.6).soft()
			var pier: float = way * maxf(absf(ends[s]) - 34.0, 66.0)
			if site.ground(cut.flat(pier, 0.0)) < base - 30.0:
				for z: float in [-1.0, 1.0]:
					var points := PackedVector3Array()
					for n in 7:
						points.append(cut.foot(pier, -6.0, z * 13.0).lerp(cut.flat(pier, base + 8.0, z * 7.0), n / 6.0))
					_striped(out, points, 3.4)
		# Engine and cars, all on the same track one after another. They turn round inside the walls.
		var line := track.duplicate()
		if (bridge == 0) == (side > 0.0):
			line.reverse()
		var travel := (line[-1] - line[0]).normalized()
		var long := (line[-1] - line[0]).length()
		var run := long + 190.0 # in and out through the rock
		line.insert(0, line[0] - travel * 95.0)
		line.append(line[-1] + travel * 95.0)
		var even := PackedVector3Array() # equal steps, so that it goes at an even pace
		for n in 25:
			var want := run * n / 24.0
			var k := 0
			var left := want
			while k < line.size() - 2 and left > (line[k + 1] - line[k]).dot(travel):
				left -= (line[k + 1] - line[k]).dot(travel)
				k += 1
			even.append(line[k].lerp(line[k + 1], clampf(left / (line[k + 1] - line[k]).dot(travel), 0.0, 1.0)) + Vector3(0, 3, 0))
		var frame := Basis(travel, Vector3.UP, travel.cross(Vector3.UP))
		for car in 5:
			var ride := Solid.Motion.new()
			ride.path = even
			ride.faces = travel
			ride.hub = even[12]
			ride.pace = TAU / seconds
			ride.phase = TAU * (first + bridge * 0.5 - car * 31.0 / run)
			var p := ride.hub
			var color := TOYS[(car + bridge * 2) % TOYS.size()]
			for x: float in [-8.0, 8.0]:
				for z: float in [-8.0, 8.0]:
					_drum(out, p + travel * x + frame.z * (z - 1.2) + Vector3(0, 3.4, 0), p + travel * x + frame.z * (z + 1.2) + Vector3(0, 3.4, 0), 3.6, 3.6, GOLD, ride, 8).soft()
			if car == 0:
				_drum(out, p + travel * -4.0 + Vector3(0, 11, 0), p + travel * 14.0 + Vector3(0, 11, 0), 6.5, 6.5, RED, ride)
				_box(out, p - travel * 8.0 + Vector3(0, 14, 0), Vector3(6, 10, 8), frame, GREEN, 0.0, ride)
				_box(out, p - travel * 8.0 + Vector3(0, 25.5, 0), Vector3(7.5, 1.6, 9.5), frame, GOLD, 0.0, ride)
				_box(out, p - travel * 8.0 + Vector3(0, 18, 0), Vector3(6.3, 3, 5), frame, GLOW, 0.9, ride).soft()
				_drum(out, p + travel * 9.0 + Vector3(0, 16, 0), p + travel * 9.0 + Vector3(0, 26, 0), 2.0, 3.8, GOLD, ride, 8)
				_ball(out, p + travel * 15.0 + Vector3(0, 11, 0), 3.2, GLOW, ride, 1.0).soft()
				for k in 3:
					_ball(out, p + travel * (5.0 - k * 9.0) + Vector3(0, 32 + k * 5, 0), 4.0 + k * 1.6, WHITE, ride, 0.3).soft()
			else:
				_box(out, p + Vector3(0, 9, 0), Vector3(12.5, 4, 8), frame, color, 0.0, ride)
				if car % 2:
					_present(out, p + travel * -5.0 + Vector3(0, 18, 0), Vector3(5.5, 5.5, 5.5), frame, car + bridge, ride)
					_present(out, p + travel * 6.0 + Vector3(0, 17, 0), Vector3(4.5, 4.5, 4.5), frame, car + bridge + 3, ride)
				else:
					_elf(out, p + travel * -4.0 + Vector3(0, 12, 0), frame.z, 13.0, car, ride)
					_elf(out, p + travel * 5.0 + Vector3(0, 12, 0), -frame.z, 12.0, car + 1, ride)


## Elves on two candy towers lob giant snowballs across the way. Each lies in its cannon for a while, then
## flies high enough to be seen coming.
static func _cannons(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	var side := _side(rng)
	var beat := rng.randf()
	for n in 2:
		var cut := RockFeatures.Cut.new(site, n * 250.0 - 125.0)
		var turned := MineWorks._turned(cut.across)
		var inward := -cut.across * side
		var foot := cut.foot(side * (site.room + 6.0), -8.0)
		var top := cut.foot(side * site.room * 0.8).y + rng.randf_range(66, 80)
		var rings := PackedVector3Array()
		for k in 8:
			rings.append(foot.lerp(Vector3(foot.x, top, foot.z), k / 7.0))
		_striped(out, rings, 11.0)
		_drum(out, Vector3(foot.x, top, foot.z), Vector3(foot.x, top + 4.0, foot.z), 21.0, 23.0, WOOD, null, 10)
		for k in 8:
			var a := TAU * k / 8.0
			_ball(out, Vector3(foot.x, top + 6.0, foot.z) + (cut.across * cos(a) + cut.along * sin(a)) * 22.0, 2.6, TOYS[k % 4], null, 0.8).soft()
		var breech := Vector3(foot.x, top + 14.0, foot.z)
		var aim := (inward + Vector3(0, 0.75, 0)).normalized()
		_ball(out, breech, 9.5, GREEN)
		_drum(out, breech - aim * 4.0, breech + aim * 25.0, 9.0, 12.5, RED, null, 10)
		_drum(out, breech + aim * 21.0, breech + aim * 26.0, 13.5, 13.5, GOLD, null, 10)
		for x: float in [-1.0, 1.0]:
			_drum(out, breech + cut.along * x * 11.0 - Vector3(0, 3, 0), breech + cut.along * x * 14.0 - Vector3(0, 3, 0), 9.0, 9.0, WOOD, null, 8)
		_elf(out, Vector3(foot.x, top + 4.0, foot.z) - inward * 9.0 + cut.along * 16.0, inward, 15.0, n, null, 0.0)
		_elf(out, Vector3(foot.x, top + 4.0, foot.z) - inward * 9.0 - cut.along * 16.0, inward, 13.0, n + 1, null, 1.0)
		# Up from the muzzle and down into the snow on the other side
		var muzzle := breech + aim * 24.0
		var aside := (muzzle - cut.middle).dot(cut.across)
		var goal := cut.foot(-side * (site.room + 14.0), -14.0)
		var over := (goal - cut.middle).dot(cut.across)
		var rise := rng.randf_range(20, 44)
		var flight := PackedVector3Array()
		for k in 5: # waiting
			flight.append(muzzle)
		for k in range(1, 20):
			var t := k / 19.0
			var p := muzzle + cut.across * (over - aside) * t
			p.y = lerpf(muzzle.y, goal.y, t) + 4.0 * t * (1.0 - t) * (rise + (muzzle.y - goal.y) * 0.45)
			flight.append(p)
		for k in 2:
			var lob := Solid.Motion.new()
			lob.path = flight
			lob.hub = muzzle
			lob.pace = TAU / 5.4
			lob.phase = TAU * (beat + n * 0.25 + k * 0.5)
			var ball := _ball(out, muzzle, 12.0, SNOW, lob, 0.25)
			ball.rough = 0.4
		for k in 5: # where they land
			_ball(out, cut.foot(-side * (site.room + 10.0) + rng.randf_range(-12, 12), 1.0, rng.randf_range(-20, 20)), rng.randf_range(8, 13), SNOW).rough = 0.5
		side = -side


## Candy canes as tall as towers, leaning in from the left and from the right. One in three turns
## slowly, hook and all.
static func _canes(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	var side := _side(rng)
	var turning := rng.randi() % 3
	for n in 3:
		var cut := RockFeatures.Cut.new(site, (n - 1) * 185.0)
		var foot := cut.foot(side * site.room * 0.62, -8.0)
		var tall := rng.randf_range(128, 150)
		var spin: Solid.Motion = null
		if n == turning:
			spin = Solid.Motion.new()
			spin.hub = foot
			spin.spin = 0.7 * _side(rng)
		_cane(out, foot, tall, -cut.across * side, 9.5, spin, RED if n % 2 else GREEN)
		_drum(out, foot - Vector3(0, 4, 0), foot + Vector3(0, 13, 0), 20.0, 13.0, SNOW, null, 9).rough = 0.4
		_cane(out, cut.foot(side * (site.room + 22.0), -6.0, 24.0), tall * 0.5, -cut.across * side, 5.0)
		_cane(out, cut.foot(-side * (site.room + 14.0), -6.0, -18.0), tall * 0.42, cut.across * side, 4.6, null, GREEN)
		for k in 2:
			var at := cut.foot(side * site.room * 0.62, 7.0, 30.0 if k else -30.0)
			_present(out, at, Vector3(9, 9, 9), Basis(Vector3.UP, rng.randf() * TAU), n * 2 + k)
		side = -side


## Two arches of candy from wall to wall. A bell swings under the first, ornaments hang from the other.
static func _candy_arches(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	for row in 2:
		var cut := RockFeatures.Cut.new(site, row * 180.0 - 90.0)
		var top := cut.foot(0.0).y + rng.randf_range(150, 170)
		var half := site.room * 0.98
		var points := PackedVector3Array()
		for n in 16:
			var a := PI * n / 15.0
			var p := cut.foot(-cos(a) * half, -10.0)
			p.y = lerpf(p.y, top, sin(a))
			points.append(p)
		_striped(out, points, 10.5, null, GREEN if row else RED)
		for s: float in [-1.0, 1.0]:
			_drum(out, cut.foot(s * half, -8.0), cut.foot(s * half, 12.0), 22.0, 14.0, SNOW, null, 9).rough = 0.4
		if row == 0:
			var hang := cut.flat(0.0, top - 8.0)
			var toll := Solid.Motion.new()
			toll.hub = hang
			toll.axle = cut.along
			toll.swing = 0.55
			toll.pace = 1.25
			toll.phase = rng.randf() * TAU
			_bar(out, hang, hang - Vector3(0, 26, 0), 1.6, 1.6, RED, toll, 5)
			_ball(out, hang - Vector3(0, 30, 0), 9.0, GOLD, toll, 0.15)
			_drum(out, hang - Vector3(0, 30, 0), hang - Vector3(0, 50, 0), 10.0, 14.0, GOLD, toll, 12).glow = 0.15
			_drum(out, hang - Vector3(0, 50, 0), hang - Vector3(0, 54, 0), 18.0, 19.0, GOLD, toll, 12).glow = 0.15
			_ball(out, hang - Vector3(0, 57, 0), 5.0, DARK, toll)
			for s: float in [-1.0, 1.0]:
				_bar(out, hang + cut.along * 8.0, hang + cut.along * 9.0 + cut.across * s * 20.0 + Vector3(0, 9, 0), 2.0, 7.0, RED, null, 6).soft()
		else:
			for k in 4:
				var x: float = [-58.0, -22.0, 24.0, 60.0][k]
				var up := lerpf(cut.foot(x).y, top, sqrt(maxf(1.0 - pow(x / half, 2.0), 0.0))) - 8.0
				var long: float = [38.0, 14.0, 18.0, 34.0][k] + rng.randf_range(-4, 4)
				_bar(out, cut.flat(x, up), cut.flat(x, up - long), 0.8, 0.8, GOLD, null, 4).soft()
				_ornament(out, cut.flat(x, up - long - 9.0), 9.0, k + row, cut.along)


## A glass ball with a gold cap and a band around it.
static func _ornament(out: Array[Solid], at: Vector3, size: float, n: int, axle: Vector3, by: Solid.Motion = null) -> void:
	var color := TOYS[posmod(n, TOYS.size())]
	_ball(out, at, size, color, by, 0.12).sides = 12
	var level := axle.cross(Vector3.UP).normalized() if absf(axle.y) < 0.9 else Vector3.RIGHT
	var turn := level.lerp(Vector3.UP, 0.25).normalized()
	_drum(out, at - turn * size * 0.16, at + turn * size * 0.16, size * 1.012, size * 1.012, WHITE if color != TOYS[3] else RED, by, 14).soft()
	_drum(out, at + Vector3(0, size * 0.93, 0), at + Vector3(0, size * 1.2, 0), size * 0.24, size * 0.2, GOLD, by, 7).soft()


## Wreaths to fly through, hung across the canyon. The second one sways from side to side.
static func _wreaths(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	var side := _side(rng)
	for row in 2:
		const ROUND := 63.0
		var cut := RockFeatures.Cut.new(site, row * 200.0 - 100.0)
		var hub := cut.foot(side * 14.0 * (1 - row), 76.0)
		hub.y = maxf(hub.y, cut.foot(0.0, 72.0).y)
		var sway: Solid.Motion = null
		if row:
			sway = Solid.Motion.new()
			sway.drift = cut.across * 21.0
			sway.pace = 0.85
			sway.phase = rng.randf() * TAU
		var last := Vector3.INF
		for n in 19:
			var a := TAU * n / 18.0
			var way := cut.across * sin(a) + Vector3.UP * cos(a)
			var p := hub + way * ROUND
			if n:
				var s := _bar(out, last, p, 10.0, 10.0, PINE if n % 2 else Color("3a8454"), sway, 7)
				s.rough = 0.75
			last = p
			if n < 18:
				_ball(out, p + cut.along * (9.0 if n % 2 else -9.0) - way * 2.0, 3.6, RED if n % 3 else GOLD, sway, 0.65).soft()
				_ball(out, p - cut.along * (9.0 if n % 2 else -9.0) + way * 3.0, 3.2, GOLD if n % 3 else RED, sway, 0.65).soft()
		for z: float in [-1.0, 1.0]: # a bow at the top on both faces
			var knot := hub + Vector3(0, ROUND, 0) + cut.along * z * 11.0
			_ball(out, knot, 5.0, RED, sway).soft()
			for s: float in [-1.0, 1.0]:
				_bar(out, knot, knot + cut.across * s * 19.0 + Vector3(0, 9, 0), 3.0, 9.0, RED, sway, 6).soft()
				_bar(out, knot, knot + cut.across * s * 11.0 - Vector3(0, 24, 0), 2.5, 4.5, RED, sway, 5).soft()
		var wire := cut.foot(0.0).y + 172.0
		for s: float in [-1.0, 1.0]:
			_bar(out, hub + Vector3(0, ROUND + 6.0, 0) + cut.across * s * 6.0, cut.flat(cut.edge(s, wire) + s * 5.0, wire), 1.6, 1.6, GOLD, null if row == 0 else sway, 5).soft()


## Glass balls as large as houses roll down one slope, bounce across the way and up the other.
static func _baubles(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	var side := _side(rng)
	var first := rng.randf()
	for n in 2:
		const SIZE := 19.0
		var cut := RockFeatures.Cut.new(site, n * 260.0 - 130.0)
		var from := side * minf(absf(cut.edge(side, 100.0)) + 16.0, 205.0)
		var to := -side * minf(absf(cut.edge(-side, 70.0)) + 22.0, 205.0)
		# Where it touches the ground: on the slope, twice on the floor, on the other slope
		var touch: Array[float] = [from, side * site.room * 0.55, -side * site.room * 0.3, to]
		var way := PackedVector3Array()
		var steps: Array[int] = [8, 9, 8]
		for leg in 3:
			for k in steps[leg]:
				var t := float(k) / steps[leg]
				var x := lerpf(touch[leg], touch[leg + 1], t)
				if leg == 1:
					var p := cut.foot(x, SIZE)
					p.y = lerpf(cut.foot(touch[1]).y, cut.foot(touch[2]).y, t) + SIZE + 4.0 * t * (1.0 - t) * 40.0
					way.append(p)
				else:
					way.append(cut.foot(x, SIZE - (14.0 * (1.0 - minf(t * 3.0, 1.0)) if leg == 0 else 0.0)))
		way.append(cut.foot(to, -SIZE - 4.0)) # it breaks through the snow and is gone
		var roll := Solid.Motion.new()
		roll.path = way
		roll.hub = way[12]
		roll.pace = TAU / rng.randf_range(4.6, 5.4)
		roll.phase = TAU * (first + n * 0.37)
		var turn := Solid.Motion.new()
		turn.rides = roll
		turn.hub = roll.hub
		turn.axle = cut.along
		turn.spin = side * absf(from - to) / (TAU / roll.pace) / SIZE
		_ornament(out, roll.hub, SIZE, n + int(first * 6.0), cut.along, turn)
		for k in 3: # some that came to rest
			_ornament(out, cut.foot(-side * (site.room - rng.randf_range(2, 18)), 6.0, rng.randf_range(-45, 45)), rng.randf_range(7, 11), n + k + 1, cut.along)
		side = -side


## Two wooden soldiers on guard, each with a candy sabre that it swings down over half of the way.
static func _nutcrackers(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	var side := _side(rng)
	for n in 2:
		var cut := RockFeatures.Cut.new(site, n * 260.0 - 130.0)
		var turned := MineWorks._turned(cut.across)
		var foot := cut.foot(side * (site.room + 4.0), -5.0)
		var coat := RED if n else Color("3f68c8")
		var front := cut.along * (1.0 if n else -1.0)
		var inward := -cut.across * side
		_box(out, foot + Vector3(0, 5, 0), Vector3(24, 9, 22), turned, GREEN)
		for x: float in [-9.0, 9.0]:
			_drum(out, foot + cut.across * x + Vector3(0, 12, 0), foot + cut.across * x + Vector3(0, 46, 0), 8.0, 7.0, DARK, null, 8)
		_drum(out, foot + Vector3(0, 44, 0), foot + Vector3(0, 84, 0), 17.0, 20.0, coat, null, 10)
		_drum(out, foot + Vector3(0, 52, 0), foot + Vector3(0, 56, 0), 18.6, 18.8, GOLD, null, 10).soft()
		for y in 3:
			_ball(out, foot + Vector3(0, 60 + y * 9, 0) + front * 18.5, 2.4, GOLD, null, 0.5).soft()
		_drum(out, foot + Vector3(0, 84, 0), foot + Vector3(0, 112, 0), 13.0, 14.0, SKIN, null, 10)
		_box(out, foot + Vector3(0, 91, 0) + front * 11.0, Vector3(6.5, 5, 5), turned, WHITE).soft()
		_bar(out, foot + Vector3(0, 86, 0) + front * 12.0, foot + Vector3(0, 74, 0) + front * 20.0, 7.0, 3.0, WHITE, null, 6).soft()
		_bar(out, foot + Vector3(0, 100, 0) + front * 13.0, foot + Vector3(0, 97, 0) + front * 18.0, 2.2, 2.6, SKIN.darkened(0.12), null, 6).soft()
		for x: float in [-6.0, 6.0]:
			_ball(out, foot + Vector3(0, 104, 0) + front * 13.0 + cut.across * x, 2.6, Color("20242e")).soft()
		_drum(out, foot + Vector3(0, 111, 0), foot + Vector3(0, 142, 0), 15.0, 18.0, DARK, null, 10)
		_drum(out, foot + Vector3(0, 111, 0), foot + Vector3(0, 115, 0), 17.5, 17.5, GOLD, null, 10).soft()
		_ball(out, foot + Vector3(0, 128, 0) + front * 17.0, 4.0, GOLD, null, 0.6).soft()
		_bar(out, foot + Vector3(0, 142, 0), foot + Vector3(0, 160, 0), 3.0, 6.0, WHITE, null, 6)
		_bar(out, foot + Vector3(0, 80, 0) - inward * 20.0, foot + Vector3(0, 50, 0) - inward * 25.0, 6.0, 5.0, coat, null, 7)
		var strike := Solid.Motion.new()
		strike.hub = foot + Vector3(0, 79, 0) + inward * 20.0
		strike.axle = front
		strike.swing = 0.62
		strike.pace = 1.15
		strike.phase = rng.randf() * TAU
		var hand := strike.hub + inward * 24.0 + Vector3(0, 4, 0)
		_bar(out, strike.hub, hand, 6.5, 5.0, coat, strike, 7)
		_ball(out, hand, 6.0, WHITE, strike)
		var sabre := PackedVector3Array()
		for k in 8:
			var t := k / 7.0
			sabre.append(hand + inward * (t * 52.0) + Vector3(0, 9.0 * t + 11.0 * t * t, 0))
		_striped(out, sabre, 3.8, strike)
		side = -side


## Strings of lights as large as cars, slung from high on one side to low on the other.
static func _bulbs(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	var side := _side(rng)
	for n in 2:
		var cut := RockFeatures.Cut.new(site, n * 240.0 - 120.0)
		var high := cut.foot(0.0).y + rng.randf_range(150, 165)
		var low := cut.foot(0.0).y + rng.randf_range(26, 34)
		var from := cut.flat(cut.edge(side, high) + side * 3.0, high)
		var to := cut.foot(-side * site.room * 0.72)
		_striped(out, PackedVector3Array([to - Vector3(0, 8, 0), to.lerp(Vector3(to.x, low, to.z), 0.33), to.lerp(Vector3(to.x, low, to.z), 0.66), Vector3(to.x, low + 5.0, to.z)]), 5.0)
		to.y = low
		var last := from
		for k in range(1, 13):
			var t := k / 12.0
			var p := from.lerp(to, t) - Vector3(0, 4.0 * t * (1.0 - t) * 16.0, 0)
			_bar(out, last, p, 1.7, 1.7, PINE, null, 5)
			if k < 12:
				var tone: Color = [Color("ff4a4a"), Color("ffd24a"), Color("4ae07a"), Color("5aa8ff"), Color("ff7ad8")][k % 5]
				_bar(out, p - Vector3(0, 3, 0), p - Vector3(0, 6, 0), 2.4, 2.8, GOLD, null, 6).soft()
				var bulb := _bar(out, p - Vector3(0, 8, 0), p - Vector3(0, 15, 0), 5.0, 2.0, tone, null, 7)
				bulb.glow = 0.9
			last = p
		_box(out, from, Vector3(6, 8, 8), MineWorks._turned(cut.across), WOOD)
		side = -side


# In the wild ones --------------------------------------------------------------------------------------

## A polar bear as large as a church. As a ship comes near it rears up and swipes with a paw.
static func _bear(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	const SIZE := 10.0
	var side := _side(rng)
	var cut := RockFeatures.Cut.new(site)
	var inward := -cut.across * side
	var foot := cut.foot(side * (site.room + 34.0))
	foot.y = minf(foot.y, cut.foot(side * site.room * 0.6).y + 20.0)
	var alarm := _alarm(site, "bear", foot + inward * 82.0 + Vector3(0, 74, 0))
	var b := CretaceousWorks.Beast.new(out, foot, inward + cut.along * rng.randf_range(-0.2, 0.2), SIZE)
	var fur := Color("f3ead6")
	var shaded := Color("d9ccb4")
	var black := Color("2a2a32")
	var rear := b.joint(Vector3(0, 3.6, -4.0), Vector3.RIGHT, 1.0, 1.0, 0.0)
	rear.alarm = alarm
	rear.delay = 0.35
	rear.attack = 0.65
	rear.hold = 1.0
	rear.release = 1.6
	if (Basis(rear.axle, 0.5) * b.way).y < 0.0: # upward
		rear.swing = -rear.swing
	b.limb(Vector3(0, 4.6, -3.6), Vector3(0, 5.2, 1.0), 2.9, 2.7, fur, rear)
	b.limb(Vector3(0, 5.2, 1.0), Vector3(0, 5.4, 4.0), 2.7, 2.2, fur, rear)
	b.limb(Vector3(0, 5.6, 4.0), Vector3(0, 6.6, 6.4), 1.7, 1.5, fur, rear)
	b.limb(Vector3(0, 6.5, 6.8), Vector3(0, 6.0, 9.2), 1.35, 0.75, fur, rear)
	b.eye(Vector3(0, 6.15, 9.9), 0.42, rear, black)
	b.limb(Vector3(0, 5.0, 7.0), Vector3(0, 4.9, 8.8), 0.75, 0.5, shaded, rear)
	for x: float in [-1.0, 1.0]:
		b.eye(Vector3(x * 0.75, 7.1, 7.9), 0.24, rear, black)
		b.limb(Vector3(x * 1.05, 7.7, 6.4), Vector3(x * 1.2, 8.1, 6.3), 0.5, 0.42, shaded, rear)
		b.limb(Vector3(x * 1.8, 3.8, -4.2), Vector3(x * 2.0, 0.2, -3.4), 1.7, 1.3, shaded)
		b.limb(Vector3(x * 2.0, 0.0, -3.4), Vector3(x * 2.0, 0.0, -1.6), 1.15, 0.95, fur)
		var swipe := rear
		if x > 0.0:
			swipe = b.joint(Vector3(x * 1.8, 5.0, 3.4), Vector3.BACK, 1.0, 1.0, 0.0, rear)
			swipe.alarm = alarm
			swipe.delay = 1.15
			swipe.attack = 0.4
			swipe.hold = 0.1
			swipe.release = 0.7
		b.limb(Vector3(x * 1.8, 5.0, 3.4), Vector3(x * 1.95, 2.2, 3.9), 1.35, 1.05, fur, swipe)
		b.limb(Vector3(x * 1.95, 2.2, 3.9), Vector3(x * 1.95, -0.2, 3.7), 1.05, 1.15, fur, swipe)
		for toe in 3:
			b.limb(Vector3(x * 1.95 + (toe - 1) * 0.7, -0.5, 4.5), Vector3(x * 1.95 + (toe - 1) * 0.7, -1.2, 5.3), 0.24, 0.05, black, swipe).soft()
	for n in 5: # the snow it lies behind
		_ball(out, cut.foot(side * (site.room + rng.randf_range(8, 24)), -2.0, (n - 2) * 27.0), rng.randf_range(12, 17), SNOW).rough = 0.5
	var young := CretaceousWorks.Beast.new(out, cut.foot(-side * (site.room + 2.0), 0.0, 40.0), -inward, 3.2) # a cub looks on
	young.limb(Vector3(0, 2.6, -1.0), Vector3(0, 5.4, 0), 2.3, 1.8, fur)
	young.limb(Vector3(0, 7.2, 0.4), Vector3(0, 7.0, 1.8), 1.5, 0.8, fur)
	young.eye(Vector3(0, 7.1, 2.6), 0.35, null, black)
	for x: float in [-1.0, 1.0]:
		young.limb(Vector3(x, 8.4, 0.2), Vector3(x * 1.1, 8.8, 0.2), 0.5, 0.45, shaded)
		young.eye(Vector3(x * 0.6, 7.9, 1.7), 0.25, null, black)
		young.limb(Vector3(x * 1.5, 1.0, 0.0), Vector3(x * 1.6, 0.6, 2.6), 0.9, 0.8, shaded)
		young.limb(Vector3(x * 1.7, 4.8, 0.4), Vector3(x * 2.0, 2.8, 1.8), 0.75, 0.6, fur)


## Three frozen pools. The ice cracks as a ship comes near, and then a walrus bursts out of each.
static func _walruses(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	var side := _side(rng)
	var alarm := _alarm(site, "walrus", _over_the_way(site, 50.0))
	for n in 3:
		const POOL := 41.0
		var cut := RockFeatures.Cut.new(site, (n - 1) * 185.0)
		var at := cut.foot(side * site.room * (0.5 if n != 1 else 0.46))
		for k in 6:
			var a := TAU * k / 6.0
			at.y = maxf(at.y, site.ground(at + (cut.across * cos(a) + cut.along * sin(a)) * POOL * 0.8))
		_drum(out, at - Vector3(0, 9, 0), at + Vector3(0, 3, 0), POOL, POOL, SNOW, null, 11)
		_drum(out, at, at + Vector3(0, 3.8, 0), POOL * 0.86, POOL * 0.86, ICE, null, 11).glow = 0.15
		var top := at + Vector3(0, 3.8, 0)
		var late := 0.18 * n
		var split := Solid.Motion.new() # cracks come up out of the ice
		split.alarm = alarm
		split.drift = Vector3(0, 3.4, 0)
		split.delay = late
		split.attack = 0.12
		split.hold = 5.0
		split.release = 1.0
		split.lively = true
		for k in 7:
			var a := TAU * k / 7.0 + rng.randf_range(-0.2, 0.2)
			var way := cut.across * cos(a) + cut.along * sin(a)
			var bend := top + way * 17.0 + way.cross(Vector3.UP) * rng.randf_range(-5, 5) - Vector3(0, 3.2, 0)
			_bar(out, top - Vector3(0, 3.2, 0), bend, 1.6, 1.2, Color("123a64"), split, 4).soft()
			_bar(out, bend, top + way * POOL * 0.8 - Vector3(0, 3.2, 0), 1.2, 0.4, Color("123a64"), split, 4).soft()
		for k in 8: # pieces of ice and water, thrown up
			var a := TAU * k / 8.0
			var way := cut.across * cos(a) + cut.along * sin(a)
			var fly := Solid.Motion.new()
			fly.alarm = alarm
			fly.delay = 0.85 + late
			fly.attack = 0.5
			fly.hold = 0.0
			fly.release = 0.9
			fly.drift = way * rng.randf_range(26, 48) + Vector3(0, rng.randf_range(40, 78), 0)
			fly.lively = true
			if k % 2:
				_box(out, top + way * 15.0 - Vector3(0, 8, 0), Vector3(6, 2, 4.5), Basis(Vector3.UP, a), ICE, 0.2, fly).soft()
			else:
				_ball(out, top + way * 13.0 - Vector3(0, 9, 0), 4.5, WHITE, fly, 0.3).soft()
		var jump := Solid.Motion.new()
		jump.alarm = alarm
		jump.drift = Vector3(0, 80, 0)
		jump.delay = 0.85 + late
		jump.attack = 0.4
		jump.hold = 0.8
		jump.release = 0.8
		jump.lively = true
		_walrus(out, top - Vector3(0, 78, 0), cut.along * _side(rng), jump)
		side = -side


## The middle of the way, so high above it.
static func _over_the_way(site: Features.Site, up: float) -> Vector3:
	return Vector3(0, up, 0) if site.room <= 0.0 else RockFeatures.Cut.new(site).foot(0.0, up)


## Upright, some 74 m from its tail to the top of its head.
static func _walrus(out: Array[Solid], foot: Vector3, facing: Vector3, by: Solid.Motion) -> void:
	var b := CretaceousWorks.Beast.new(out, foot, facing, 6.2, by)
	var hide := Color("9c6650")
	var pale := Color("c89478")
	b.limb(Vector3(0, 1.0, 0), Vector3(0, 6.0, 0), 2.2, 2.7, hide)
	b.limb(Vector3(0, 6.0, 0), Vector3(0, 8.6, 0.2), 2.7, 2.0, hide)
	b.limb(Vector3(0, 4.0, 0.9), Vector3(0, 7.0, 0.9), 2.0, 1.9, pale)
	b.limb(Vector3(0, 9.6, 0.4), Vector3(0, 9.7, 1.0), 1.65, 1.5, hide)
	for x: float in [-1.0, 1.0]:
		b.limb(Vector3(x * 0.6, 9.1, 2.1), Vector3(x * 0.65, 9.1, 2.4), 0.85, 0.8, pale)
		var tusk := b.limb(Vector3(x * 0.6, 8.7, 2.5), Vector3(x * 0.75, 5.7, 3.1), 0.34, 0.08, Color("fff4d8"))
		tusk.rough = 0.0
		tusk.glow = 0.2
		b.eye(Vector3(x * 0.85, 10.3, 1.7), 0.24, null, Color("20202a"))
		b.limb(Vector3(x * 2.2, 6.4, 0.5), Vector3(x * 4.2, 5.0, 1.0), 0.8, 0.45, hide)
	b.eye(Vector3(0, 9.7, 2.6), 0.42, null, Color("33232a"))


# In the workshop -----------------------------------------------------------------------------------------

## One piece of the hall between two places on the way: walls, windows, roof, floor and the belts along
## both sides, with presents that ride on to the next piece. `from` is the foot that places count from.
static func hall(out: Array[Solid], land: NorthPole, p: Vector2, q: Vector2, from: Vector3) -> void:
	var a := Vector3(p.x, land.hall_floor(p.x, p.y), p.y) - from
	var b := Vector3(q.x, land.hall_floor(q.x, q.y), q.y) - from
	var xa := land._slope(p).normalized()
	var xb := land._slope(q).normalized()
	var across_a := Vector3(xa.x, 0, xa.y)
	var across_b := Vector3(xb.x, 0, xb.y)
	var wide_a := land.hall_at(p.x, p.y)
	var wide_b := land.hall_at(q.x, q.y)
	var line := (b - a).normalized()
	var up := Vector3.UP.slide(line).normalized()
	var n := absi(hash([land.dice, p.snapped(Vector2.ONE)]))
	var over := line * 5.0 # they overlap at bends
	for side: float in [-1.0, 1.0]:
		var low_a := a + across_a * side * wide_a
		var low_b := b + across_b * side * wide_b
		var wall_line := (low_b - low_a).normalized()
		var wall_up := Vector3.UP.slide(wall_line).normalized()
		var middle := Vector3(0, NorthPole.EAVES * 0.5 - 12.0, 0)
		out.append(Landmarks._plate(low_a - wall_line * 4.0 + middle, low_b + wall_line * 4.0 + middle, wall_up, NorthPole.EAVES * 0.5 + 12.0, 3.0).painted(WALL))
		out.append(Landmarks._plate(low_a + Vector3(0, 14, 0), low_b + Vector3(0, 14, 0), wall_up, 14.0, 3.6).painted(WOOD).soft())
		out.append(Landmarks._plate(low_a + Vector3(0, 108, 0), low_b + Vector3(0, 108, 0), wall_up, 3.0, 3.9).painted(WHITE).soft())
		var panes := low_a.lerp(low_b, 0.5) + Vector3(0, 74, 0)
		out.append(Landmarks._plate(panes - wall_line * 12.0, panes + wall_line * 12.0, wall_up, 18.0, 3.6).painted(WHITE).soft())
		for x: float in [-6.0, 6.0]:
			out.append(Landmarks._plate(panes + wall_line * (x - 4.6), panes + wall_line * (x + 4.6), wall_up, 16.0, 4.0).painted(GLOW, 0.0, 0.85).soft())
		# A pillar of candy at each joint
		var pillar := PackedVector3Array()
		for k in 6:
			pillar.append(low_a - across_a * side * 3.0 + Vector3(0, k / 5.0 * NorthPole.EAVES, 0))
		var first := out.size()
		_striped(out, pillar, 3.6, null, RED if n % 2 else GREEN)
		for k in range(first, out.size()):
			out[k].soft()
		# The roof, wood below and snow on top
		var eave := (low_a + low_b) * 0.5 + Vector3(0, NorthPole.EAVES, 0) + (across_a + across_b) * side * 4.0 - Vector3(0, 3, 0)
		var ridge := (a + b) * 0.5 + Vector3(0, NorthPole.RIDGE, 0)
		var climb := (ridge - eave).slide(line)
		var long := a.distance_to(b) * 0.5 + 6.0
		var tilt := Basis(line, climb.normalized().cross(line), climb.normalized())
		var slope := Solid.block((eave + ridge) * 0.5, Vector3(long, 2.5, climb.length() * 0.5 + 1.5), tilt).painted(WOOD.lightened(0.1))
		out.append(slope)
		var outward := tilt.y * signf(tilt.y.y)
		out.append(Solid.block((eave + ridge) * 0.5 + outward * 4.5, Vector3(long, 2.6, climb.length() * 0.5 + 3.0), tilt).painted(SNOW).soft())
		if side > 0.0 and n % 3 == 0: # a chimney
			var stack := eave.lerp(ridge, 0.5)
			_striped(out, PackedVector3Array([stack, stack + Vector3(0, 13, 0), stack + Vector3(0, 26, 0), stack + Vector3(0, 39, 0)]), 7.5)
			for k in 3:
				_ball(out, stack + Vector3(k * 6, 50 + k * 15, k * 4), 7.0 + k * 3.0, WHITE, null, 0.15).soft()
		_ball(out, eave + outward * 7.0, 3.0, TOYS[(n / 2) % 4].lightened(0.2), null, 1.0).soft()
		# The belt, and one present that rides to the next joint, where it goes through a wrapping machine
		var belt_a := a + across_a * side * (wide_a - 14.0)
		var belt_b := b + across_b * side * (wide_b - 14.0)
		out.append(Landmarks._plate(belt_a + Vector3(0, 9, 0), belt_b + Vector3(0, 9, 0), belt_a.direction_to(belt_b).cross(Vector3.UP).normalized(), 9.0, 9.0).painted(DARK))
		for z: float in [-9.0, 9.0]:
			var edge := belt_a.direction_to(belt_b).cross(Vector3.UP).normalized() * z
			out.append(Landmarks._plate(belt_a + edge + Vector3(0, 17, 0), belt_b + edge + Vector3(0, 17, 0), wall_up, 2.4, 1.0).painted(GOLD).soft())
		var ride := Solid.Motion.new()
		ride.path = PackedVector3Array([belt_a + Vector3(0, 26, 0), belt_b + Vector3(0, 26, 0)])
		ride.hub = belt_a + Vector3(0, 26, 0)
		ride.pace = TAU / BELT_SECONDS
		ride.lively = true
		_present(out, ride.hub, Vector3(7.5, 7.5, 7.5), Basis(line, up, line.cross(up)), n / 7 + int(side), ride)
		var maker := Basis(across_a, Vector3.UP, across_a.cross(Vector3.UP))
		_box(out, belt_a + Vector3(0, 27, 0), Vector3(12, 14, 9), maker, TOYS[(n / 5 + int(side) + 1) % 4])
		_box(out, belt_a + Vector3(0, 42, 0), Vector3(13, 1.6, 10), maker, WHITE).soft()
		_ball(out, belt_a + Vector3(0, 46, 0), 3.2, Color("ff5a4a") if n % 2 else Color("5ae07a"), null, 1.0).soft()
		if (n / 3 + int(side > 0.0)) % 3 == 0: # somebody at work
			var spot := belt_a.lerp(belt_b, 0.5) - (across_a + across_b) * side * 9.0 + Vector3(0, 1, 0)
			_elf(out, spot, across_a * side, 15.0, n % 3, null, n % 6)
	# Boards on the floor with a carpet, and a beam with lights under the roof
	var beside := line.cross(Vector3.UP).normalized()
	out.append(Landmarks._plate(a - over, b + over, beside, maxf(wide_a, wide_b), 3.0).painted(WOOD.lightened(0.18 if n % 2 else 0.1)))
	out.append(Landmarks._plate(a, b, beside, 17.0, 3.5).painted(RED).soft())
	var high := Vector3(0, NorthPole.EAVES - 1.0, 0)
	_box(out, a + high, Vector3(wide_a, 2.6, 2.6), Basis(across_a, Vector3.UP, across_a.cross(Vector3.UP)), WOOD.darkened(0.15))
	for k in 6:
		var x := lerpf(-0.8, 0.8, k / 5.0)
		_ball(out, a + high + across_a * x * wide_a - Vector3(0, 7, 0), 3.0, TOYS[(k + n) % 4].lightened(0.25), null, 1.0).soft()


## The front of the workshop, at either end: doors that always stand open, a gable with a star, lights.
static func front(out: Array[Solid], land: NorthPole, p: Vector2, look: Vector2, from: Vector3) -> void:
	const HALF := 62.0 ## of the doorway
	var foot := Vector3(p.x, land.hall_floor(p.x, p.y), p.y) - from
	var x2 := land._slope(p).normalized()
	var across := Vector3(x2.x, 0, x2.y)
	var ahead := across.cross(Vector3.UP)
	ahead *= signf(ahead.dot(Vector3(look.x, 0, look.y)))
	var turned := MineWorks._turned(across)
	var wide := land.hall_at(p.x, p.y)
	var at := func(x: float, y: float, z := 0.0) -> Vector3: return foot + across * x + Vector3(0, y, 0) + ahead * z
	for side: float in [-1.0, 1.0]:
		var end := wide + 46.0
		_box(out, at.call(side * (HALF + end) * 0.5, NorthPole.EAVES * 0.5 - 12.0), Vector3((end - HALF) * 0.5, NorthPole.EAVES * 0.5 + 12.0, 5), turned, WALL)
		_box(out, at.call(side * (wide + end) * 0.5, NorthPole.EAVES + 2.0), Vector3((end - wide) * 0.5 + 2.0, 4, 9), turned, SNOW)
		_box(out, at.call(side * (HALF + wide) * 0.5, 74.0, 0.0), Vector3(9, 17, 6), turned, GLOW, 0.85).soft()
		_box(out, at.call(side * (HALF + wide) * 0.5, 55.0, 0.0), Vector3(12, 2.4, 9), turned, SNOW).soft()
		var pillar := PackedVector3Array()
		for k in 8:
			pillar.append(at.call(side * (HALF + 7.0), lerpf(-10.0, NorthPole.DOOR + 8.0, k / 7.0), 9.0))
		_striped(out, pillar, 7.0)
		_ball(out, at.call(side * (HALF + 7.0), NorthPole.DOOR + 18.0, 9.0), 10.0, GOLD, null, 0.8)
		_elf(out, at.call(side * (HALF + 22.0), 1.0, 22.0), ahead, 22.0, 1 + int(side), null, side + 1.0)
	_box(out, at.call(0.0, (NorthPole.DOOR + NorthPole.EAVES) * 0.5 + 2.0), Vector3(wide + 4.0, (NorthPole.EAVES - NorthPole.DOOR) * 0.5 + 3.0, 6), turned, WHITE)
	for k in 5: # the gable, in steps under its slopes
		var low := lerpf(NorthPole.EAVES, NorthPole.RIDGE, k / 5.0)
		_box(out, at.call(0.0, low + 5.0), Vector3(wide * (1.0 - (k + 0.55) / 5.0) + 6.0, 5.6, 5), turned, WALL)
	for side: float in [-1.0, 1.0]:
		var eave: Vector3 = at.call(side * (wide + 12.0), NorthPole.EAVES - 1.0, 3.0)
		var ridge: Vector3 = at.call(0.0, NorthPole.RIDGE + 7.0, 3.0)
		out.append(Landmarks._plate(eave, ridge, ahead, 11.0, 4.0).painted(SNOW))
	var star: Vector3 = at.call(0.0, NorthPole.RIDGE + 26.0, 3.0)
	for k in 5:
		var a := TAU * k / 5.0
		_bar(out, star, star + (across * sin(a) + Vector3.UP * cos(a)) * 17.0, 6.5, 0.6, GOLD, null, 5).glow = 0.95
	for k in 14: # a wreath over the doors
		var a := TAU * k / 14.0
		var q: Vector3 = at.call(sin(a) * 15.0, 146.0 + cos(a) * 15.0, 7.0)
		_ball(out, q, 5.5, PINE).soft()
		if k % 2:
			_ball(out, q + ahead * 5.0, 2.2, RED, null, 0.7).soft()
	for k in 17: # lights around them
		var t := k / 16.0 * 3.0
		var spot := Vector2(-HALF - 0.0, t * NorthPole.DOOR) if t < 1.0 else Vector2(lerpf(-HALF, HALF, t - 1.0), NorthPole.DOOR + 2.0) if t < 2.0 else Vector2(HALF, (3.0 - t) * NorthPole.DOOR)
		_ball(out, at.call(spot.x, spot.y, 8.0), 3.0, [Color("ff5a4a"), Color("ffd24a"), Color("5ae07a"), Color("5aa8ff")][k % 4], null, 1.0).soft()


## A press that stamps toys over one half of the hall. Only ever one at a place, so that
## there is time to swerve.
static func _presses(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	var side := _side(rng)
	var n := rng.randi() % 2
	var cut := RockFeatures.Cut.new(site)
	var turned := MineWorks._turned(cut.across)
	var low := cut.foot(0.0).y + 4.0
	var wide := (site.land as NorthPole).hall_at(site.at.x + cut.middle.x, site.at.z + cut.middle.z)
	var stamp := Solid.Motion.new()
	stamp.drift = Vector3(0, 30, 0)
	stamp.pace = rng.randf_range(1.2, 1.45)
	stamp.phase = rng.randf() * TAU + n * PI
	var middle := side * (wide - 27.0 + 2.0) * 0.5 # from 2 m beyond the middle to the belt
	var half := (wide - 27.0 - 2.0) * 0.5
	var color: Color = [RED, GREEN, Color("3f78d8")][rng.randi() % 3]
	var head := cut.flat(middle, low + 58.0)
	_box(out, head, Vector3(half, 11, 21), turned, color, 0.0, stamp)
	_box(out, head - Vector3(0, 13, 0), Vector3(half * 0.92, 3, 19), turned, GOLD, 0.15, stamp)
	for z: float in [-1.0, 1.0]:
		for k in 4: # stripes that can be seen coming
			_box(out, head + cut.along * z * 21.2 + cut.across * (k - 1.5) * half * 0.5, Vector3(half * 0.11, 11.2, 0.6), Basis(cut.along, 0.5 * z) * turned, WHITE, 0.3, stamp).soft()
	for x: float in [-0.5, 0.5]:
		_drum(out, head + cut.across * half * x + Vector3(0, 10, 0), head + cut.across * half * x + Vector3(0, 74, 0), 6.0, 6.0, WHITE, stamp, 8)
		_drum(out, cut.flat(middle + half * x, low + 108.0), cut.flat(middle + half * x, low + 140.0), 10.0, 12.0, GOLD, null, 8)
	_box(out, cut.flat(middle, low + 5.0), Vector3(half * 0.9, 4, 18), turned, DARK)
	for k in 2:
		_present(out, cut.flat(middle + (k * 2 - 1) * half * 0.42, low + 14.0), Vector3(6, 5, 6), turned, n * 2 + k + 1, null, false)
	_drum(out, cut.flat(middle, low - 2.0), cut.flat(middle, low + 1.4), half * 1.15, half * 1.15, GOLD, null, 12).soft()


## A crane with a present on the hook, swinging across the hall.
static func _cranes(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	var first := rng.randf() * TAU
	var n := rng.randi() % 2
	var cut := RockFeatures.Cut.new(site)
	var turned := MineWorks._turned(cut.across)
	var wide := (site.land as NorthPole).hall_at(site.at.x + cut.middle.x, site.at.z + cut.middle.z)
	var low := cut.foot(0.0).y + 4.0
	var hang := cut.flat((n * 2 - 1) * 10.0, low + 124.0)
	for z: float in [-6.0, 6.0]:
		_box(out, cut.flat(0.0, low + 128.0, z), Vector3(wide, 3, 2), turned, GOLD)
	_box(out, hang + Vector3(0, 1, 0), Vector3(11, 6, 9), turned, RED)
	var swing := Solid.Motion.new()
	swing.hub = hang
	swing.axle = cut.along
	swing.swing = 0.58
	swing.pace = 1.2
	swing.phase = first + n * PI
	for x: float in [-3.0, 3.0]:
		_bar(out, hang + cut.across * x, hang + cut.across * x - Vector3(0, 50, 0), 1.1, 1.1, DARK, swing, 5)
	_drum(out, hang - Vector3(0, 48, 0), hang - Vector3(0, 53, 0), 6.0, 10.0, GOLD, swing, 8)
	_present(out, hang - Vector3(0, 66, 0), Vector3(14, 13, 14), turned, rng.randi() % 6, swing)
	_ball(out, hang + Vector3(0, -5, 10), 2.6, Color("ff5a4a"), null, 1.0).soft()


## A hoop of ribbon that turns, with bows to mind.
static func _hoops(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	var n := rng.randi() % 2
	const ROUND := 55.0
	var cut := RockFeatures.Cut.new(site)
	var turned := MineWorks._turned(cut.across)
	var hub := cut.foot(0.0).y + 62.0
	var middle := cut.flat((n * 2 - 1) * 6.0, hub)
	var turn := Solid.Motion.new()
	turn.hub = middle
	turn.axle = cut.along
	turn.spin = (0.9 if n else -0.9)
	var color: Color = [Color("b45ad0"), Color("3f78d8"), GREEN][rng.randi() % 3]
	var points := PackedVector3Array()
	for k in 19:
		var a := TAU * k / 18.0
		points.append(middle + (cut.across * cos(a) + Vector3.UP * sin(a)) * ROUND)
	_striped(out, points, 4.6, turn, color)
	for k in 3:
		var a := TAU * k / 3.0
		var way := cut.across * cos(a) + Vector3.UP * sin(a)
		var knot := middle + way * (ROUND - 4.0)
		var round_ := way.cross(cut.along)
		_ball(out, knot, 5.0, GOLD, turn, 0.4)
		for s: float in [-1.0, 1.0]:
			_bar(out, knot, knot + round_ * s * 12.0 - way * 5.0, 2.0, 5.0, GOLD, turn, 6).glow = 0.3
	for s: float in [-1.0, 1.0]: # the rollers it runs on
		_drum(out, middle + cut.across * s * 34.0 - Vector3(0, 52, 0) - cut.along * 7.0, middle + cut.across * s * 34.0 - Vector3(0, 52, 0) + cut.along * 7.0, 7.0, 7.0, RED, null, 9)
		_box(out, Vector3(0, -8, 0) + middle + cut.across * s * 36.0 - Vector3(0, 52, 0), Vector3(8, 7, 11), turned, DARK)


# On the plains --------------------------------------------------------------------------------------------

## A Christmas tree as tall as a tower, with presents under it.
static func _great_tree(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	_drum(out, Vector3(0, -14, 0), Vector3(0, 34, 0), 13.0, 11.0, WOOD, null, 9)
	for n in 6:
		var low := 24.0 + n * 25.0
		var wide := 66.0 - n * 10.0
		var tier := _drum(out, Vector3(0, low, 0), Vector3(0, low + 38.0, 0), wide, wide * 0.28, PINE if n % 2 else Color("357f52"), null, 11)
		tier.rough = 0.5
		_drum(out, Vector3(0, low + 20.0, 0), Vector3(0, low + 39.0, 0), wide * 0.66, wide * 0.3, SNOW, null, 11).soft()
		var count := 11 - n
		for k in count:
			var a := TAU * (k + n * 0.4) / count
			var p := Vector3(cos(a) * wide * 0.98, low + 1.0, sin(a) * wide * 0.98)
			if k % 2:
				_ball(out, p, 5.0, TOYS[(k + n) % 6], null, 0.45).soft()
			else:
				_ball(out, p + Vector3(0, 3, 0), 2.6, GLOW, null, 1.0).soft()
	var top := Vector3(0, 198, 0)
	for k in 5:
		var a := TAU * k / 5.0
		_bar(out, top, top + (site.across * sin(a) + Vector3.UP * cos(a)) * 19.0, 7.0, 0.7, GOLD, null, 5).glow = 0.95
	for n in 9:
		var a := TAU * n / 9.0 + rng.randf_range(-0.2, 0.2)
		var p := Vector3(cos(a), 0, sin(a)) * rng.randf_range(70, 92)
		var half := rng.randf_range(8, 14)
		p.y = site.ground(p) + half - 2.0
		_present(out, p, Vector3(half, half, half), Basis(Vector3.UP, rng.randf() * TAU), n)


## A street of gingerbread houses, icing on their roofs. It is open down the middle.
static func _gingerbread(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	var aside := 106.0 if site.wall > 0.0 else 78.0 # with room between them where canyons meet
	for n in 6:
		var side := 1.0 if n % 2 else -1.0
		var foot := site.spot(side * aside, (n / 2 - 1) * 86.0, -6.0)
		var turned := Basis(site.across, Vector3.UP, site.across.cross(Vector3.UP))
		var tall := rng.randf_range(40, 58)
		_box(out, foot + Vector3(0, tall * 0.5, 0), Vector3(25, tall * 0.5 + 4.0, 29), turned, GINGER)
		var inward := -site.across * side
		for s: float in [-1.0, 1.0]:
			var eave := foot + Vector3(0, tall + 1.0, 0) + site.across * s * 31.0
			var ridge := foot + Vector3(0, tall + 33.0, 0)
			out.append(Landmarks._plate(eave, ridge, site.along, 33.0, 4.5).painted(SNOW, 0.1))
			for k in 4:
				_ball(out, eave + site.along * (k - 1.5) * 18.0 + Vector3(0, 3, 0), 4.2, TOYS[(k + n) % 6], null, 0.45).soft()
		for z: float in [-1.0, 1.0]:
			_box(out, foot + Vector3(0, tall + 10.0, 0) + site.along * z * 24.0, Vector3(16, 9, 3), turned, GINGER)
			_box(out, foot + inward * 25.4 + site.along * z * 16.0 + Vector3(0, tall * 0.55, 0), Vector3(0.8, 6.5, 6), turned, GLOW, 0.9).soft()
		_box(out, foot + inward * 25.4 + Vector3(0, 15, 0), Vector3(0.9, 13, 6.5), turned, RED).soft()
		var stack := foot + Vector3(0, tall + 10.0, 0) + site.across * side * 15.0
		_striped(out, PackedVector3Array([stack, stack + Vector3(0, 11, 0), stack + Vector3(0, 22, 0), stack + Vector3(0, 33, 0)]), 5.0)
		for k in 3:
			_ball(out, stack + Vector3(k * 5, 42 + k * 12, k * 3), 5.0 + k * 2.0, WHITE, null, 0.15).soft()
		_cane(out, site.spot(side * (aside - 32.0), (n / 2 - 1) * 86.0 + 40.0, -4.0), 34.0, inward, 2.6, null, RED if n % 4 < 2 else GREEN)


## Two snowmen with hats and scarves.
static func _snowmen(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	for n in 2:
		var side := n * 2.0 - 1.0
		var foot := site.spot(side * (98.0 if site.wall > 0.0 else 84.0), side * 34.0)
		var front := (site.along * _side(rng) - site.across * side * 0.6).normalized()
		var right := front.cross(Vector3.UP)
		_ball(out, foot + Vector3(0, 24, 0), 33.0, SNOW).sides = 11
		_ball(out, foot + Vector3(0, 68, 0), 24.0, SNOW).sides = 11
		_ball(out, foot + Vector3(0, 102, 0), 17.0, SNOW).sides = 10
		_drum(out, foot + Vector3(0, 84, 0), foot + Vector3(0, 91, 0), 18.0, 17.0, RED if n else GREEN, null, 11)
		_bar(out, foot + Vector3(0, 87, 0) + front * 17.0 + right * 6.0, foot + Vector3(0, 60, 0) + front * 25.0 + right * 10.0, 5.0, 4.5, RED if n else GREEN, null, 5).soft()
		_bar(out, foot + Vector3(0, 101, 0) + front * 15.0, foot + Vector3(0, 99, 0) + front * 33.0, 3.4, 0.5, Color("f08030"), null, 6)
		for x: float in [-6.0, 6.0]:
			_ball(out, foot + Vector3(0, 107, 0) + front * 15.0 + right * x, 2.6, DARK).soft()
			_bar(out, foot + Vector3(0, 74, 0) + right * x * 3.4, foot + Vector3(0, 96, 0) + right * x * 8.0, 2.4, 1.2, WOOD.darkened(0.3), null, 5)
		for y in 3:
			_ball(out, foot + Vector3(0, 56 + y * 11, 0) + front * (22.5 - absf(y - 1) * 1.5), 2.8, DARK).soft()
		_drum(out, foot + Vector3(0, 114, 0), foot + Vector3(0, 117, 0), 21.0, 21.0, DARK, null, 11)
		_drum(out, foot + Vector3(0, 117, 0), foot + Vector3(0, 140, 0), 13.0, 14.0, DARK, null, 11)
		_drum(out, foot + Vector3(0, 117, 0), foot + Vector3(0, 122, 0), 13.7, 13.9, RED, null, 11).soft()
