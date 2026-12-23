class_name PilotFigure
extends Node3D
## A pilot in a flight suit, 1.8 m tall. Arms and legs bend by themselves to
## wherever the hands and feet are put. The pilot faces -Z.

const SUIT := Color(0.80, 0.84, 0.90)
const DARK := Color(0.17, 0.19, 0.25)
const VISOR := Color(0.05, 0.32, 0.46)
const LIGHT := Color(0.45, 0.88, 1.0)
const HIP_HEIGHT := 0.90 ## above the soles when standing
const HEAD := 0.73 ## above the hips
const THIGH := 0.43
const SHIN := 0.43
const UPPER_ARM := 0.29
const FOREARM := 0.29
const ANKLE := 0.09

var _body: Node3D
var _head: Node3D
var _limbs := {} ## name and side -> node


func _init(accent: Color) -> void:
	var material := Style.hull(0.5, Color.WHITE, 2.0)
	var make := func(build: Callable) -> Node3D:
		var kit := MeshKit.new()
		kit.shade_variation = 0.03
		build.call(kit)
		var node := MeshInstance3D.new()
		node.mesh = kit.commit()
		node.material_override = material
		add_child(node)
		return node
	_body = make.call(func(k: MeshKit) -> void:
		k.loft([_oval(-0.13, 0.27, 0.20), _oval(0.0, 0.33, 0.23), _oval(0.06, 0.31, 0.22)], DARK)
		k.loft([_oval(0.05, 0.325, 0.235), _oval(0.10, 0.325, 0.235)], accent)
		k.loft([_oval(0.09, 0.30, 0.21), _oval(0.26, 0.34, 0.23), _oval(0.42, 0.41, 0.25), _oval(0.52, 0.26, 0.19)], SUIT)
		k.loft([_oval(0.51, 0.24, 0.24), _oval(0.57, 0.25, 0.25)], DARK)
		k.box(Transform3D(Basis.IDENTITY, Vector3(0, 0.32, 0.19)), Vector3(0.32, 0.42, 0.16), DARK)
		k.box(Transform3D(Basis.IDENTITY, Vector3(0, 0.40, 0.275)), Vector3(0.20, 0.035, 0.02), LIGHT, true)
		k.box(Transform3D(Basis.IDENTITY, Vector3(0, 0.33, -0.125)), Vector3(0.17, 0.11, 0.05), DARK)
		k.box(Transform3D(Basis.IDENTITY, Vector3(0.035, 0.34, -0.152)), Vector3(0.05, 0.03, 0.01), LIGHT, true)
		k.mirror = true
		k.loft([_oval(0.38, 0.13, 0.18, 0.215), _oval(0.46, 0.15, 0.19, 0.22), _oval(0.51, 0.09, 0.12, 0.20)], accent))
	_head = make.call(func(k: MeshKit) -> void:
		k.loft([_oval(-0.15, 0.17, 0.18), _oval(-0.08, 0.27, 0.29), _oval(0.03, 0.31, 0.33), _oval(0.12, 0.25, 0.27), _oval(0.17, 0.12, 0.13)], SUIT)
		k.loft([_oval(-0.075, 0.20, 0.10, 0.0, -0.115), _oval(0.0, 0.25, 0.13, 0.0, -0.12), _oval(0.075, 0.22, 0.10, 0.0, -0.11)], VISOR)
		k.box(Transform3D(Basis.IDENTITY, Vector3(0, 0.155, 0.0)), Vector3(0.05, 0.05, 0.24), accent)
		k.mirror = true
		k.box(Transform3D(Basis.IDENTITY, Vector3(0.155, -0.02, 0.01)), Vector3(0.04, 0.11, 0.11), DARK))
	for side in 2:
		_limbs[["thigh", side]] = make.call(func(k: MeshKit) -> void:
			k.loft([MeshKit.ring(0.03, 0, 0, 0.17, 0.18), MeshKit.ring(-THIGH, 0, 0, 0.125, 0.13)], SUIT)
			k.box(Transform3D(Basis.IDENTITY, Vector3(0, 0.05, -THIGH)), Vector3(0.11, 0.07, 0.13), DARK))
		_limbs[["shin", side]] = make.call(func(k: MeshKit) -> void:
			k.loft([MeshKit.ring(0.02, 0, 0, 0.125, 0.13), MeshKit.ring(-0.2, 0, 0, 0.12, 0.125)], SUIT)
			k.loft([MeshKit.ring(-0.2, 0, 0, 0.135, 0.14), MeshKit.ring(-SHIN - 0.02, 0, 0, 0.115, 0.12)], DARK))
		_limbs[["foot", side]] = make.call(func(k: MeshKit) -> void:
			k.loft([_oval(0.0, 0.115, 0.29, 0.0, -0.05), _oval(0.05, 0.11, 0.27, 0.0, -0.045), _oval(0.11, 0.10, 0.13, 0.0, 0.01)], DARK)
			k.loft([_oval(0.025, 0.12, 0.295, 0.0, -0.05), _oval(0.04, 0.12, 0.295, 0.0, -0.05)], accent))
		_limbs[["upper", side]] = make.call(func(k: MeshKit) -> void:
			k.loft([MeshKit.ring(0.03, 0, 0, 0.125, 0.13), MeshKit.ring(-UPPER_ARM, 0, 0, 0.10, 0.10)], SUIT))
		_limbs[["fore", side]] = make.call(func(k: MeshKit) -> void:
			k.loft([MeshKit.ring(0.02, 0, 0, 0.10, 0.10), MeshKit.ring(-0.21, 0, 0, 0.085, 0.085)], SUIT)
			k.loft([MeshKit.ring(-0.19, 0, 0, 0.10, 0.10), MeshKit.ring(-0.23, 0, 0, 0.10, 0.10)], accent)
			k.loft([MeshKit.ring(-0.22, 0, 0, 0.08, 0.075), MeshKit.ring(-FOREARM - 0.08, 0, 0, 0.09, 0.05)], DARK))


## Everything is given in the space of this node. Side 0 is left, 1 is right.
func pose(hips: Transform3D, feet: Array[Transform3D], hands: Array[Vector3], gaze: Basis) -> void:
	_body.transform = hips
	_head.transform = Transform3D(gaze, hips * Vector3(0, HEAD, -0.01))
	for side in 2:
		var out := -1.0 if side == 0 else 1.0
		_limbs[["foot", side]].transform = feet[side]
		_bend("thigh", "shin", side, hips * Vector3(out * 0.09, -0.05, 0), feet[side] * Vector3(0, ANKLE, 0.02), THIGH, SHIN,
			(-hips.basis.z - feet[side].basis.z + hips.basis.x * out * 0.25).normalized())
		_bend("upper", "fore", side, hips * Vector3(out * 0.235, 0.46, 0), hands[side], UPPER_ARM, FOREARM,
			(hips.basis.z * 0.7 - hips.basis.y + hips.basis.x * out * 0.6).normalized())


## Puts two bones between `from` and `to`, with the joint toward `way`.
func _bend(first: String, second: String, side: int, from: Vector3, to: Vector3, a: float, b: float, way: Vector3) -> void:
	var reach := to - from
	var far := clampf(reach.length(), absf(a - b) + 0.02, a + b - 0.002)
	var along := reach.normalized()
	var off := (way - along * way.dot(along)).normalized()
	var x := (a * a - b * b + far * far) / (2.0 * far)
	var joint := from + along * x + off * sqrt(maxf(a * a - x * x, 0.0))
	var end := from + along * far
	_limbs[[first, side]].transform = Transform3D(Basis.looking_at(joint - from, off), from)
	_limbs[[second, side]].transform = Transform3D(Basis.looking_at(end - joint, off), joint)


## Where a walker's (or climber's) foot is after covering `gone` metres: how far
## along, and 0..1 how high it is lifted. Steps are `step` metres apart.
static func stride(gone: float, side: int, step: float) -> Vector2:
	const PLANTED := 0.58
	var cycle := gone / (2.0 * step) + side * 0.5
	var n := floorf(cycle)
	var part := cycle - n
	var spot := (n - side * 0.5 + PLANTED * 0.5) * 2.0 * step
	if part < PLANTED:
		return Vector2(spot, 0.0)
	var swing := (part - PLANTED) / (1.0 - PLANTED)
	return Vector2(spot + smoothstep(0.0, 1.0, swing) * 2.0 * step, sin(swing * PI))


static func _oval(y: float, w: float, d: float, x := 0.0, z := 0.0) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in 8:
		var a := TAU * (i + 0.5) / 8.0
		out.append(Vector3(x + cos(a) * w * 0.541, y, z + sin(a) * d * 0.541))
	return out
