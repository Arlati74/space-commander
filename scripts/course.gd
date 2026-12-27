class_name Course
extends RefCounted
## Where something big flies, told as legs that join smoothly. A leg goes from one place and
## velocity to another and turns on the way. The host plans the legs and sends each one as
## plain numbers, so every copy of a match has the thing in the same place. No nodes.

const NUMBERS := 25
const MEMORY := 9.0 ## seconds of old legs that are kept, for the tail of a swarm

class Leg:
	var t0 := 0.0
	var t1 := 1.0
	var p0 := Vector3.ZERO
	var v0 := Vector3.ZERO
	var p1 := Vector3.ZERO
	var v1 := Vector3.ZERO
	var q0 := Quaternion.IDENTITY ## where it points, before it rolls
	var q1 := Quaternion.IDENTITY
	var roll0 := 0.0 ## radians about its own length
	var spin0 := 0.0 ## and per second, when it begins and ends
	var spin1 := 0.0

	func place(t: float) -> Vector3:
		if t >= t1:
			return p1 + v1 * (t - t1)
		var h := t1 - t0
		var u := maxf(t - t0, 0.0) / h
		var u2 := u * u
		var u3 := u2 * u
		return p0 * (2.0 * u3 - 3.0 * u2 + 1.0) + v0 * (h * (u3 - 2.0 * u2 + u)) + p1 * (3.0 * u2 - 2.0 * u3) + v1 * (h * (u3 - u2))

	func velocity(t: float) -> Vector3:
		if t >= t1:
			return v1
		var h := t1 - t0
		var u := maxf(t - t0, 0.0) / h
		var u2 := u * u
		return (p1 - p0) * ((6.0 * u - 6.0 * u2) / h) + v0 * (3.0 * u2 - 4.0 * u + 1.0) + v1 * (3.0 * u2 - 2.0 * u)

	func turn(t: float) -> Quaternion:
		return q0.slerp(q1, smoothstep(t0, t1, t))

	func roll(t: float) -> float:
		var s := clampf(t - t0, 0.0, t1 - t0)
		return roll0 + spin0 * s + (spin1 - spin0) * s * s / (2.0 * (t1 - t0)) + spin1 * maxf(t - t1, 0.0)

	func spin(t: float) -> float:
		return lerpf(spin0, spin1, clampf((t - t0) / (t1 - t0), 0.0, 1.0))

	func pack() -> PackedFloat32Array:
		return PackedFloat32Array([t0, t1, p0.x, p0.y, p0.z, v0.x, v0.y, v0.z, p1.x, p1.y, p1.z, v1.x, v1.y, v1.z,
			q0.x, q0.y, q0.z, q0.w, q1.x, q1.y, q1.z, q1.w, roll0, spin0, spin1])

var legs: Array[Leg] = []


static func unpack(n: PackedFloat32Array) -> Leg:
	var leg := Leg.new()
	leg.t0 = n[0]
	leg.t1 = maxf(n[1], n[0] + 0.05)
	leg.p0 = Vector3(n[2], n[3], n[4])
	leg.v0 = Vector3(n[5], n[6], n[7])
	leg.p1 = Vector3(n[8], n[9], n[10])
	leg.v1 = Vector3(n[11], n[12], n[13])
	leg.q0 = Quaternion(n[14], n[15], n[16], n[17]).normalized()
	leg.q1 = Quaternion(n[18], n[19], n[20], n[21]).normalized()
	leg.roll0 = n[22]
	leg.spin0 = n[23]
	leg.spin1 = n[24]
	return leg


## Can these numbers from someone else be a leg?
static func fits(n: Variant) -> bool:
	if not n is PackedFloat32Array or n.size() != NUMBERS:
		return false
	for v: float in n:
		if not is_finite(v) or absf(v) > 100000.0:
			return false
	return Vector4(n[14], n[15], n[16], n[17]).length() > 0.5 and Vector4(n[18], n[19], n[20], n[21]).length() > 0.5


## A leg takes the place of all that was planned for after it begins.
func add(leg: Leg) -> void:
	while legs and legs[-1].t0 >= leg.t0:
		legs.pop_back()
	legs.append(leg)
	while legs.size() > 1 and legs[1].t0 < leg.t0 - MEMORY:
		legs.pop_front()


func clear() -> void:
	legs.clear()


func on(t: float) -> Leg:
	for i in range(legs.size() - 1, 0, -1):
		if t >= legs[i].t0:
			return legs[i]
	return legs[0]


func ends() -> float:
	return legs[-1].t1 if legs else -INF


## The next leg, from where it will be at `start`. `turned` is where it points at the end.
func plan(start: float, seconds: float, place: Vector3, velocity: Vector3, turned: Quaternion, spin := 0.0) -> Leg:
	var leg := Leg.new()
	leg.t0 = start
	leg.t1 = start + maxf(seconds, 0.1)
	leg.p1 = place
	leg.v1 = velocity
	leg.q1 = turned
	leg.spin1 = spin
	if legs:
		var last := on(start)
		leg.p0 = last.place(start)
		leg.v0 = last.velocity(start)
		leg.q0 = last.turn(start)
		leg.roll0 = last.roll(start)
		leg.spin0 = last.spin(start)
	return unpack(leg.pack()) # rounded like in everyone else's copy


func pose(t: float) -> Transform3D:
	var leg := on(t)
	return Transform3D(Basis(leg.turn(t)) * Basis(Vector3.BACK, leg.roll(t)), leg.place(t))


## The shortest turn that makes something that points like `from` point along `way`.
static func toward(from: Quaternion, way: Vector3) -> Quaternion:
	var now := from * Vector3.FORWARD
	var axis := now.cross(way.normalized())
	if axis.length() < 0.0001:
		return from if now.dot(way) > 0.0 else (Quaternion(from * Vector3.UP, PI) * from).normalized()
	return (Quaternion(axis.normalized(), now.angle_to(way)) * from).normalized()
