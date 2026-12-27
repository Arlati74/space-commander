class_name KeyBody
extends MapMover
## One of the two big living keys: a flat bow with a face on both sides, a shaft, and teeth
## below it. It flies along a Course with its tip ahead. Lengths are those of the giant, times
## `size`. The tip points along -Z, the faces look along X, and the teeth hang down.

const TIP := 1250.0
const TEETH: Array[Vector2] = [Vector2(-1105, 170), Vector2(-965, 235), Vector2(-825, 130), Vector2(-685, 210), Vector2(-545, 155)] ## z, and how deep each is cut
const TOOTH_WIDE := 62.0
const TOOTH_THICK := 38.0
const SHAFT := Vector3(42, -20, 95) ## half as thick, from here up to there
const COLLAR := 330.0
const THICK := 58.0 ## half the bow

var course := Course.new()
var size := 1.0
var round_bow := 300.0 ## radius of the bow, already in metres
var bow := Vector3.ZERO ## its middle
var here := false ## has it come?
var teeth: Array[Piece] = []


func _init(scale: float, fat: float, toothed: bool) -> void:
	size = scale
	round_bow = 300.0 * fat * size
	bow = Vector3(0, 40.0 * size, 400.0 * size + round_bow * 0.93)
	drawn = false
	var p := solids.pieces
	var thick := THICK * size * fat
	p.append(Piece.drum(bow - Vector3(thick, 0, 0), bow + Vector3(thick, 0, 0), round_bow, round_bow, 20).painted(KeyArt.BRASS))
	p.append(_block(Vector3(75, -40, 120), COLLAR, 430.0).painted(KeyArt.OLD_BRASS))
	p.append(_block(SHAFT, -1130.0, COLLAR + 4.0).painted(KeyArt.PALE_BRASS))
	var near := _ring(SHAFT, -1130.0)
	var tip := _ring(Vector3(20, -5, 45), -TIP)
	p.append(Piece.between(near, tip).painted(KeyArt.PALE_BRASS))
	for t in TEETH:
		var one := PackedVector3Array()
		var other := PackedVector3Array()
		for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			one.append(Vector3(c.x * TOOTH_THICK, SHAFT.y + 2.0, t.x + c.y * TOOTH_WIDE) * size)
			other.append(Vector3(c.x * TOOTH_THICK * 0.8, SHAFT.y - t.y, t.x + c.y * TOOTH_WIDE * 0.45) * size)
		teeth.append(Piece.between(one, other).painted(KeyArt.BRASS))
	if toothed:
		p.append_array(teeth)
	else: # cannot lose them
		for t in teeth:
			p.append(t)
	measure()


func _ring(half: Vector3, z: float) -> PackedVector3Array:
	return PackedVector3Array([Vector3(half.x, half.y, z) * size, Vector3(half.x, half.z, z) * size, Vector3(-half.x, half.z, z) * size, Vector3(-half.x, half.y, z) * size])


func _block(half: Vector3, z0: float, z1: float) -> Piece:
	return Piece.between(_ring(half, z0), _ring(half, z1))


func pose(time: float) -> Transform3D:
	if not here or course.legs.is_empty():
		return Transform3D(Basis.from_scale(Vector3.ZERO), Vector3(0, -9000, 0))
	return course.pose(time)


func reset() -> void:
	here = false
	course.clear()
	for t in teeth:
		if not t in solids.pieces:
			solids.pieces.append(t)
	forget()


func forget() -> void:
	_settled = Vector2(INF, INF)
	_seen_at = INF


func fly(leg: Course.Leg) -> void:
	course.add(leg)
	here = true
	forget()


func lose_tooth(n: int) -> void:
	solids.pieces.erase(teeth[n])


func tooth_place(n: int) -> Vector3:
	return Vector3(0, SHAFT.y - TEETH[n].y * 0.55, TEETH[n].x) * size


func tip() -> Vector3:
	return Vector3(0, 0, -TIP) * size


func shaft_end() -> Vector3:
	return Vector3(0, 0, COLLAR) * size
