class_name ShipModel
extends Node3D
## The Skua: a light, forward-swept duelist. Hull, thruster flames and cockpit.

const HULL := Color(0.86, 0.92, 0.95)
const SHADE := Color(0.52, 0.62, 0.72)
const DARK := Color(0.17, 0.20, 0.26)
const ACCENT := Color(1.0, 0.50, 0.14)
const GLASS := Color(0.06, 0.34, 0.40)
const FIRE := Color(0.45, 0.92, 1.0)
const EYE := Vector3(0, 1.25, -2.6) ## pilot's head

var hull := MeshInstance3D.new()
var cockpit := MeshInstance3D.new()
var _material: ShaderMaterial
var _plumes := {} ## local thrust direction -> material
var _levels := {}


func _init(accent := ACCENT) -> void:
	_material = ShaderMaterial.new()
	_material.shader = preload("res://shaders/hull.gdshader")
	_material.set_shader_parameter("detail", preload("res://art/panel.png"))
	hull.mesh = _build_hull(accent)
	hull.material_override = _material
	add_child(hull)
	var inside: ShaderMaterial = _material.duplicate()
	inside.set_shader_parameter("rim", 0.0)
	cockpit.mesh = _build_cockpit(accent)
	cockpit.material_override = inside
	cockpit.position = EYE
	add_child(cockpit)
	# direction the ship is pushed -> nozzles: position, direction of flame, size
	_add_plumes(Vector3.FORWARD, [[Vector3(2.5, 0, 6.5), Vector3.BACK, Vector2(0.55, 7.0)], [Vector3(-2.5, 0, 6.5), Vector3.BACK, Vector2(0.55, 7.0)]])
	_add_plumes(Vector3.BACK, [[Vector3(3.3, 0.1, -1.0), Vector3.FORWARD, Vector2(0.2, 3.0)], [Vector3(-3.3, 0.1, -1.0), Vector3.FORWARD, Vector2(0.2, 3.0)]])
	_add_plumes(Vector3.RIGHT, [[Vector3(-0.8, 0, -4.6), Vector3.LEFT, Vector2(0.16, 2.2)], [Vector3(-3.3, 0, 4.6), Vector3.LEFT, Vector2(0.16, 2.2)]])
	_add_plumes(Vector3.LEFT, [[Vector3(0.8, 0, -4.6), Vector3.RIGHT, Vector2(0.16, 2.2)], [Vector3(3.3, 0, 4.6), Vector3.RIGHT, Vector2(0.16, 2.2)]])
	_add_plumes(Vector3.UP, [[Vector3(0, -0.8, -4.2), Vector3.DOWN, Vector2(0.18, 2.4)], [Vector3(2.5, -0.8, 3.0), Vector3.DOWN, Vector2(0.18, 2.4)], [Vector3(-2.5, -0.8, 3.0), Vector3.DOWN, Vector2(0.18, 2.4)]])
	_add_plumes(Vector3.DOWN, [[Vector3(0, 0.6, -5.6), Vector3.UP, Vector2(0.16, 2.0)], [Vector3(2.5, 0.8, 1.4), Vector3.UP, Vector2(0.16, 2.0)], [Vector3(-2.5, 0.8, 1.4), Vector3.UP, Vector2(0.16, 2.0)]])


## Flames follow what the thrusters are really doing, so drift can be read.
func show_thrust(ship: FlightModel, dt: float) -> void:
	var a := ship.acceleration
	for direction: Vector3 in _plumes:
		var full := ship.stats.accel_forward if direction == Vector3.FORWARD else ship.stats.accel_strafe
		var target := clampf(a.dot(direction) / full, 0.0, 1.0)
		if direction == Vector3.FORWARD:
			target = maxf(target, 0.14) * (1.5 if ship.boosting else 1.0)
		elif target < 0.04:
			target = 0.0
		_levels[direction] = lerpf(_levels[direction], target, 1.0 - exp(-18.0 * dt))
		_plumes[direction].set_shader_parameter("power", _levels[direction])
	_material.set_shader_parameter("glow", 0.7 + _levels[Vector3.FORWARD] * 0.7)


func set_cockpit_view(inside: bool) -> void:
	hull.visible = not inside
	cockpit.visible = inside
	for child in get_children():
		if child.has_meta("plume"):
			child.visible = not inside


func _add_plumes(push: Vector3, nozzles: Array) -> void:
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/plume.gdshader")
	_plumes[push] = material
	_levels[push] = 0.0
	for n: Array in nozzles:
		var flame := MeshInstance3D.new()
		flame.mesh = _cone(n[2].x, n[2].y)
		flame.material_override = material
		var out: Vector3 = n[1]
		flame.transform = Transform3D(Basis.looking_at(-out, Vector3.UP if absf(out.y) < 0.9 else Vector3.RIGHT), n[0])
		flame.set_meta("plume", true)
		flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(flame)


static func _cone(radius: float, length: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 6:
		st.set_uv(Vector2(0, 0)); st.add_vertex(Vector3(cos(TAU * i / 6), sin(TAU * i / 6), 0) * radius)
		st.set_uv(Vector2(1, 0)); st.add_vertex(Vector3(cos(TAU * (i + 1) / 6), sin(TAU * (i + 1) / 6), 0) * radius)
		st.set_uv(Vector2(0, 1)); st.add_vertex(Vector3(0, 0, length))
	return st.commit()


static func _build_hull(accent: Color) -> ArrayMesh:
	var k := MeshKit.new()
	var R := MeshKit.ring
	# Spine
	k.loft([R.call(-9.0, 0, -0.15, 0.25, 0.2), R.call(-7.2, 0, -0.1, 0.9, 0.6), R.call(-4.6, 0, 0, 1.6, 1.15)], HULL)
	k.loft([R.call(-4.6, 0, 0, 1.6, 1.15), R.call(-4.2, 0, 0, 1.75, 1.25)], accent)
	k.loft([R.call(-4.2, 0, 0, 1.75, 1.25), R.call(-0.5, 0, 0.05, 2.1, 1.6), R.call(3.0, 0, 0.1, 2.0, 1.5), R.call(6.0, 0, 0.15, 1.1, 0.8)], HULL)
	k.loft([R.call(-4.4, 0, 0.55, 0.4, 0.2), R.call(-3.4, 0, 0.8, 1.05, 0.85), R.call(-1.8, 0, 0.95, 1.15, 1.05), R.call(-0.4, 0, 0.9, 0.8, 0.5)], GLASS)
	k.loft([R.call(-0.6, 0, 0.9, 0.9, 0.7), R.call(4.6, 0, 0.7, 0.4, 0.4)], SHADE)
	k.loft([R.call(-5.6, 0, -0.75, 0.35, 0.3), R.call(-1.0, 0, -0.9, 0.7, 0.6)], DARK)
	k.mirror = true
	# Shoulders and engine pods
	k.slab(PackedVector3Array([Vector3(0.7, 0, -1.6), Vector3(2.2, 0, 0.2), Vector3(2.2, 0, 5.0), Vector3(0.7, 0, 4.4)]), Vector3.UP, 0.7, SHADE)
	k.loft([R.call(-1.0, 2.5, 0, 1.25, 1.2), R.call(-0.7, 2.5, 0, 1.45, 1.4)], DARK)
	k.loft([R.call(-0.7, 2.5, 0, 1.45, 1.4), R.call(2.4, 2.5, 0, 1.6, 1.6), R.call(5.4, 2.5, 0, 1.3, 1.3)], HULL)
	k.loft([R.call(5.4, 2.5, 0, 1.2, 1.2), R.call(6.4, 2.5, 0, 1.35, 1.35)], DARK)
	k.loft([R.call(6.41, 2.5, 0, 1.0, 1.0), R.call(6.45, 2.5, 0, 1.0, 1.0)], FIRE, true, true, true)
	k.loft([R.call(1.2, 2.5, 0, 1.68, 1.68), R.call(1.8, 2.5, 0, 1.7, 1.7)], accent)
	# Forward-swept wings
	k.slab(PackedVector3Array([Vector3(3.1, 0, 0.8), Vector3(6.4, -0.35, -2.4), Vector3(6.4, -0.35, -0.6), Vector3(3.1, 0, 4.4)]), Vector3.UP, 0.24, HULL)
	k.slab(PackedVector3Array([Vector3(6.4, -0.35, -2.4), Vector3(7.0, -0.42, -3.0), Vector3(7.0, -0.42, -0.9), Vector3(6.4, -0.35, -0.6)]), Vector3.UP, 0.26, accent)
	# Guns
	k.loft([R.call(-4.4, 5.0, -0.5, 0.22, 0.22), R.call(-1.8, 5.0, -0.5, 0.26, 0.26)], DARK)
	k.loft([R.call(-1.8, 5.0, -0.45, 0.6, 0.55), R.call(1.0, 5.0, -0.3, 0.45, 0.4)], SHADE)
	# Tail fins
	k.slab(PackedVector3Array([Vector3(2.7, 0.7, 2.6), Vector3(3.7, 2.7, 5.4), Vector3(3.7, 2.7, 6.6), Vector3(2.7, 0.7, 5.4)]), Vector3(0.89, -0.45, 0), 0.18, HULL)
	k.slab(PackedVector3Array([Vector3(3.45, 2.2, 4.75), Vector3(3.75, 2.8, 5.55), Vector3(3.75, 2.8, 6.7), Vector3(3.45, 2.2, 6.35)]), Vector3(0.89, -0.45, 0), 0.22, accent)
	k.slab(PackedVector3Array([Vector3(2.6, -0.7, 3.2), Vector3(3.2, -1.7, 5.2), Vector3(3.2, -1.7, 6.0), Vector3(2.6, -0.7, 5.2)]), Vector3(0.86, 0.5, 0), 0.16, SHADE)
	return k.commit()


## Seen from inside, with the pilot's eye at the origin.
static func _build_cockpit(accent: Color) -> ArrayMesh:
	var k := MeshKit.new()
	k.tile = 1.2
	var X := Transform3D.IDENTITY
	# Dashboard: a hood with screens set into the face below it
	var panel := Color(0.34, 0.40, 0.50)
	k.box(X.translated(Vector3(0, -0.50, -1.06)), Vector3(0.86, 0.035, 0.22), panel)
	k.box(X.translated(Vector3(0, -0.478, -1.15)), Vector3(0.86, 0.01, 0.02), accent)
	k.box(X.translated(Vector3(0, -0.78, -1.02)), Vector3(1.7, 0.54, 0.08), DARK)
	var tilt := Basis(Vector3.RIGHT, -0.25)
	k.box(Transform3D(tilt, Vector3(0, -0.63, -0.94)), Vector3(0.34, 0.17, 0.02), panel)
	k.box(Transform3D(tilt, Vector3(0, -0.63, -0.925)), Vector3(0.30, 0.13, 0.01), Color(0.10, 0.40, 0.44), true)
	k.mirror = true
	k.box(Transform3D(Basis(Vector3.UP, -0.3), Vector3(0.62, -0.53, -0.96)), Vector3(0.46, 0.035, 0.24), panel)
	k.box(Transform3D(Basis(Vector3.UP, -0.3) * tilt, Vector3(0.40, -0.63, -0.93)), Vector3(0.25, 0.15, 0.02), panel)
	k.box(Transform3D(Basis(Vector3.UP, -0.3) * tilt, Vector3(0.397, -0.63, -0.915)), Vector3(0.21, 0.11, 0.01), Color(0.12, 0.46, 0.50), true)
	for b in 4:
		k.box(X.translated(Vector3(0.60 + b * 0.045, -0.60, -0.93)), Vector3(0.025, 0.025, 0.02), accent if b == 1 else FIRE * 0.6, true)
	# Side sills and canopy frame
	k.box(X.translated(Vector3(0.90, -0.62, -0.2)), Vector3(0.22, 0.16, 1.7), SHADE)
	k.box(X.translated(Vector3(0.84, -0.53, -0.3)), Vector3(0.05, 0.02, 1.2), accent)
	k.beam(Vector3(0.86, -0.56, -1.05), Vector3(0.46, 0.74, -0.62), 0.045, SHADE)
	k.beam(Vector3(0.46, 0.74, -0.62), Vector3(0.40, 0.78, 0.5), 0.045, SHADE)
	k.mirror = false
	k.beam(Vector3(-0.48, 0.74, -0.62), Vector3(0.48, 0.74, -0.62), 0.045, SHADE)
	# Nose, visible over the dash
	k.tile = 3.0
	k.loft([MeshKit.ring(-6.4, 0, -1.75, 0.25, 0.2), MeshKit.ring(-4.6, 0, -1.6, 0.85, 0.5), MeshKit.ring(-1.6, 0, -1.3, 1.3, 0.7)], HULL)
	return k.commit()
