class_name CretaceousWorks
extends RefCounted
## What lives and grows in the Cretaceous, made of Solids: larger than life, so that it can
## be told apart at speed. The same rule as for RockFeatures: always leave a way through at least
## 90 m wide, whatever moves.

const KINDS: Array[String] = ["sauropods", "titan", "rex", "redwoods", "fallen_giant", "root_gate", "veil", "boneyard",
	"geysers", "stampede", "flock", "mosasaurs", "long_necks", "turtles", "sea_stacks",
	"herd", "vines", "ledges", "hollow_giant", "windfall", "canopy"]

const HIDE: Array[Color] = [Color("a9b782"), Color("d0ab78"), Color("94b0b8"), Color("c49a84")]
const SADDLE: Array[Color] = [Color("6f8452"), Color("9c6f48"), Color("5c7c8c"), Color("8a5a54")]
const BELLY := Color("d8c9a0")
const BONE := Color("ece2c8")
const BARK := Color("a8704e")
const LEAVES: Array[Color] = [Color("4d8638"), Color("6ba042"), Color("3c7338")]
const MOSS := Color("7f9f3e")
const WATER := Color("e4f6f4")
const FLESH := 0.35 ## how uneven a hide is
const FOREST := 0.8 ## and bark


## An animal being put together, in a space of its own: x to its right, y up, z the way it looks.
class Beast:
	var out: Array[Solid]
	var foot: Vector3
	var way: Vector3
	var right: Vector3
	var size: float
	var body: Solid.Motion ## what all of it goes by, or null

	func _init(into: Array[Solid], at: Vector3, facing: Vector3, scale: float, moves: Solid.Motion = null) -> void:
		out = into
		foot = at
		way = Vector3(facing.x, 0, facing.z).normalized()
		right = way.cross(Vector3.UP)
		size = scale
		body = moves

	func p(x: float, y: float, z: float) -> Vector3:
		return foot + (right * x + Vector3.UP * y + way * z) * size

	func limb(a: Vector3, b: Vector3, ra: float, rb: float, color: Color, by: Solid.Motion = null) -> Solid:
		var s := Solid.bar(p(a.x, a.y, a.z), p(b.x, b.y, b.z), ra * size, rb * size).painted(color, FLESH).moving(by if by else body)
		s.sides = 8
		out.append(s)
		return s

	func eye(at: Vector3, r: float, by: Solid.Motion = null, color := Color("ffcf4a")) -> void:
		var s := Solid.ball(p(at.x, at.y, at.z), r * size).painted(color, 0.0, 0.5).soft().moving(by if by else body)
		s.sides = 6
		out.append(s)

	## A flat piece between two edges that run along `edge`.
	func flap(a: Vector3, b: Vector3, edge: Vector3, half: float, thick: float, color: Color, by: Solid.Motion = null) -> Solid:
		var s := Landmarks._plate(p(a.x, a.y, a.z), p(b.x, b.y, b.z), _square(b - a, edge), half * size, thick * size).painted(color, 0.1).moving(by if by else body)
		out.append(s)
		return s

	func _square(along: Vector3, edge: Vector3) -> Vector3:
		var line := (right * along.x + Vector3.UP * along.y + way * along.z).normalized()
		return (right * edge.x + Vector3.UP * edge.y + way * edge.z).slide(line).normalized()

	## A joint: swings about a line through a place, `turn` radians to both sides.
	func joint(at: Vector3, axle: Vector3, turn: float, pace: float, phase: float, on: Solid.Motion = null) -> Solid.Motion:
		var m := Solid.Motion.new()
		m.hub = p(at.x, at.y, at.z)
		m.axle = (right * axle.x + Vector3.UP * axle.y + way * axle.z).normalized()
		m.swing = turn
		m.pace = pace
		m.phase = phase
		m.rides = on if on else body
		m.lively = true
		return m


static func make(kind: String, site: Features.Site, rng: RandomNumberGenerator) -> Array[Solid]:
	if site.room <= 0.0 and not Landmarks._level(site, 60.0):
		return []
	var out: Array[Solid] = []
	match kind:
		"sauropods": _sauropods(out, site, rng)
		"titan": _titan(out, site, rng)
		"rex": _rex(out, site, rng)
		"redwoods": _redwoods(out, site, rng)
		"fallen_giant": _fallen_giant(out, site, rng)
		"root_gate": _root_gate(out, site, rng)
		"veil": _veil(out, site, rng)
		"boneyard": _boneyard(out, site, rng)
		"geysers": _geysers(out, site, rng)
		"stampede": _stampede(out, site, rng)
		"flock": _flock(out, site, rng)
		"mosasaurs": _mosasaurs(out, site, rng)
		"long_necks": _long_necks(out, site, rng)
		"turtles": _turtles(out, site, rng)
		"sea_stacks": _sea_stacks(out, site, rng)
		"herd": _herd(out, site, rng)
		"vines": _vines(out, site, rng)
		"ledges": _ledges(out, site, rng)
		"hollow_giant": _hollow_giant(out, site, rng)
		"windfall": _windfall(out, site, rng)
		"canopy": _canopy(out, site, rng)
	return out


static func _alarm(site: Features.Site, kind: String, middle: Vector3) -> Solid.Alarm:
	return Solid.alarm(hash([site.land.dice, site.at.snapped(Vector3.ONE), kind]), kind, middle, 0.0)


# Animals ------------------------------------------------------------------------------------------

## A long-neck. Its shoulders are 10 units high, its head 27.
static func _sauropod(out: Array[Solid], foot: Vector3, facing: Vector3, size: float, coat: int, sway: float, rng: RandomNumberGenerator, walks: Solid.Motion = null) -> void:
	var b := Beast.new(out, foot, facing, size, walks)
	var hide := HIDE[coat]
	var saddle := SADDLE[coat]
	b.limb(Vector3(0, 9.2, -5.5), Vector3(0, 10.0, 0), 3.4, 4.2, hide)
	b.limb(Vector3(0, 10.0, 0), Vector3(0, 10.6, 5.5), 4.2, 3.2, hide)
	b.limb(Vector3(0, 11.0, -5.5), Vector3(0, 12.0, 4.5), 2.4, 2.9, saddle)
	b.limb(Vector3(0, 7.9, -3.5), Vector3(0, 8.6, 3.5), 2.9, 2.9, BELLY)
	for n in 4:
		var x := -2.5 if n % 2 else 2.5
		var z := 5.0 if n < 2 else -5.5
		var step := b.joint(Vector3(x, 9.0, z), Vector3.RIGHT, 0.24, 1.5, (PI if n in [1, 2] else 0.0)) if walks else null
		b.limb(Vector3(x, 8.6, z), Vector3(x * 1.05, 4.4, z + (0.5 if z > 0.0 else -0.6)), 1.75, 1.3, hide, step)
		b.limb(Vector3(x * 1.05, 4.4, z + (0.5 if z > 0.0 else -0.6)), Vector3(x * 1.05, -0.8, z), 1.25, 1.45, hide, step)
	# The tail, in two joints
	var phase := rng.randf() * TAU
	var tail := b.joint(Vector3(0, 9.0, -8.0), Vector3.UP, 0.22, 0.7, phase)
	var whip := b.joint(Vector3(0, 6.4, -15.0), Vector3.UP, 0.35, 0.7, phase - 0.9, tail)
	b.limb(Vector3(0, 9.4, -7.0), Vector3(0, 6.4, -15.0), 2.6, 1.3, hide, tail)
	b.limb(Vector3(0, 6.4, -15.0), Vector3(0, 4.6, -22.0), 1.25, 0.6, hide, whip)
	b.limb(Vector3(0, 4.6, -22.0), Vector3(0, 4.4, -28.0), 0.6, 0.12, saddle, whip)
	_neck(b, Vector3(0, 11.4, 7.0), Vector3(0, 17.0, 11.5), Vector3(0, 22.6, 14.0), hide, saddle, sway, rng)


## A neck of two joints and a small head. All of it turns about a line straight up.
static func _neck(b: Beast, from: Vector3, bend: Vector3, top: Vector3, hide: Color, stripe: Color, sway: float, rng: RandomNumberGenerator) -> void:
	var phase := rng.randf() * TAU
	var pace := rng.randf_range(0.55, 0.8)
	var low := b.joint(from, Vector3.UP, sway, pace, phase)
	var high := b.joint(bend, Vector3.UP, sway * 0.8, pace, phase - 0.7, low)
	var nod := b.joint(top, Vector3.RIGHT, 0.22, pace * 1.7, phase, high)
	b.limb(from, bend, 2.3, 1.55, hide, low)
	b.limb(bend, top, 1.5, 1.05, hide, high)
	b.limb(from + Vector3(0, 1.0, -0.5), bend + Vector3(0, 0.7, -0.6), 1.7, 1.15, stripe, low)
	b.limb(bend + Vector3(0, 0.6, -0.5), top + Vector3(0, 0.4, -0.4), 1.1, 0.75, stripe, high)
	b.limb(top, top + Vector3(0, 0.7, 1.4), 1.25, 1.2, hide, nod)
	b.limb(top + Vector3(0, 0.6, 1.4), top + Vector3(0, 0.0, 4.0), 1.1, 0.75, hide, nod)
	b.limb(top + Vector3(0, -0.5, 1.2), top + Vector3(0, -0.7, 3.5), 0.7, 0.5, BELLY, nod)
	for side: float in [-1.0, 1.0]:
		b.eye(top + Vector3(side * 0.95, 1.0, 1.9), 0.32, nod)


## A herd, left and right in turn, with necks that swing across the way.
static func _sauropods(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	var side := Landmarks._side(rng)
	var room := maxf(Landmarks._room(site), 120.0)
	var coat := rng.randi() % 4
	for n in 3:
		var size := rng.randf_range(4.1, 5.0) * (0.62 if n == 1 else 1.0)
		var foot := Landmarks._spot(site, side * (room - 26.0), (n - 1) * 150.0)
		# The body stands beside the way; the neck reaches out over it
		var facing := (-site.across * side + site.along * rng.randf_range(0.7, 1.3) * (1.0 if n % 2 else -1.0)).normalized()
		_sauropod(out, foot, facing, size, coat, 0.42, rng)
		side = -side


## One so large that it stands across the whole way. The way is under its belly.
static func _titan(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	var facing := site.along * Landmarks._side(rng)
	var b := Beast.new(out, Vector3.ZERO, facing, 1.0)
	var hide := Color("bfa88c")
	var saddle := Color("8a6c5c")
	b.limb(Vector3(0, 156, -60), Vector3(0, 162, 0), 32, 38, hide)
	b.limb(Vector3(0, 162, 0), Vector3(0, 160, 56), 38, 30, hide)
	b.limb(Vector3(0, 172, -56), Vector3(0, 180, 50), 25, 28, saddle)
	b.limb(Vector3(0, 146, -40), Vector3(0, 146, 40), 26, 26, BELLY)
	for n in 4:
		var x := -66.0 if n % 2 else 66.0
		var z := 54.0 if n < 2 else -58.0
		var ground := site.ground(b.right * x * 1.12 + b.way * z)
		b.limb(Vector3(x * 0.36, 154, z), Vector3(x * 0.98, 118, z), 21, 17, hide)
		b.limb(Vector3(x * 0.98, 118, z), Vector3(x * 1.06, 58, z + (4.0 if z > 0.0 else -5.0)), 16.5, 12.5, hide)
		b.limb(Vector3(x * 1.06, 58, z + (4.0 if z > 0.0 else -5.0)), Vector3(x * 1.12, ground - 6.0, z), 12, 14.5, hide)
		for toe in 3:
			b.limb(Vector3(x * 1.12 + (toe - 1) * 9.0, ground + 2.0, z + 11.0), Vector3(x * 1.12 + (toe - 1) * 9.0, ground - 2.0, z + 17.0), 4.6, 4.0, BONE)
	var phase := rng.randf() * TAU
	var tail := b.joint(Vector3(0, 154, -80), Vector3.UP, 0.18, 0.5, phase)
	var whip := b.joint(Vector3(0, 142, -150), Vector3.UP, 0.28, 0.5, phase - 0.8, tail)
	b.limb(Vector3(0, 158, -78), Vector3(0, 142, -150), 25, 13, hide, tail)
	b.limb(Vector3(0, 142, -150), Vector3(0, 138, -240), 12.5, 3, saddle, whip)
	var sized := Beast.new(out, Vector3(0, 60, 0) + facing * 32.0, facing, 5.6)
	_neck(sized, Vector3(0, 18.5, 8.0), Vector3(0, 23.0, 15.0), Vector3(0, 25.4, 23.0), hide, saddle, 0.26, rng)
	for n in 6: # moss and small trees have settled on its back
		var at := Vector3(rng.randf_range(-14, 14), 201 - n % 2 * 5, n * 19.0 - 48.0)
		out.append(Solid.ball(b.p(at.x, at.y, at.z), rng.randf_range(8, 13)).painted(LEAVES[n % 3], 1.0).soft())


## A T. rex among the trees. They shake, and then it lunges at whoever flies low past them.
static func _rex(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	const SIZE := 9.5
	var side := Landmarks._side(rng)
	var room := maxf(Landmarks._room(site), 125.0)
	var foot := Landmarks._spot(site, side * (room + 22.0), 0.0)
	foot.y = minf(foot.y, 22.0)
	var inward := -site.across * side
	var alarm := _alarm(site, "rex", foot + inward * 105.0 + Vector3(0, 62, 0))
	var lunge := Solid.Motion.new()
	lunge.alarm = alarm
	var there := Landmarks._spot(site, side * (room - 60.0), 0.0) # down the bank, where it comes to stand
	lunge.drift = inward * 82.0 + Vector3(0, clampf(there.y - foot.y, -24.0, 4.0), 0)
	lunge.delay = 0.75
	lunge.attack = 0.5
	lunge.hold = 1.1
	lunge.release = 2.2
	lunge.lively = true
	lunge.hub = foot # shot dead, it falls on its side
	lunge.topple = inward * (1.0 if rng.randf() < 0.5 else -1.0)
	lunge.lift = 10.0
	var b := Beast.new(out, foot, inward + site.along * rng.randf_range(-0.25, 0.25), SIZE, lunge)
	var hide := Color("c0703f")
	var stripe := Color("6e3a30")
	b.limb(Vector3(0, 5.2, -0.6), Vector3(0, 5.6, 2.4), 1.5, 1.45, hide)
	b.limb(Vector3(0, 6.0, -0.8), Vector3(0, 6.5, 2.3), 0.95, 0.95, stripe)
	b.limb(Vector3(0, 4.7, 0.2), Vector3(0, 4.9, 2.6), 1.1, 1.0, BELLY)
	b.limb(Vector3(0, 5.2, -0.4), Vector3(0, 5.1, -4.8), 1.38, 0.65, hide)
	b.limb(Vector3(0, 5.1, -4.4), Vector3(0, 5.6, -8.4), 0.66, 0.08, stripe)
	for x: float in [-1.15, 1.15]:
		b.limb(Vector3(x, 5.0, -0.1), Vector3(x * 1.1, 2.9, 1.0), 1.0, 0.62, hide)
		b.limb(Vector3(x * 1.1, 2.9, 1.0), Vector3(x * 1.1, 1.0, -0.4), 0.55, 0.36, hide)
		b.limb(Vector3(x * 1.1, 1.0, -0.4), Vector3(x * 1.1, -0.2, 0.7), 0.34, 0.45, hide)
		b.limb(Vector3(x * 0.8, 4.7, 2.9), Vector3(x * 0.8, 4.0, 3.5), 0.24, 0.14, hide)
	b.limb(Vector3(0, 5.9, 2.4), Vector3(0, 7.2, 3.9), 1.2, 0.95, hide)
	b.limb(Vector3(0, 6.7, 2.0), Vector3(0, 7.9, 3.6), 0.75, 0.6, stripe)
	# Head up, jaws opening as it comes
	b.limb(Vector3(0, 7.3, 4.0), Vector3(0, 7.45, 5.0), 0.98, 0.95, hide)
	b.limb(Vector3(0, 7.45, 5.0), Vector3(0, 7.2, 7.0), 0.82, 0.52, hide)
	var bite := b.joint(Vector3(0, 6.8, 4.2), Vector3.RIGHT, 0.62, 1.0, 0.0)
	bite.alarm = alarm
	bite.delay = 0.7
	bite.attack = 0.35
	bite.hold = 0.6
	bite.release = 0.16
	if (Basis(bite.axle, 0.5) * b.way).y > 0.0: # downward
		bite.swing = -bite.swing
	b.limb(Vector3(0, 6.5, 4.4), Vector3(0, 6.25, 6.7), 0.6, 0.4, BELLY, bite)
	for x: float in [-1.0, 1.0]:
		b.eye(Vector3(x * 0.78, 7.95, 4.9), 0.2, null, Color("ffd23c"))
		b.limb(Vector3(x * 0.5, 8.15, 4.6), Vector3(x * 0.45, 8.1, 5.6), 0.22, 0.16, stripe)
		for n in 4:
			var tooth := b.limb(Vector3(x * (0.55 - n * 0.05), 6.85, 5.0 + n * 0.55), Vector3(x * (0.55 - n * 0.05), 6.35, 5.05 + n * 0.55), 0.13, 0.02, BONE)
			tooth.sides = 4
			tooth.soft()
	# The trees it waits behind: their crowns shake when it stirs
	var wake := Solid.Motion.new() # and lean aside as it breaks through
	wake.tremble = 0.05
	wake.alarm = alarm
	wake.hub = foot + Vector3(0, 5, 0)
	wake.axle = site.along
	wake.swing = 0.28 * signf(site.along.cross(Vector3.UP).dot(inward))
	wake.delay = 0.0
	wake.attack = 0.9
	wake.hold = 1.4
	wake.release = 2.0
	wake.lively = true
	for n in 6:
		var at := Landmarks._spot(site, side * (room + rng.randf_range(4, 26)), (n - 2.5) * 31.0, -5.0)
		var tall := rng.randf_range(62, 98)
		var inner := absf(n - 2.5) < 2.0
		out.append(Solid.bar(at, at + Vector3(0, tall, 0), 5.0, 2.4).painted(BARK, FOREST).moving(wake if inner else null).soft())
		for k in 3:
			var crown := Solid.ball(at + Vector3(rng.randf_range(-9, 9), tall - 24.0 + k * 13.0, rng.randf_range(-9, 9)), 19.0 - k * 3.5).painted(LEAVES[(n + k) % 3], 1.0).soft()
			out.append(crown.moving(wake if inner else null))


static func _triceratops(out: Array[Solid], foot: Vector3, facing: Vector3, size: float, run: Solid.Motion, phase: float) -> void:
	var b := Beast.new(out, foot, facing, size, run)
	var hide := Color("c98d5c")
	b.limb(Vector3(0, 2.5, -2.4), Vector3(0, 2.7, 1.6), 1.45, 1.4, hide)
	b.limb(Vector3(0, 3.2, -2.2), Vector3(0, 3.4, 1.4), 0.95, 0.95, Color("8a5a40"))
	b.limb(Vector3(0, 2.3, -3.4), Vector3(0, 1.4, -6.4), 0.9, 0.15, hide)
	b.limb(Vector3(0, 2.5, 2.6), Vector3(0, 1.7, 4.6), 1.05, 0.42, hide)
	var frill := Solid.drum(b.p(0, 3.5, 2.4), b.p(0, 3.65, 2.7), 1.85 * size, 1.95 * size).painted(Color("d98a4a"), 0.2).moving(run)
	frill.sides = 9
	out.append(frill)
	for x: float in [-0.55, 0.55]:
		b.limb(Vector3(x, 2.9, 3.3), Vector3(x * 1.5, 4.0, 5.4), 0.25, 0.04, BONE)
	b.limb(Vector3(0, 2.2, 4.3), Vector3(0, 2.9, 4.8), 0.2, 0.04, BONE)
	for pair in 2: # legs that go together
		var gallop := Solid.Motion.new()
		gallop.rides = run
		gallop.drift = b.way * size * 0.75
		gallop.pace = 9.0
		gallop.phase = phase + PI * pair
		gallop.lively = true
		var x := -0.85 if pair else 0.85
		b.limb(Vector3(x, 2.1, 1.4), Vector3(x, 0.0, 1.5), 0.5, 0.42, hide, gallop)
		b.limb(Vector3(-x, 2.0, -2.2), Vector3(-x, 0.0, -2.2), 0.55, 0.45, hide, gallop)


## Horned ones running down the valley in a cloud of dust.
static func _stampede(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	var front := site.along * Landmarks._side(rng)
	var room := maxf(Landmarks._room(site), 100.0)
	for n in 6:
		var aside := (n % 3 - 1) * room * 0.5 + rng.randf_range(-14, 14)
		var foot := site.spot(aside, rng.randf_range(-40, 40) + (n / 3) * 70.0 - 35.0)
		var run := Solid.Motion.new()
		run.course = front * 150.0
		run.sink = 60.0
		run.pace = TAU / rng.randf_range(4.6, 5.6)
		run.phase = TAU * n / 6.0 + rng.randf_range(-0.3, 0.3)
		run.lively = true
		_triceratops(out, foot, front, rng.randf_range(5.5, 7.5), run, rng.randf() * TAU)
		for k in 5:
			out.append(Solid.ball(foot - front * (34.0 + k * 11.0) + site.across * (k % 2 * 14.0 - 7.0) + Vector3(0, 1 + k, 0), 4.5 + k * 1.5).painted(Color("cbb890"), 0.8).soft().moving(run))


## Quetzalcoatlus, circling over the way. They scatter when a ship comes.
static func _flock(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	var high := rng.randf_range(95, 125)
	var middle := Vector3(0, high, 0)
	var alarm := _alarm(site, "flock", middle)
	for n in 6:
		var turn := TAU * n / 6.0
		var out_way := Vector3.RIGHT.rotated(Vector3.UP, turn)
		var flee := Solid.Motion.new()
		flee.alarm = alarm
		flee.drift = out_way * rng.randf_range(120, 170) + Vector3(0, rng.randf_range(20, 90), 0)
		flee.attack = 1.7
		flee.hold = 5.0
		flee.release = 6.0
		flee.lively = true
		var circle := Solid.Motion.new()
		circle.hub = middle
		circle.spin = 0.42
		circle.rides = flee
		circle.lively = true
		var at := middle + out_way * rng.randf_range(38, 66) + Vector3(0, rng.randf_range(-22, 26), 0)
		_quetzal(out, at, out_way.cross(Vector3.DOWN), rng.randf_range(3.4, 4.6), circle, rng)


static func _quetzal(out: Array[Solid], at: Vector3, facing: Vector3, size: float, by: Solid.Motion, rng: RandomNumberGenerator) -> void:
	var b := Beast.new(out, at, facing, size, by)
	var skin := Color("d9b98a")
	var wing := Color("e08250")
	b.limb(Vector3(0, 0, -1.4), Vector3(0, 0.1, 1.2), 0.5, 0.62, skin).soft()
	b.limb(Vector3(0, 0.1, 1.2), Vector3(0, 0.9, 3.6), 0.36, 0.26, skin).soft()
	b.limb(Vector3(0, 0.95, 3.6), Vector3(0, 0.6, 6.4), 0.36, 0.05, Color("f0d27a")).soft()
	b.limb(Vector3(0, 1.1, 3.8), Vector3(0, 1.9, 2.9), 0.24, 0.05, Color("e2503a")).soft()
	b.limb(Vector3(0, 0, -1.4), Vector3(0, -0.1, -2.8), 0.2, 0.08, skin).soft()
	var pace := rng.randf_range(3.2, 4.4)
	var phase := rng.randf() * TAU
	for side: float in [-1.0, 1.0]:
		var flap := b.joint(Vector3(side * 0.4, 0.2, 0), Vector3(0, 0, side), 0.42, pace, phase)
		b.flap(Vector3(side * 0.3, 0.2, 0.0), Vector3(side * 3.4, 0.7, 0.4), Vector3(0, 0, 1), 1.0, 0.07, wing, flap).soft()
		b.flap(Vector3(side * 3.4, 0.7, 0.2), Vector3(side * 7.0, 0.1, -0.7), Vector3(0, 0, 1), 0.62, 0.05, wing.darkened(0.2), flap).soft()
		b.limb(Vector3(side * 0.3, 0.25, 0.9), Vector3(side * 3.4, 0.78, 1.3), 0.14, 0.1, skin, flap).soft()


# In the sea -----------------------------------------------------------------------------------------

## Mosasaurs leaping across the way in a high arc, one after another.
static func _mosasaurs(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	var side := Landmarks._side(rng)
	for n in 3:
		var arc := rng.randf_range(82, 104)
		var hub := site.along * (n - 1) * 135.0 + site.across * side * rng.randf_range(20, 55) + Vector3(0, -34, 0)
		if maxf(site.ground(hub + site.across * 90.0), site.ground(hub - site.across * 90.0)) > Cretaceous.SEA - site.at.y - 3.0:
			continue # it would land on the beach
		var leap := Solid.Motion.new()
		leap.hub = hub
		leap.axle = site.along * side
		leap.spin = -rng.randf_range(0.85, 1.1)
		leap.phase = rng.randf() * TAU
		leap.lively = true
		var girth := rng.randf_range(10.5, 13.5)
		var hide := Color("5a8ea0") if n % 2 else Color("66a088")
		# Bent along the circle it leaps in, so that it slips into the water behind its nose
		var on := func(angle: float, up := 0.0) -> Vector3:
			return hub + (site.across * cos(angle) + Vector3.UP * sin(angle)) * (arc + up)
		var forward := signf((leap.axle.cross(Vector3.UP) * leap.spin).dot(-site.across)) # which way the angle grows
		var widths := [0.12, 0.35, 0.7, 0.95, 1.0, 0.85, 0.62, 0.5, 0.16]
		for k in 8:
			var a := PI / 2.0 + forward * (k - 4) * 0.19
			var c := PI / 2.0 + forward * (k - 3) * 0.19
			var part := Solid.bar(on.call(a), on.call(c), widths[k] * girth, widths[k + 1] * girth).painted(hide, FLESH).moving(leap)
			part.sides = 8
			out.append(part)
			if k in [2, 3, 4, 5]:
				out.append(Solid.bar(on.call(a, -girth * 0.4), on.call(c, -girth * 0.4), widths[k] * girth * 0.8, widths[k + 1] * girth * 0.8).painted(BELLY, FLESH).moving(leap))
		var jaw := PI / 2.0 + forward * 0.60
		out.append(Solid.bar(on.call(jaw, -girth * 0.5), on.call(jaw + forward * 0.24, -girth * 0.75), girth * 0.45, girth * 0.12).painted(BELLY, FLESH).moving(leap))
		for wide: float in [-1.0, 1.0]:
			for back: float in [0.28, -0.32]:
				var root: Vector3 = on.call(PI / 2.0 + forward * back, -girth * 0.3)
				var fin := Landmarks._plate(root + site.along * wide * girth * 0.6, root + site.along * wide * girth * 2.2 + (on.call(PI / 2.0 + forward * (back - 0.16), -girth) - root) * 0.8, Vector3.UP, girth * 0.42, girth * 0.12)
				out.append(_squared(fin).painted(hide.darkened(0.2), 0.1).moving(leap))
			out.append(Solid.ball(on.call(PI / 2.0 + forward * 0.58, girth * 0.25) + site.along * wide * girth * 0.52, girth * 0.13).painted(Color("ffd23c"), 0.0, 0.5).soft().moving(leap))
		var fluke: Vector3 = on.call(PI / 2.0 - forward * 0.76)
		out.append(_squared(Landmarks._plate(fluke - (fluke - hub).normalized() * girth * 1.5, fluke + (fluke - hub).normalized() * girth * 1.7, site.along, girth * 0.14, girth * 0.55)).painted(hide.darkened(0.2), 0.1).moving(leap))
		for end: float in [-1.0, 1.0]: # spray where it comes up and where it goes in
			var wet := hub + site.across * end * arc * 0.95
			wet.y = Cretaceous.SEA - site.at.y
			for k in 4:
				out.append(Solid.ball(wet + Vector3(rng.randf_range(-15, 15), rng.randf_range(-3, 2), rng.randf_range(-15, 15)), rng.randf_range(5, 10)).painted(WATER, 0.6, 0.35).soft())


## A plate whose edges may not have been at right angles.
static func _squared(s: Solid) -> Solid:
	s.basis = s.basis.orthonormalized()
	return s


## Elasmosaurs with their necks out of the water.
static func _long_necks(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	var side := Landmarks._side(rng)
	for n in 4:
		var foot := site.along * (n - 1.5) * 105.0 + site.across * side * rng.randf_range(62, 94)
		foot.y = Cretaceous.SEA - site.at.y
		if site.ground(foot) > foot.y - 3.0: # an island, or the shore
			side = -side
			continue
		var drift := Solid.Motion.new()
		drift.drift = site.along * 26.0
		drift.pace = rng.randf_range(0.25, 0.4)
		drift.phase = rng.randf() * TAU
		drift.lively = true
		var b := Beast.new(out, foot, -site.across * side + site.along * rng.randf_range(-0.8, 0.8), rng.randf_range(4.2, 5.6), drift)
		var hide := [Color("74b0ac"), Color("86a8c4")][n % 2] as Color
		b.limb(Vector3(0, -0.4, -5), Vector3(0, 0.3, 2.5), 1.6, 3.0, hide)
		b.limb(Vector3(0, 0.3, 2.5), Vector3(0, 1.0, 6), 3.0, 1.8, hide)
		_neck(b, Vector3(0, 1.2, 6), Vector3(0, 11.0, 9.5), Vector3(0, 20.0, 11.5), hide, hide.darkened(0.3), 0.34, rng)
		side = -side


## Turtles the size of islands, with gardens on their backs.
static func _turtles(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	var side := Landmarks._side(rng)
	for n in 3:
		var foot := site.along * (n - 1) * 150.0 + site.across * side * rng.randf_range(35, 75)
		foot.y = Cretaceous.SEA - site.at.y
		if site.ground(foot) > foot.y - 3.0: # an island, or the shore
			side = -side
			continue
		var swim := Solid.Motion.new()
		swim.drift = site.along * 45.0
		swim.pace = 0.22
		swim.phase = rng.randf() * TAU
		swim.lively = true
		var b := Beast.new(out, foot, site.along * Landmarks._side(rng), rng.randf_range(3.6, 5.0), swim)
		for part: Array in [[Vector3(0, -1, 0), Vector3(0, 2.0, 0), 8.0, 7.4, Color("6d5a3c")], [Vector3(0, 2.0, 0), Vector3(0, 4.6, 0), 7.2, 4.6, Color("8a7444")], [Vector3(0, 4.6, 0), Vector3(0, 5.8, 0), 4.4, 1.6, Color("a08a50")]]:
			var shell := Solid.drum(b.p(part[0].x, part[0].y, part[0].z), b.p(part[1].x, part[1].y, part[1].z), part[2] * b.size, part[3] * b.size).painted(part[4], 0.35).moving(swim)
			shell.sides = 9
			out.append(shell)
		b.limb(Vector3(0, 0.6, 7), Vector3(0, 2.4, 10.5), 1.5, 1.3, Color("7f9468"))
		b.limb(Vector3(0, 2.5, 10.5), Vector3(0, 2.0, 12.6), 1.5, 0.8, Color("7f9468"))
		for x: float in [-1.0, 1.0]:
			b.eye(Vector3(x * 1.1, 3.1, 11.3), 0.3)
			var row := b.joint(Vector3(x * 6, 0.4, 4), Vector3.UP, 0.4, 1.0, 0.0 if x > 0.0 else PI)
			b.flap(Vector3(x * 6, 0.4, 4.5), Vector3(x * 13.5, 0.2, 2.0), Vector3(0, 0, 1), 1.6, 0.35, Color("7f9468"), row)
		for k in 3:
			var stem := Vector3(rng.randf_range(-3, 3), 5.0, rng.randf_range(-3, 3))
			b.limb(stem, stem + Vector3(0.6, 4.6, 0.2), 0.32, 0.22, BARK).soft()
			out.append(Solid.ball(b.p(stem.x + 0.6, 10.2, stem.z + 0.2), 2.3 * b.size).painted(LEAVES[k], 1.0).soft().moving(swim))
		side = -side


## Pillars of rock with green on top, to weave between.
static func _sea_stacks(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	var side := Landmarks._side(rng)
	for n in 5:
		var foot := site.along * (n - 2) * 88.0 + site.across * side * rng.randf_range(66, 88) + Vector3(0, -6, 0)
		var tall := rng.randf_range(80, 165)
		var thick := rng.randf_range(15, 23)
		var waist := foot + Vector3(0, tall * 0.3, 0)
		var top := foot + Vector3(rng.randf_range(-6, 6), tall, rng.randf_range(-6, 6))
		out.append(Solid.bar(foot, waist, thick * 1.25, thick * 0.72))
		out.append(Solid.bar(waist, top, thick * 0.72, thick * 1.05))
		out.append(Solid.bar(top, top + Vector3(0, thick * 0.4, 0), thick * 1.1, thick * 0.7).painted(MOSS, 0.6))
		for k in 3:
			out.append(Solid.ball(top + Vector3(rng.randf_range(-9, 9), thick * 0.4 + 14, rng.randf_range(-9, 9)), rng.randf_range(8, 12)).painted(LEAVES[(n + k) % 3], 1.0).soft())
		if n % 2 == 0:
			out.append(Solid.ball(foot + site.across * side * thick * 1.6 + Vector3(0, 4, 0), thick * 0.8))
		side = -side


# Plants, bones and water --------------------------------------------------------------------------

## Redwoods as tall as towers. The trunks are hard, the needles are not.
static func _redwoods(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	var side := Landmarks._side(rng)
	for n in 5:
		var aside := side * (rng.randf_range(62, 74) if n % 2 == 0 else rng.randf_range(82, 112))
		var foot := Landmarks._spot(site, aside, (n - 2) * 74.0, -6.0)
		var tall := rng.randf_range(165, 215) - (30.0 if n % 2 else 0.0)
		var thick := rng.randf_range(10.5, 14.0)
		var top := foot + Vector3(0, tall, 0)
		out.append(Solid.bar(foot, foot + Vector3(0, 26, 0), thick * 1.7, thick).painted(BARK, FOREST))
		out.append(Solid.bar(foot + Vector3(0, 26, 0), top, thick, 2.5).painted(BARK, FOREST))
		for k in 5: # skirts of needles, starting high up
			var low := foot.lerp(top, 0.42 + k * 0.125)
			var wide := lerpf(35.0, 12.0, k / 4.0)
			var skirt := Solid.drum(low, low + Vector3(0, tall * 0.19, 0), wide, wide * 0.18).painted(LEAVES[(n + k) % 3].darkened(0.08), 1.0).soft()
			skirt.sides = 9
			out.append(skirt)
		for k in 3: # roots like walls
			var way := Vector3.RIGHT.rotated(Vector3.UP, k * TAU / 3.0 + n)
			out.append(Solid.bar(foot + Vector3(0, 24, 0), foot + way * thick * 2.4 + Vector3(0, 3, 0), thick * 0.5, thick * 0.25).painted(BARK.darkened(0.12), FOREST))
		side = -side


## A giant that fell across the valley long ago, from wall to wall.
static func _fallen_giant(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	var side := Landmarks._side(rng)
	var plain := site.room <= 0.0
	var high := rng.randf_range(108, 130)
	var slant := rng.randf_range(-40, 40)
	var from := -site.across * side * Landmarks._meet(site, -side, high) - site.along * slant + Vector3(0, high, 0)
	var to := site.across * side * Landmarks._meet(site, side, high + 22.0) + site.along * slant + Vector3(0, high + 22.0, 0)
	if plain:
		from.y = site.ground(from) + 12.0
	const PIECES := 5
	for n in PIECES:
		var a := from.lerp(to, float(n) / PIECES)
		var b := from.lerp(to, float(n + 1) / PIECES)
		out.append(Solid.bar(a, b, lerpf(19.0, 10.0, float(n) / PIECES), lerpf(19.0, 10.0, float(n + 1) / PIECES)).painted(BARK, FOREST))
		out.append(Solid.bar(a + Vector3(0, 7, 0), b + Vector3(0, 6, 0), lerpf(15.0, 7.0, float(n) / PIECES), lerpf(15.0, 7.0, float(n + 1) / PIECES)).painted(MOSS, 0.8))
	var along := (to - from).normalized()
	for n in 9: # the plate of roots it tore out
		var way := along.cross(site.along).normalized().rotated(along, TAU * n / 9.0)
		out.append(Solid.bar(from, from + way * rng.randf_range(34, 50) - along * 10.0, 6.0, 1.5).painted(BARK.darkened(0.2), FOREST))
	for n in 7: # what hangs from it, and what has grown on it
		var t := rng.randf_range(0.14, 0.9)
		var at := from.lerp(to, t)
		var long := rng.randf_range(18, 46)
		out.append(Solid.bar(at + site.along * rng.randf_range(-10, 10), at + site.along * rng.randf_range(-12, 12) - Vector3(0, long, 0), 2.6, 0.8).painted(LEAVES[n % 3], 0.8).soft())
		if n % 2:
			out.append(Solid.ball(at + Vector3(0, 23, 0), rng.randf_range(9, 14)).painted(LEAVES[n % 3], 1.0).soft())


## Strangler figs that have grown together over the way, on roots like stilts.
static func _root_gate(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	var bark := Color("9c8468")
	var made: Array[Solid] = []
	for row in 2:
		var forward := row * 84.0 - 42.0
		var room := maxf(Landmarks._room(site), 105.0)
		var left := Landmarks._spot(site, -room * 0.95, forward - 18.0, -8.0)
		var right := Landmarks._spot(site, room * 0.95, forward + 18.0, -8.0)
		var top := rng.randf_range(138, 160)
		RockFeatures._bow(made, left, right, top, 9.5, rng, 9, rng.randf_range(0.42, 0.58))
		RockFeatures._bow(made, left + site.along * 20.0, right - site.along * 24.0, top + 9.0, 6.0, rng, 8, rng.randf_range(0.42, 0.58))
		for foot: Vector3 in [left, right]:
			for k in 4:
				var way := Vector3.RIGHT.rotated(Vector3.UP, k * TAU / 4.0 + 0.5)
				made.append(Solid.bar(foot + Vector3(0, 50, 0), foot + way * 27.0, 4.2, 3.0))
		for k in 7:
			var t := (k + rng.randf()) / 7.0
			var p := left.lerp(right, t)
			p.y = lerpf(p.y, top, 1.0 - pow(absf(t * 2.0 - 1.0), 2.4)) + 11.0
			out.append(Solid.ball(p, rng.randf_range(15, 25)).painted(LEAVES[k % 3], 1.0).soft())
			var vine := p + site.along * rng.randf_range(-14, 14)
			out.append(Solid.bar(vine, vine - Vector3(0, rng.randf_range(25, 62), 0), 2.0, 0.7).painted(LEAVES[(k + 1) % 3].lightened(0.08), 0.8).soft())
	for part in made:
		out.append(part.painted(bark, FOREST))


## A river that falls over a bow of rock right across the way. One flies through the water.
static func _veil(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	var high := rng.randf_range(150, 172)
	var half := minf(maxf(Landmarks._room(site), 110.0), 150.0) * 0.92
	var turned := Landmarks._turned(site)
	for n in 5: # the shelf it comes over
		var t := (n - 2) / 2.0
		out.append(Solid.block(site.across * t * half * 0.9 + site.along * rng.randf_range(-4, 4) + Vector3(0, high + rng.randf_range(-3, 3), 0), Vector3(half * 0.26, rng.randf_range(12, 16), rng.randf_range(19, 25)), turned))
	for side: float in [-1.0, 1.0]:
		var aside := Landmarks._meet(site, side, high * 0.6) if site.room > 0.0 else half + 24.0
		var foot := site.spot(side * maxf(aside, half + 18.0), 0.0, -10.0)
		out.append(Solid.bar(foot, site.across * side * (half + 8.0) + Vector3(0, high, 0), 34.0, 23.0))
		out.append(Solid.ball(site.across * side * (half + 4.0) + Vector3(0, high + 18.0, 0), 21.0).painted(LEAVES[0], 1.0).soft())
	for n in 3: # curtains, with gaps between them
		var wide := half * rng.randf_range(0.26, 0.31)
		var at := site.across * (n - 1) * half * 0.62 + site.along * (18.0 if n == 1 else 23.0)
		var low := site.ground(at) - 2.0
		var fall := Solid.block(at + Vector3(0, (high - 4.0 + low) / 2.0, 0), Vector3(wide, (high - 4.0 - low) / 2.0, 0.6), turned).painted(WATER).soft()
		fall.falls = true
		out.append(fall)
		for k in 5:
			out.append(Solid.ball(at + site.across * rng.randf_range(-wide, wide) + Vector3(0, low + 4.0, 0), rng.randf_range(6, 11)).painted(WATER, 0.6, 0.35).soft())
	out.append(Solid.block(site.along * 4.0 + Vector3(0, high + 15.0, 0), Vector3(half * 0.86, 1.4, 20), turned).painted(Color("4fb8b0")).soft())


## What is left of the largest of them: in at the ribs and out at the skull.
static func _boneyard(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	var way := (site.along * Landmarks._side(rng)).rotated(Vector3.UP, rng.randf_range(-0.1, 0.1))
	var right := way.cross(Vector3.UP)
	var spine := PackedVector3Array()
	for n in 11:
		var along := (n - 5) * 34.0
		var wide := 74.0 - absf(n - 4.5) * 2.0
		var top := 142.0 - pow(absf(n - 4.5), 1.6) * 3.2
		var back := way * along + Vector3(0, top, 0)
		spine.append(back)
		if n > 0:
			out.append(Solid.bar(spine[n - 1], back, 8.0, 8.0).painted(BONE.darkened(0.06), 0.5))
		out.append(Solid.bar(back, back + Vector3(0, 19, 0) - way * 6.0, 5.0, 2.0).painted(BONE, 0.4))
		if n % 2 or n == 0 or n == 10:
			continue
		for side: float in [-1.0, 1.0]:
			var broken := rng.randf() < 0.22
			var last := back
			for k in 5:
				var a := (k + 1) / 5.0 * PI * 0.62
				var p := way * (along + 8.0 * sin(a)) + right * side * sin(minf(a, PI * 0.5) * 1.0) * wide * (1.0 - maxf(a - PI * 0.5, 0.0) * 0.35) + Vector3(0, top - (1.0 - cos(a)) * top * 0.76, 0)
				if broken and k > 2:
					break
				out.append(Solid.bar(last, p, 6.4 - k * 0.6, 5.8 - k * 0.6).painted(BONE, 0.35))
				last = p
	# The skull, beside the way
	var side := Landmarks._side(rng)
	var skull := Landmarks._spot(site, side * (maxf(Landmarks._room(site), 110.0) - 14.0), 190.0 * signf(way.dot(site.along)), 14.0)
	var b := Beast.new(out, skull, -way + right * side * -0.5, 1.0)
	b.limb(Vector3(0, 8, -14), Vector3(0, 9, 8), 21, 19, BONE)
	b.limb(Vector3(0, 6, 10), Vector3(0, 0, 44), 16, 9, BONE)
	b.limb(Vector3(0, -8, 0), Vector3(0, -11, 38), 8, 5, BONE.darkened(0.1))
	for x: float in [-1.0, 1.0]:
		var hollow := b.limb(Vector3(x * 15, 13, 6), Vector3(x * 17, 13, 9), 7.0, 6.0, Color("3a3028"))
		hollow.soft()
	for n in 5: # loose ones
		var at := Landmarks._spot(site, rng.randf_range(-1, 1) * maxf(site.room, 90.0) * 0.8, rng.randf_range(-140, 140), 2.0)
		var lie := Vector3.RIGHT.rotated(Vector3.UP, rng.randf() * TAU) * 16.0
		out.append(Solid.bar(at - lie, at + lie, 4.0, 3.2).painted(BONE.darkened(0.08), 0.5))


## Vents that throw boiling water up, in turns. Flying into one throws the ship up too.
static func _geysers(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	var side := Landmarks._side(rng)
	for n in 5:
		var foot := Landmarks._spot(site, side * rng.randf_range(18, maxf(site.room * 0.62, 70.0)), (n - 2) * 82.0)
		for k in 3: # terraces of coloured lime
			var disc := Solid.drum(foot + Vector3(0, k * 4.5 - 6.0, 0), foot + Vector3(0, k * 4.5 + 1.0, 0), 34.0 - k * 9.0, 31.0 - k * 9.0).painted([Color("d98f4c"), Color("ecd6a4"), Color("5fc0b6")][k], 0.3)
			disc.sides = 10
			out.append(disc)
		var tall := rng.randf_range(105, 150)
		var jet := Solid.Motion.new()
		jet.drift = Vector3(0, tall * 0.5 + 12.0, 0)
		jet.pace = rng.randf_range(1.1, 1.6)
		jet.phase = n * 1.9 + rng.randf()
		var base := foot - Vector3(0, tall * 0.5 + 6.0, 0)
		var column := Solid.bar(base, base + Vector3(0, tall, 0), 5.0, 14.0).painted(Color("bfe6ea"), 1.0, 0.3).soft().moving(jet)
		column.lifts = true
		out.append(column)
		for k in 9: # it opens like an umbrella and falls back
			var way := Vector3.RIGHT.rotated(Vector3.UP, k * 2.4)
			var puff := way * (8.0 + k * 2.6) + Vector3(0, tall + 8.0 - k * k * 0.75, 0)
			out.append(Solid.ball(base + puff, rng.randf_range(12, 16) - k * 0.9).painted(WATER, 0.9, 0.2).soft().moving(jet))
		side = -side


# What holds the way in: see Cretaceous -------------------------------------------------------------

const GLOWS: Array[Color] = [Color("52f0d0"), Color("7ab8ff"), Color("c68cff"), Color("b6f56a")]


## One giant of the forest. Its trunk is hard; its crown starts high and is not.
static func conifer(rng: RandomNumberGenerator, size: float) -> Array[Solid]:
	var out: Array[Solid] = []
	var tall := rng.randf_range(170, 235) * size
	var thick := rng.randf_range(9.5, 13.5) * size
	var lean := Vector3(rng.randf_range(-5, 5), 0, rng.randf_range(-5, 5))
	var top := lean + Vector3(0, tall, 0)
	var bark := Color("a07a5c").darkened(rng.randf_range(0.0, 0.22))
	out.append(Solid.bar(Vector3.ZERO, Vector3(0, 22, 0) + lean * 0.1, thick * 1.65, thick).painted(bark, FOREST).with_buried(3))
	out.append(Solid.bar(Vector3(0, 22, 0) + lean * 0.1, top, thick, 2.0).painted(bark, FOREST).with_buried(3))
	var first := rng.randi() % 3
	for k in 4: # skirts of needles
		var low := Vector3.ZERO.lerp(top, 0.36 + k * 0.155)
		var wide := lerpf(35.0, 13.0, k / 3.0) * size * rng.randf_range(0.9, 1.1)
		var skirt := Solid.drum(low, low + Vector3(0, tall * 0.23, 0), wide, wide * 0.15).painted(LEAVES[(first + k) % 3].darkened(0.10 - k * 0.03), 1.0).soft()
		skirt.sides = 8
		skirt.buried = 2 if k < 3 else 0 # inside the next one
		out.append(skirt)
	return out


## A piece of a cave's roof over one place on the way, with what grows under it. `from` is
## the foot that all pieces of a chunk are measured from.
static func roof(out: Array[Solid], land: Cretaceous, p: Vector2, across: Vector3, from: Vector3, rng: RandomNumberGenerator) -> void:
	var at := Vector3(p.x, land.height(p.x, p.y), p.y) - from
	var along := across.cross(Vector3.UP)
	var room := land.floor_at(p.x, p.y)
	var half := room + Cretaceous.GORGE_WALL * 1.25
	var rim := 0.0
	for side: float in [-1.0, 1.0]:
		rim += land.height(p.x + across.x * side * half, p.y + across.z * side * half) * 0.5 - from.y * 0.5
	var high := at.y + rng.randf_range(136, 156)
	rim = maxf(rim, high + 34.0)
	var turned := Basis(across, Vector3.UP, across.cross(Vector3.UP))
	var slab := Solid.block(Vector3(at.x, (rim + high) * 0.5 + 6.0, at.z), Vector3(half, (rim - high) * 0.5, 38), turned)
	slab.shade = 0.85
	out.append(slab)
	var rib := Solid.bar(Vector3(at.x, high + 10.0, at.z) - across * half, Vector3(at.x, high + 10.0, at.z) + across * half, rng.randf_range(21, 30), rng.randf_range(21, 30))
	rib.shade = 0.7
	out.append(rib)
	for side: float in [-1.0, 1.0]: # rounded corners
		var corner := at + across * side * (room + 16.0)
		corner.y = high - 18.0
		var beam := Solid.bar(corner - along * 30.0, corner + along * 30.0, rng.randf_range(21, 27), rng.randf_range(21, 27))
		beam.shade = 0.7
		out.append(beam)
		var foot := at + across * side * rng.randf_range(room * 0.72, room + 8.0) + along * rng.randf_range(-16, 16)
		foot.y = land.height(from.x + foot.x, from.z + foot.z) - from.y
		var glow := GLOWS[rng.randi() % 4]
		if rng.randf() < 0.62: # a cluster of glowing fungi
			for k in 3:
				var tall := rng.randf_range(7, 24) / (1.0 + k * 0.4)
				var stem := foot + across * rng.randf_range(-9, 9) + along * rng.randf_range(-9, 9)
				out.append(Solid.bar(stem - Vector3(0, 4, 0), stem + Vector3(0, tall, 0), tall * 0.11, tall * 0.08).painted(Color("d8e6d0"), 0.2, 0.25).soft())
				var cap := Solid.drum(stem + Vector3(0, tall * 0.86, 0), stem + Vector3(0, tall * 1.2, 0), tall * 0.55, tall * 0.12).painted(glow, 0.3, 0.9).soft()
				cap.sides = 8
				out.append(cap)
		if rng.randf() < 0.6: # and what hangs down the wall
			var up := corner - across * side * rng.randf_range(8, 24) + along * rng.randf_range(-15, 15)
			var long := rng.randf_range(18, 50)
			out.append(Solid.bar(up, up - Vector3(0, long, 0), 1.5, 0.7).painted(glow, 0.0, 0.85).soft())
			out.append(Solid.ball(up - Vector3(0, long, 0), 3.0).painted(glow.lightened(0.3), 0.0, 1.0).soft())
	if rng.randf() < 0.55: # teeth of stone, out of the way of the middle
		var hang := Vector3(at.x, high, at.z) + across * rng.randf_range(-1, 1) * room * 0.8 + along * rng.randf_range(-12, 12)
		var tooth := Solid.bar(hang, hang - Vector3(0, rng.randf_range(16, 34), 0), 9.0, 1.2)
		tooth.shade = 0.8
		out.append(tooth)


## A herd on the move, the same way or against it: legs and necks on both sides, all along.
static func _herd(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	var way := site.along * Landmarks._side(rng)
	var coat := rng.randi() % 4
	var walk := Solid.Motion.new()
	walk.drift = way * 24.0
	walk.pace = 0.16
	walk.phase = rng.randf() * TAU
	walk.lively = true
	for n in 6:
		var side := 1.0 if n % 2 else -1.0
		var size := rng.randf_range(3.7, 4.6)
		var foot := Landmarks._spot(site, side * rng.randf_range(72, 84), (n - 2.5) * 62.0)
		var facing := way - site.across * side * rng.randf_range(0.1, 0.5) # heads lean in over the way
		_sauropod(out, foot, facing.normalized(), size, coat, 0.2, rng, walk)


## Bridges of rock one after another, hung with creepers. The creepers are soft.
static func _vines(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	var made: Array[Solid] = []
	for n in 3:
		var forward := (n - 1) * 96.0
		var high := rng.randf_range(112, 150)
		var cut := RockFeatures.Cut.new(site, forward)
		var left := cut.flat(cut.edge(-1.0, high * 0.75) - 12.0, high * 0.8)
		var right := cut.flat(cut.edge(1.0, high * 0.75) + 12.0, high * 0.8, rng.randf_range(-24, 24))
		RockFeatures._bow(made, left, right, high + rng.randf_range(4, 16), rng.randf_range(9, 13), rng, 6, rng.randf_range(0.4, 0.6))
		for k in 7:
			var p := left.lerp(right, (k + rng.randf_range(0.2, 0.8)) / 7.0)
			p.y = high + 4.0
			var long := rng.randf_range(22, 78)
			var foot := p + site.along * rng.randf_range(-7, 7) - Vector3(0, long, 0)
			out.append(Solid.bar(p, foot, 2.4, 0.9).painted(LEAVES[k % 3], 0.8).soft())
			for leaf in 2:
				out.append(Solid.ball(p.lerp(foot, 0.45 + leaf * 0.5), rng.randf_range(3.5, 6)).painted(LEAVES[(k + leaf) % 3].lightened(0.08), 1.0).soft())
			if k % 2:
				out.append(Solid.ball(p + Vector3(0, 13, 0), rng.randf_range(9, 15)).painted(LEAVES[k % 3], 1.0).soft())
	out.append_array(made)


## Shoulders of rock that reach in from the walls by turns, with water running off them.
static func _ledges(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	var side := Landmarks._side(rng)
	for n in 4:
		var cut := RockFeatures.Cut.new(site, (n - 1.5) * 112.0)
		var reach := rng.randf_range(4, 18) # how far short of the middle it ends
		var low := site.ground(cut.flat(side * site.room * 0.6, 0.0))
		var high := rng.randf_range(76, 128)
		var end := cut.flat(side * (reach + 12.0), high)
		var wall := cut.flat(cut.edge(side, high) + side * 26.0, high - 14.0)
		out.append(Solid.bar(wall, end, 27.0, 15.0))
		out.append(Solid.bar(wall - Vector3(0, 40, 0), end.lerp(wall, 0.45) - Vector3(0, 10, 0), 27.0, 15.0))
		out.append(Solid.ball(end.lerp(wall, 0.3) + Vector3(0, 17, 0), rng.randf_range(12, 17)).painted(LEAVES[n % 3], 1.0).soft())
		var turned := Basis(cut.across, Vector3.UP, cut.across.cross(Vector3.UP))
		var fall := Solid.block(end.lerp(wall, 0.18) + cut.along * 15.0 + Vector3(0, (low - high) * 0.5, 0), Vector3(11, (high - low) * 0.5, 0.6), turned).painted(WATER).soft()
		fall.falls = true
		out.append(fall)
		for k in 3:
			out.append(Solid.ball(Vector3(fall.a.x, low + 3.0, fall.a.z) + cut.across * rng.randf_range(-11, 11), rng.randf_range(6, 10)).painted(WATER, 0.6, 0.35).soft())
		side = -side


## The largest tree there ever was, lying along the lane and hollow: in at one end, out at the other.
static func _hollow_giant(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	const ROUND := 11
	const LONG := 34.0
	var bark := Color("8a5c42")
	for ring in 6:
		var cut := RockFeatures.Cut.new(site, (ring - 2.5) * LONG * 1.94)
		var middle := cut.flat(0.0, 47.0)
		var wide := 65.0 - ring * 1.2
		for k in ROUND:
			var a := TAU * k / ROUND + 0.2
			if sin(a) < -0.75: # it has sunk into the ground
				continue
			if ring in [1, 3, 4] and rng.randf() < 0.24: # holes that let the light in
				continue
			var outward := cut.across * cos(a) + Vector3.UP * sin(a)
			var plate := Solid.block(middle + outward * (wide + 7.0), Vector3(21.5, 8.0, LONG), Basis(outward.cross(cut.along), outward, cut.along).orthonormalized()).painted(bark.darkened(rng.randf_range(0.0, 0.2)), 0.28) # with straight edges, so that it closes
			out.append(plate)
			if sin(a) > 0.3 and rng.randf() < 0.5:
				out.append(Solid.ball(middle + outward * (wide + 17.0), rng.randf_range(10, 17)).painted(MOSS, 1.0).soft())
			elif rng.randf() < 0.3: # shelves of fungus inside
				var shelf := Solid.drum(middle + outward * (wide - 3.0), middle + outward * (wide - 3.0) + Vector3(0, 2.5, 0), 8.0, 5.0).painted(GLOWS[k % 4], 0.2, 0.75).soft()
				out.append(shelf)
	for end: float in [-1.0, 1.0]: # splinters and roots round the mouths
		var cut := RockFeatures.Cut.new(site, end * LONG * 5.9)
		for k in 7:
			var a := PI * (k + 0.5) / 7.0
			var outward := cut.across * cos(a) + Vector3.UP * sin(a)
			var foot := cut.flat(0.0, 47.0) + outward * 72.0
			out.append(Solid.bar(foot, foot + outward * rng.randf_range(10, 38) + cut.along * end * rng.randf_range(8, 30), 6.5, 1.5).painted(bark.darkened(0.2), FOREST))


## Trunks that fell across the lane: some lie low, to fly over, others lean on their neighbours, to fly under.
static func _windfall(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	var side := Landmarks._side(rng)
	for n in 4:
		var cut := RockFeatures.Cut.new(site, (n - 1.5) * 104.0)
		var low := n % 2 == 0
		var from := cut.foot(side * 100.0, 8.0 if low else -4.0, rng.randf_range(-30, 0))
		var to := cut.foot(-side * 104.0, 26.0, rng.randf_range(0, 30)) if low else cut.flat(-side * 92.0, rng.randf_range(168, 196), rng.randf_range(0, 30))
		var thick := rng.randf_range(11, 15)
		if not low: # high enough over the middle to pass on its raised side
			from = cut.foot(side * 78.0, -4.0, rng.randf_range(-20, 0))
		out.append(Solid.bar(from, to, thick, thick * 0.55).painted(BARK, FOREST))
		out.append(Solid.bar(from + Vector3(0, thick * 0.4, 0), from.lerp(to, 0.7) + Vector3(0, thick * 0.3, 0), thick * 0.8, thick * 0.5).painted(MOSS, 0.8))
		var line := (to - from).normalized()
		for k in 6: # the plate of roots
			var way := line.cross(cut.along).normalized().rotated(line, TAU * k / 6.0)
			out.append(Solid.bar(from, from + way * rng.randf_range(20, 32) - line * 7.0, 4.5, 1.2).painted(BARK.darkened(0.2), FOREST).soft())
		for k in 4: # broken branches with needles left
			var at := from.lerp(to, 0.35 + k * 0.16)
			out.append(Solid.ball(at + cut.along * rng.randf_range(-13, 13) + Vector3(0, rng.randf_range(-3, 12), 0), rng.randf_range(8, 14)).painted(LEAVES[(n + k) % 3], 1.0).soft())
		side = -side


## Branches as thick as trees that have closed over the lane: a dim hall with lights in it.
static func _canopy(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	for n in 5:
		var cut := RockFeatures.Cut.new(site, (n - 2) * 66.0)
		var high := rng.randf_range(118, 142)
		for side: float in [-1.0, 1.0]:
			var foot := cut.foot(side * 84.0, -6.0, side * 10.0)
			var elbow := cut.flat(side * 66.0, high * 0.72, side * 6.0)
			var crown := cut.flat(side * -6.0, high + 10.0, side * -5.0)
			out.append(Solid.bar(foot, elbow, 13.0, 9.0).painted(BARK, FOREST))
			out.append(Solid.bar(elbow, crown, 9.0, 5.5).painted(BARK, FOREST))
			out.append(Solid.ball(cut.flat(side * 58.0, high + 24.0), rng.randf_range(30, 38)).painted(LEAVES[(n + 1) % 3].darkened(0.12), 1.0).soft())
			var hang := cut.flat(side * rng.randf_range(24, 56), high + 4.0, rng.randf_range(-20, 20))
			var long := rng.randf_range(24, 62)
			out.append(Solid.bar(hang, hang - Vector3(0, long, 0), 1.8, 0.8).painted(LEAVES[n % 3], 0.6).soft())
			out.append(Solid.ball(hang - Vector3(0, long, 0), 3.2).painted(GLOWS[n % 4], 0.0, 1.0).soft())
			if n % 2:
				var fungus := cut.foot(side * rng.randf_range(44, 56), 0.0)
				out.append(Solid.bar(fungus, fungus + Vector3(0, 9, 0), 1.6, 1.2).painted(Color("d8e6d0"), 0.2, 0.25).soft())
				out.append(Solid.drum(fungus + Vector3(0, 8, 0), fungus + Vector3(0, 12, 0), 7.0, 1.5).painted(GLOWS[(n + 1) % 4], 0.2, 0.9).soft())
		out.append(Solid.ball(cut.flat(rng.randf_range(-12, 12), high + 34.0), rng.randf_range(34, 42)).painted(LEAVES[n % 3].darkened(0.05), 1.0).soft())
