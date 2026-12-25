class_name Scenery
extends RefCounted
## Small things strewn over the land: boulders, trees, cacti, crystals. Too small to be
## solid. Each kind is one mesh, drawn many times over. The realistic look gets the same
## things with more corners and rounded shading.

## `size` is the scale from least to most, `steep` the steepest ground (metres up per metre),
## `on` where: "bed" of the canyon, "top" the plains, "banks" beside the river, or "any".
## `clumps` above 0 keeps them together in groves; `seen` how far away it is drawn, in metres.
const KINDS := {
	"boulder": {"size": [1.0, 7.0], "steep": 1.1, "on": "any", "clumps": 0.0, "seen": 1500.0},
	"cactus": {"size": [0.8, 1.7], "steep": 0.5, "on": "any", "clumps": 0.0, "seen": 1500.0},
	"bush": {"size": [1.0, 2.6], "steep": 0.7, "on": "any", "clumps": 0.3, "seen": 1000.0},
	"scrub": {"size": [0.9, 1.9], "steep": 0.5, "on": "banks", "clumps": 0.0, "seen": 1600.0},
	"fir": {"size": [0.7, 1.5], "steep": 0.9, "on": "top", "clumps": 0.6, "seen": 2300.0},
	"leaf": {"size": [0.8, 1.6], "steep": 0.5, "on": "banks", "clumps": 0.3, "seen": 2000.0},
	"shard": {"size": [0.6, 2.0], "steep": 0.9, "on": "any", "clumps": 0.5, "seen": 1700.0},
	"crystal": {"size": [0.6, 2.0], "steep": 0.9, "on": "any", "clumps": 0.6, "seen": 1700.0},
	"umbrella": {"size": [0.7, 1.4], "steep": 0.45, "on": "top", "clumps": 0.4, "seen": 2000.0},
	"araucaria": {"size": [0.8, 1.5], "steep": 0.7, "on": "top", "clumps": 0.45, "seen": 2300.0},
	"tree_fern": {"size": [1.0, 2.3], "steep": 0.6, "on": "banks", "clumps": 0.25, "seen": 1700.0},
	"cycad": {"size": [0.8, 1.6], "steep": 0.7, "on": "any", "clumps": 0.3, "seen": 1300.0},
	"fern": {"size": [1.0, 2.4], "steep": 0.8, "on": "any", "clumps": 0.0, "seen": 900.0},
	"stump": {"size": [0.6, 1.3], "steep": 0.6, "on": "top", "clumps": 0.5, "seen": 1500.0},
	"ore": {"size": [0.7, 2.4], "steep": 0.8, "on": "any", "clumps": 0.4, "seen": 1400.0},
	"pitlamp": {"size": [1.0, 1.5], "steep": 0.5, "on": "bed", "clumps": 0.0, "seen": 1800.0},
	"little_cane": {"size": [0.8, 1.5], "steep": 0.6, "on": "any", "clumps": 0.25, "seen": 1500.0},
	"gift": {"size": [0.7, 1.6], "steep": 0.5, "on": "bed", "clumps": 0.25, "seen": 1300.0},
	"lantern": {"size": [1.0, 1.3], "steep": 0.5, "on": "bed", "clumps": 0.0, "seen": 1800.0},
	"ember": {"size": [0.7, 3.0], "steep": 0.9, "on": "bed", "clumps": 0.0, "seen": 1500.0},
}

var _points := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _glow := PackedVector2Array() ## x is the light given off
var _fine := false
var _shine := 0.0 ## for what is added next
var _rng := RandomNumberGenerator.new()


## The mesh of a kind in a planet's colours, `look` from Planets.
static func mesh(kind: String, look: Dictionary, fine: bool) -> ArrayMesh:
	var s := Scenery.new()
	s._fine = fine
	s._rng.seed = hash(kind)
	s.call("_" + kind, look)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = s._points
	arrays[Mesh.ARRAY_NORMAL] = s._normals
	arrays[Mesh.ARRAY_COLOR] = s._colors
	arrays[Mesh.ARRAY_TEX_UV] = s._glow
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out


# What they are made of ------------------------------------------------------------------------

## A triangle facing away from `middle`. The realistic look rounds it off.
func _tri(a: Vector3, b: Vector3, c: Vector3, tone: Color, middle: Vector3) -> void:
	var flat := (c - a).cross(b - a).normalized()
	if flat.dot((a + b + c) / 3.0 - middle) < 0.0:
		flat = -flat
	var shade := tone.darkened(_rng.randf() * (0.25 if _fine else 0.10)) # leaves catch the light unevenly
	for p: Vector3 in [a, b, c]:
		_points.append(p)
		_normals.append((flat + (p - middle).normalized()).normalized() if _fine else flat)
		_colors.append(shade)
		_glow.append(Vector2(_shine, 0))


func _bar(a: Vector3, b: Vector3, ra: float, rb: float, tone: Color, sides := 5, capped := true) -> void:
	sides = sides + 3 if _fine else sides
	var way := (b - a).normalized()
	var right := way.cross(Vector3.RIGHT if absf(way.x) < 0.7 else Vector3.UP).normalized()
	var up := right.cross(way)
	for n in sides:
		var p := right * cos(TAU * n / sides) + up * sin(TAU * n / sides)
		var q := right * cos(TAU * (n + 1) / sides) + up * sin(TAU * (n + 1) / sides)
		_tri(a + p * ra, a + q * ra, b + p * rb, tone, a.lerp(b, 0.3))
		if rb > 0.01:
			_tri(a + q * ra, b + q * rb, b + p * rb, tone, a.lerp(b, 0.7))
			if capped:
				_tri(b + p * rb, b + q * rb, b + way * rb * 0.5, tone.lightened(0.08), a)


## An uneven ball. `top` colours what faces up.
func _ball(middle: Vector3, half: Vector3, tone: Color, uneven: float, top := Color(0, 0, 0, 0), detail := 0) -> void:
	var list := MeshKit.ico(detail + 1 if _fine else detail)
	var moved := {}
	for i in list.size():
		var key := list[i].snappedf(0.01)
		if not moved.has(key):
			moved[key] = middle + list[i] * half * (1.0 - _rng.randf() * uneven)
		list[i] = moved[key]
	for i in range(0, list.size(), 3):
		var flat := (list[i + 2] - list[i]).cross(list[i + 1] - list[i]).normalized()
		var up := absf(flat.y) if (list[i] + list[i + 1] + list[i + 2]).y / 3.0 > middle.y else 0.0
		_tri(list[i], list[i + 1], list[i + 2], top if top.a > 0.0 and up > 0.6 else tone, middle)


## A pointed crystal with flat sides.
func _spike(foot: Vector3, way: Vector3, radius: float, length: float, tone: Color, tip: Color) -> void:
	way = way.normalized()
	var fine := _fine
	_fine = false # keeps its edges in both looks
	_bar(foot, foot + way * length * 0.72, radius * 0.8, radius, tone, 5, false)
	_bar(foot + way * length * 0.72, foot + way * length, radius, 0.0, tip, 5, false)
	_fine = fine


# The kinds --------------------------------------------------------------------------------------

func _boulder(look: Dictionary) -> void:
	var tone := Color(look.rock[0])
	var cap := Color(look.peak) if look.has("snowy") else tone.lerp(Color(look.top), 0.45)
	_ball(Vector3(0, 0.25, 0), Vector3(1.0, 0.75, 0.85), tone, 0.35, cap)
	_ball(Vector3(1.15, 0.0, 0.5), Vector3(0.45, 0.36, 0.4), Color(look.rock[1]), 0.3, cap)


func _cactus(_look: Dictionary) -> void:
	var tone := Color("68804a")
	_bar(Vector3(0, -0.5, 0), Vector3(0, 7.5, 0), 0.62, 0.52, tone, 6)
	for side: Array in [[1.0, 2.6, 5.4], [-1.0, 3.4, 6.4]]:
		var elbow := Vector3(side[0] * 1.7, side[1] + 0.4, 0)
		_bar(Vector3(0, side[1], 0), elbow, 0.34, 0.38, tone.darkened(0.06), 5)
		_bar(elbow, Vector3(elbow.x * 1.05, side[2], 0), 0.40, 0.34, tone.lightened(0.05), 5)


func _bush(look: Dictionary) -> void:
	var tone := Color(look.plant)
	_ball(Vector3(0, 0.4, 0), Vector3(1.2, 0.95, 1.1), tone, 0.35, tone.lightened(0.14))
	_ball(Vector3(1.0, 0.2, 0.6), Vector3(0.75, 0.6, 0.7), tone.darkened(0.12), 0.35, tone)


## A low tree with a wide dark crown, along dry river beds.
func _scrub(look: Dictionary) -> void:
	var tone := Color(look.plant).darkened(0.18)
	var bark := Color("6a4a38")
	_bar(Vector3(0, -0.5, 0), Vector3(0.5, 2.2, 0.2), 0.4, 0.26, bark, 4)
	_bar(Vector3(0.5, 2.2, 0.2), Vector3(-1.4, 4.0, 0.0), 0.24, 0.14, bark, 4)
	_ball(Vector3(1.1, 4.0, 0.3), Vector3(2.3, 1.4, 2.0), tone, 0.3, tone.lightened(0.12))
	_ball(Vector3(-1.6, 4.6, -0.2), Vector3(1.7, 1.1, 1.5), tone.darkened(0.08), 0.3, tone.lightened(0.10))


func _fir(look: Dictionary) -> void:
	var tone := Color(look.get("fir", "3f6b45"))
	var snowy := look.has("snowy")
	_bar(Vector3(0, -1.0, 0), Vector3(0, 3.0, 0), 0.5, 0.4, Color("5a4334"), 4, false)
	for level in 4:
		var low := 1.8 + level * 2.5
		var wide := 3.2 - level * 0.68
		var spin := level * 0.7
		var sides := 6 if not _fine else 11
		var tip := Vector3(0, low + 4.4, 0)
		for n in sides:
			var a := TAU * n / sides + spin
			var b := TAU * (n + 1) / sides + spin
			var droop := 0.0 if n % 2 else -0.5
			var p := Vector3(cos(a) * wide, low + droop, sin(a) * wide)
			var q := Vector3(cos(b) * wide, low - 0.5 - droop, sin(b) * wide)
			if snowy: # white above, dark under the edge
				_tri(p.lerp(tip, 0.22), q.lerp(tip, 0.22), tip, Color(look.peak).darkened(0.04), Vector3(0, low, 0))
				_tri(p, q, p.lerp(tip, 0.22), tone, Vector3(0, low, 0))
				_tri(q, q.lerp(tip, 0.22), p.lerp(tip, 0.22), tone, Vector3(0, low, 0))
			else:
				_tri(p, q, tip, tone.lightened(level * 0.05), Vector3(0, low, 0))
			if not _fine:
				_tri(p, q, Vector3(0, low + 0.4, 0), tone.darkened(0.45), Vector3(0, low + 3.0, 0))


## A round leafy tree.
func _leaf(look: Dictionary) -> void:
	var tone := Color(look.plant)
	_bar(Vector3(0, -0.8, 0), Vector3(0.2, 4.0, 0), 0.5, 0.35, Color("6b5240"), 4, false)
	_ball(Vector3(0.2, 6.0, 0), Vector3(3.2, 2.7, 3.0), tone, 0.26, tone.lightened(0.16), 1)
	_ball(Vector3(-1.5, 5.0, -1.3), Vector3(1.9, 1.6, 1.8), tone.darkened(0.06), 0.26, tone.lightened(0.08))
	_ball(Vector3(1.9, 4.6, 1.2), Vector3(1.8, 1.4, 1.7), tone.darkened(0.12), 0.26, tone)


func _shard(_look: Dictionary) -> void:
	var tone := Color("8cc4dc")
	_spike(Vector3(0, -0.6, 0), Vector3(0.12, 1, 0.05), 1.0, 7.0, tone, Color("d8f2fa"))
	_spike(Vector3(0.9, -0.6, 0.3), Vector3(0.6, 1, 0.2), 0.7, 4.6, tone.darkened(0.08), Color("c4e8f4"))
	_spike(Vector3(-0.8, -0.6, 0.5), Vector3(-0.5, 1, 0.45), 0.6, 3.8, tone, Color("d8f2fa"))
	_spike(Vector3(0.1, -0.6, -0.9), Vector3(0.1, 1, -0.7), 0.55, 3.2, tone.darkened(0.12), Color("c4e8f4"))


func _crystal(_look: Dictionary) -> void:
	_shine = 0.55
	var tone := Color("5fc9d0")
	_spike(Vector3(0, -0.6, 0), Vector3(-0.1, 1, 0.1), 0.95, 7.5, tone, Color("a8f0ea"))
	_spike(Vector3(0.9, -0.6, 0.2), Vector3(0.55, 1, 0.1), 0.65, 5.0, Color("8f86e0"), Color("c8c0ff"))
	_spike(Vector3(-0.7, -0.6, 0.6), Vector3(-0.5, 1, 0.5), 0.6, 4.2, tone.darkened(0.1), Color("a8f0ea"))
	_shine = 0.0
	_ball(Vector3(0, -0.2, 0), Vector3(1.9, 0.7, 1.7), Color("4b3560"), 0.3)


## A flat-topped tree.
func _umbrella(look: Dictionary) -> void:
	var tone := Color(look.plant)
	var bark := Color("3c2a3e")
	_bar(Vector3(0, -0.8, 0), Vector3(0.6, 5.0, 0.2), 0.5, 0.3, bark, 5, false)
	_bar(Vector3(0.6, 5.0, 0.2), Vector3(-1.8, 7.8, 0.4), 0.28, 0.16, bark, 4, false)
	_bar(Vector3(0.6, 5.0, 0.2), Vector3(2.4, 7.4, -0.4), 0.28, 0.16, bark, 4, false)
	_ball(Vector3(-1.6, 8.3, 0.4), Vector3(3.2, 0.85, 3.0), tone, 0.22, tone.lightened(0.15))
	_ball(Vector3(2.4, 7.7, -0.5), Vector3(2.6, 0.75, 2.4), tone.darkened(0.10), 0.22, tone.lightened(0.10))


## A tall bare trunk with a flat, layered crown.
func _araucaria(look: Dictionary) -> void:
	var tone := Color("47793a").lerp(Color(look.plant), 0.25)
	_bar(Vector3(0, -1.0, 0), Vector3(0.3, 11.5, 0.1), 0.62, 0.3, Color("7a553c"), 5, false)
	for level in 3:
		var high := 8.6 + level * 1.9
		_ball(Vector3(0.25, high, 0.1), Vector3(4.4 - level * 0.9, 0.75, 4.2 - level * 0.9), tone.lightened(level * 0.06), 0.30, tone.lightened(0.12 + level * 0.05))


## Long leaves that arch out from one point and hang down at their tips.
func _fronds(from: Vector3, count: int, reach: float, lift: float, drop: float, wide: float, tone: Color) -> void:
	for n in count:
		var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * n / count + _rng.randf_range(-0.15, 0.15))
		var side := way.cross(Vector3.UP) * wide
		var far := reach * _rng.randf_range(0.85, 1.1)
		var knee := from + way * far * 0.55 + Vector3(0, lift, 0)
		var tip := from + way * far + Vector3(0, lift - drop, 0)
		var under := from - Vector3(0, 6, 0)
		_tri(from, knee + side, knee - side, tone, under)
		_tri(knee + side, tip, knee - side, tone.lightened(0.10), under)


func _tree_fern(look: Dictionary) -> void:
	var tone := Color(look.plant)
	_bar(Vector3(0, -0.8, 0), Vector3(0.7, 6.0, 0.2), 0.45, 0.32, Color("5f4632"), 5, false)
	_fronds(Vector3(0.7, 5.9, 0.2), 9, 4.6, 1.5, 2.3, 0.62, tone)
	_fronds(Vector3(0.7, 6.1, 0.2), 6, 3.0, 2.0, 0.9, 0.5, tone.lightened(0.14))


func _cycad(look: Dictionary) -> void:
	var tone := Color(look.plant).darkened(0.12)
	_ball(Vector3(0, 0.5, 0), Vector3(0.75, 1.1, 0.75), Color("6d5238"), 0.2)
	_fronds(Vector3(0, 1.4, 0), 10, 3.1, 1.5, 1.6, 0.34, tone)
	_ball(Vector3(0, 2.0, 0), Vector3(0.32, 0.75, 0.32), Color("d9873a"), 0.1)


func _fern(look: Dictionary) -> void:
	_fronds(Vector3(0, 0.0, 0), 7, 1.7, 1.0, 0.8, 0.34, Color(look.plant).lightened(0.05))


## What the fire left of a tree.
func _stump(_look: Dictionary) -> void:
	var tone := Color("2e2a2c")
	_bar(Vector3(0, -0.8, 0), Vector3(0.4, 4.6, 0.1), 0.6, 0.36, tone, 5, false)
	_bar(Vector3(0.4, 4.6, 0.1), Vector3(0.1, 8.2, 0.4), 0.36, 0.0, tone.lightened(0.05), 5, false)
	_bar(Vector3(0.25, 3.2, 0.1), Vector3(2.0, 5.2, 0.5), 0.22, 0.0, tone, 4, false)
	_bar(Vector3(0.4, 4.7, 0.1), Vector3(-1.5, 6.4, -0.4), 0.2, 0.0, tone, 4, false)
	_bar(Vector3(0.3, 5.6, 0.2), Vector3(0.9, 7.2, -0.9), 0.16, 0.0, tone, 4, false)


## Black rock with fire still in its cracks.
func _ember(look: Dictionary) -> void:
	var tone := Color(look.rock[2])
	_ball(Vector3(-0.35, 0.35, 0), Vector3(0.75, 0.95, 0.85), tone, 0.3)
	_ball(Vector3(0.65, 0.2, 0.2), Vector3(0.6, 0.65, 0.7), tone.darkened(0.1), 0.3)
	_shine = 1.0
	_ball(Vector3(0.15, 0.12, 0.1), Vector3(0.95, 0.42, 0.85), Color("ff7a24"), 0.2)


## A lump of rock with veins that shine.
func _ore(look: Dictionary) -> void:
	_ball(Vector3(0, 0.2, 0), Vector3(1.7, 0.9, 1.5), Color(look.rock[2]).darkened(0.25), 0.35)
	_shine = 0.8
	_spike(Vector3(0.1, 0.2, 0), Vector3(-0.2, 1, 0.1), 0.6, 3.6, Color("4df59a"), Color("d4ffe2"))
	_spike(Vector3(0.7, 0.1, 0.3), Vector3(0.7, 1, 0.3), 0.42, 2.5, Color("36dc92"), Color("c4ffd8"))
	_spike(Vector3(-0.7, 0.1, -0.2), Vector3(-0.8, 1, -0.3), 0.4, 2.2, Color("4df59a"), Color("d4ffe2"))
	_shine = 0.0


## A work light on a post.
func _pitlamp(_look: Dictionary) -> void:
	_bar(Vector3(0, -0.8, 0), Vector3(0, 7.5, 0), 0.24, 0.18, Color("4a525c"), 4, false)
	_bar(Vector3(0, 7.3, 0), Vector3(1.6, 7.9, 0), 0.2, 0.2, Color("4a525c"), 4, false)
	_shine = 1.0
	_ball(Vector3(1.7, 7.6, 0), Vector3(0.75, 0.5, 0.75), Color("ffd070"), 0.0)
	_shine = 0.0


## A candy cane stuck in the snow.
func _little_cane(_look: Dictionary) -> void:
	var last := Vector3(0, -0.6, 0)
	for n in range(1, 11):
		var p := Vector3(0, n * 1.0 - 0.6, 0) if n < 6 else Vector3(1.3 * (1.0 - cos((n - 5) * 0.66)), 4.4 + 1.3 * sin((n - 5) * 0.66), 0)
		_bar(last, p, 0.42, 0.42, Color("f8f6f2") if n % 2 else Color("d8303c"), 5, n == 10)
		last = p


## A present that fell off the sleigh.
func _gift(_look: Dictionary) -> void:
	var paper := Color("d8303c")
	for part: Array in [[Vector3(1.6, 1.5, 1.6), paper], [Vector3(0.28, 1.56, 1.66), Color("f8f6f2")], [Vector3(1.66, 1.56, 0.28), Color("f8f6f2")]]:
		var h: Vector3 = part[0]
		var c := Vector3(0, 1.2, 0)
		for axis in 3:
			for side: float in [-1.0, 1.0]:
				var out := Vector3.ZERO
				out[axis] = side * h[axis]
				var u := Vector3.ZERO
				u[(axis + 1) % 3] = h[(axis + 1) % 3]
				var v := Vector3.ZERO
				v[(axis + 2) % 3] = h[(axis + 2) % 3]
				var fine := _fine
				_fine = false # keeps its edges in both looks
				_tri(c + out - u - v, c + out + u - v, c + out + u + v, part[1], c)
				_tri(c + out - u - v, c + out + u + v, c + out - u + v, part[1], c)
				_fine = fine


## A street lamp of the elves.
func _lantern(_look: Dictionary) -> void:
	_bar(Vector3(0, -0.8, 0), Vector3(0, 7.0, 0), 0.3, 0.22, Color("2f6f52"), 5, false)
	_bar(Vector3(0, 6.8, 0), Vector3(0, 7.2, 0), 0.9, 0.9, Color("2f6f52"), 5)
	_shine = 1.0
	_ball(Vector3(0, 8.1, 0), Vector3(0.85, 1.0, 0.85), Color("ffc766"), 0.0)
	_shine = 0.0
	_bar(Vector3(0, 9.0, 0), Vector3(0, 10.0, 0), 1.2, 0.1, Color("f8f6f2"), 5)
