class_name ShipModel
extends Node3D
## A ship as seen: hull, mounted blasters, thruster flames, shield and cockpit.

const HULL := Color(0.90, 0.94, 0.97)
const SHADE := Color(0.56, 0.65, 0.76)
const DARK := Color(0.20, 0.23, 0.30)
const METAL := Color(0.36, 0.41, 0.50) ## gun barrels
const GLASS := Color(0.05, 0.30, 0.42)
const FIRE := Color(0.45, 0.88, 1.0)
const ORANGE := Color(1.0, 0.47, 0.12)

static var _meshes := {}

var hull := MeshInstance3D.new()
var cockpit := MeshInstance3D.new()
var _stats: ShipStats
var _flame := FIRE
var _guns := Node3D.new()
var _gun_meshes: Array[MeshInstance3D] = []
var _flashes: Array[MeshInstance3D] = []
var _flash_left: Array[float] = []
var _bubble := MeshInstance3D.new()
var _bubble_material := ShaderMaterial.new()
var _bubble_left := 0.0
var _outside := Node3D.new()
var _material := ShaderMaterial.new()
var _plumes := {} ## local thrust direction -> material
var _levels := {}


func _init(stats: ShipStats, loadout: Array[String], skin := {}, with_cockpit := false) -> void:
	_stats = stats
	_material.shader = preload("res://shaders/hull.gdshader")
	add_child(_outside)
	if skin.is_empty():
		skin = Skins.BY_SHIP[stats.id][0]
	_flame = skin.get("fire", FIRE)
	hull.mesh = _cached("%s %s" % [stats.id, skin.id], func() -> ArrayMesh:
		var kit := MeshKit.new()
		Skins.dress(kit, skin, stats.hit_boxes[0].size.z)
		match stats.id:
			"kestrel": return _build_kestrel(kit)
			"condor": return _build_condor(kit)
		return _build_skua(kit))
	hull.material_override = _material
	_outside.add_child(hull)
	_outside.add_child(_guns)
	for slot in stats.gun_slots.size():
		var gun := MeshInstance3D.new()
		gun.material_override = _material
		gun.position = stats.gun_slots[slot]
		_guns.add_child(gun)
		_gun_meshes.append(gun)
		var flash := MeshInstance3D.new()
		flash.mesh = _cached("flash", func() -> ArrayMesh: return MeshKit.globe(1.0, 1, func(_d: Vector3) -> Color: return Color.WHITE))
		flash.position = stats.gun_slots[slot] + Vector3(0, 0, -0.6)
		flash.visible = false
		add_child(flash)
		_flashes.append(flash)
		_flash_left.append(0.0)
	set_guns(loadout)
	if with_cockpit:
		cockpit.mesh = _cached("cockpit %s %s" % [stats.id, skin.id], func() -> ArrayMesh:
			var kit := MeshKit.new()
			Skins.dress(kit, skin, 10.0)
			return _build_cockpit(kit))
		cockpit.material_override = _material
		cockpit.position = stats.eye
		cockpit.visible = false
		add_child(cockpit)
	var bubble := SphereMesh.new()
	bubble.radial_segments = 20
	bubble.rings = 10
	_bubble.mesh = bubble
	_bubble.scale = Vector3(stats.collision_radius * 2.7, stats.collision_radius * 1.5, stats.collision_radius * 3.3)
	_bubble_material.shader = preload("res://shaders/bubble.gdshader")
	_bubble.material_override = _bubble_material
	_bubble.visible = false
	_outside.add_child(_bubble)
	_add_thrusters()


## Swaps the mounted blasters. A short list repeats across the slots.
func set_guns(loadout: Array[String]) -> void:
	for slot in _gun_meshes.size():
		var id := loadout[slot % loadout.size()]
		_gun_meshes[slot].mesh = _cached("gun " + id, func() -> ArrayMesh: return build_gun(id))
		_flashes[slot].material_override = glow_material(Blaster.ALL[id].color)
		_flashes[slot].scale = Vector3.ONE * (0.9 if id == "cannon" else 0.45)


## Turns each gun to where its gimbal points.
func aim_guns(gimbals: Array[Vector3]) -> void:
	for slot in _gun_meshes.size():
		_gun_meshes[slot].basis = Basis.looking_at(gimbals[slot])


func show_shot(slot: int) -> void:
	_flash_left[slot] = 0.05


func show_shield_hit() -> void:
	_bubble_left = 0.35


func animate(dt: float) -> void:
	for i in _flashes.size():
		_flash_left[i] -= dt
		_flashes[i].visible = _flash_left[i] > 0.0
	_bubble_left -= dt
	_bubble.visible = _bubble_left > 0.0
	_bubble_material.set_shader_parameter("strength", maxf(_bubble_left / 0.35, 0.0))


## Flames follow what the thrusters are really doing, so drift can be read.
func show_thrust(ship: FlightModel, dt: float) -> void:
	for direction: Vector3 in _plumes:
		var full := ship.stats.accel_forward if direction == Vector3.FORWARD else ship.stats.accel_strafe
		var target := clampf(ship.acceleration.dot(direction) / full, 0.0, 1.0)
		if direction == Vector3.FORWARD:
			target = maxf(target, 0.14) * (1.5 if ship.boosting else 1.0)
		elif target < 0.04:
			target = 0.0
		_levels[direction] = lerpf(_levels[direction], target, 1.0 - exp(-18.0 * dt))
		_plumes[direction].set_shader_parameter("power", _levels[direction])


func idle_flames() -> void:
	_plumes[Vector3.FORWARD].set_shader_parameter("power", 0.2)


func set_cockpit_view(inside: bool) -> void:
	_outside.visible = not inside
	cockpit.visible = inside


static func glow_material(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color.lerp(Color.WHITE, 0.35)
	return m


static func _cached(key: String, build: Callable) -> ArrayMesh:
	if not _meshes.has(key):
		_meshes[key] = build.call()
	return _meshes[key]


func _add_thrusters() -> void:
	var main_jets: Array = {
		"skua": [[Vector3(2.5, 0, 6.5), 0.55, 7.0], [Vector3(-2.5, 0, 6.5), 0.55, 7.0]],
		"kestrel": [[Vector3(0, 0.3, 8.1), 0.95, 10.0], [Vector3(3.6, -0.2, 7.0), 0.5, 6.0], [Vector3(-3.6, -0.2, 7.0), 0.5, 6.0]],
		"condor": [[Vector3(4.6, 1.3, 9.7), 0.8, 9.0], [Vector3(-4.6, 1.3, 9.7), 0.8, 9.0], [Vector3(4.6, -1.3, 9.7), 0.8, 9.0], [Vector3(-4.6, -1.3, 9.7), 0.8, 9.0]],
	}[_stats.id]
	var jets := []
	for j: Array in main_jets:
		jets.append([j[0], Vector3.BACK, Vector2(j[1], j[2])])
	_add_plumes(Vector3.FORWARD, jets)
	# Small steering jets sit on the ship's outline, whatever its size.
	var body: AABB = _stats.hit_boxes[0]
	var wing: AABB = _stats.hit_boxes[1]
	var small := Vector2(0.03, 0.42) * _stats.collision_radius
	var nose := body.position.z + body.size.z * 0.28
	var tail := body.end.z - body.size.z * 0.22
	var w := body.size.x * 0.40
	var top := body.end.y * 0.45
	var low := body.position.y * 0.75
	var pod := wing.end.x * 0.42
	_add_plumes(Vector3.BACK, [[Vector3(pod, 0, wing.position.z + 1.0), Vector3.FORWARD, small * 1.3], [Vector3(-pod, 0, wing.position.z + 1.0), Vector3.FORWARD, small * 1.3]])
	_add_plumes(Vector3.RIGHT, [[Vector3(-w, 0, nose), Vector3.LEFT, small], [Vector3(-pod, 0, tail), Vector3.LEFT, small]])
	_add_plumes(Vector3.LEFT, [[Vector3(w, 0, nose), Vector3.RIGHT, small], [Vector3(pod, 0, tail), Vector3.RIGHT, small]])
	_add_plumes(Vector3.UP, [[Vector3(0, low, nose), Vector3.DOWN, small], [Vector3(pod, -0.6, tail), Vector3.DOWN, small], [Vector3(-pod, -0.6, tail), Vector3.DOWN, small]])
	_add_plumes(Vector3.DOWN, [[Vector3(0, top, nose), Vector3.UP, small], [Vector3(pod, 0.6, tail), Vector3.UP, small], [Vector3(-pod, 0.6, tail), Vector3.UP, small]])


func _add_plumes(push: Vector3, nozzles: Array) -> void:
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/plume.gdshader")
	if _flame != FIRE:
		material.set_shader_parameter("tint", _flame)
	_plumes[push] = material
	_levels[push] = 0.0
	for n: Array in nozzles:
		var flame := MeshInstance3D.new()
		flame.mesh = _cone(n[2].x, n[2].y)
		flame.material_override = material
		var out: Vector3 = n[1]
		flame.transform = Transform3D(Basis.looking_at(-out, Vector3.UP if absf(out.y) < 0.9 else Vector3.RIGHT), n[0])
		flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_outside.add_child(flame)


static func _cone(radius: float, length: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 8:
		st.set_uv(Vector2(0, 0)); st.add_vertex(Vector3(cos(TAU * i / 8), sin(TAU * i / 8), 0) * radius)
		st.set_uv(Vector2(1, 0)); st.add_vertex(Vector3(cos(TAU * (i + 1) / 8), sin(TAU * (i + 1) / 8), 0) * radius)
		st.set_uv(Vector2(0, 1)); st.add_vertex(Vector3(0, 0, length))
	return st.commit()


## Each blaster has its own outline. The muzzle is at the origin.
static func build_gun(id: String) -> ArrayMesh:
	var k := MeshKit.new()
	var R := MeshKit.ring
	var tint: Color = Blaster.ALL[id].color
	match id:
		"pulse":
			k.loft([R.call(0.0, 0, 0, 0.26, 0.26), R.call(2.4, 0, 0, 0.34, 0.34)], METAL)
			k.loft([R.call(1.0, 0, 0, 0.46, 0.46), R.call(1.35, 0, 0, 0.46, 0.46)], tint, true, true, true)
			k.loft([R.call(2.2, 0, 0, 0.6, 0.6), R.call(4.8, 0, 0.05, 0.75, 0.7)], SHADE)
		"repeater":
			for n in 3:
				var at := Vector2.from_angle(TAU * n / 3 + PI / 2) * 0.2
				k.loft([R.call(0.0, at.x, at.y, 0.15, 0.15), R.call(2.8, at.x, at.y, 0.15, 0.15)], METAL)
			k.loft([R.call(1.3, 0, 0, 0.64, 0.64), R.call(1.6, 0, 0, 0.64, 0.64)], tint, true, true, true)
			k.loft([R.call(2.4, 0, 0, 0.85, 0.7), R.call(4.8, 0, 0.05, 0.75, 0.75)], SHADE)
		"cannon":
			k.loft([R.call(-0.6, 0, 0, 0.62, 0.62), R.call(-0.1, 0, 0, 0.62, 0.62)], METAL)
			k.loft([R.call(-0.1, 0, 0, 0.44, 0.44), R.call(2.4, 0, 0, 0.5, 0.5)], METAL)
			k.loft([R.call(1.5, 0, 0, 0.7, 0.7), R.call(2.0, 0, 0, 0.8, 0.8)], tint, true, true, true)
			k.loft([R.call(2.0, 0, 0, 0.95, 0.95), R.call(4.9, 0, 0.05, 1.1, 0.95)], SHADE)
		"scatter":
			k.loft([R.call(0.9, 0, 0, 1.15, 0.6), R.call(2.0, 0, 0, 0.6, 0.5)], METAL)
			k.loft([R.call(0.88, 0, 0, 0.9, 0.36), R.call(0.92, 0, 0, 0.9, 0.36)], tint, true, true, true)
			k.loft([R.call(2.0, 0, 0, 0.8, 0.7), R.call(4.8, 0, 0.05, 0.85, 0.75)], SHADE)
	return k.commit()


static func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> PackedVector3Array:
	return PackedVector3Array([a, b, c, d])


static func _build_skua(k: MeshKit) -> ArrayMesh:
	var accent := ORANGE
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
	k.slab(_quad(Vector3(0.7, 0, -1.6), Vector3(2.2, 0, 0.2), Vector3(2.2, 0, 5.0), Vector3(0.7, 0, 4.4)), Vector3.UP, 0.7, SHADE)
	k.loft([R.call(-1.0, 2.5, 0, 1.25, 1.2), R.call(-0.7, 2.5, 0, 1.45, 1.4)], DARK)
	k.loft([R.call(-0.7, 2.5, 0, 1.45, 1.4), R.call(2.4, 2.5, 0, 1.6, 1.6), R.call(5.4, 2.5, 0, 1.3, 1.3)], HULL)
	k.loft([R.call(5.4, 2.5, 0, 1.2, 1.2), R.call(6.4, 2.5, 0, 1.35, 1.35)], DARK)
	k.loft([R.call(6.41, 2.5, 0, 1.0, 1.0), R.call(6.45, 2.5, 0, 1.0, 1.0)], FIRE, true, true, true)
	k.loft([R.call(1.2, 2.5, 0, 1.68, 1.68), R.call(1.8, 2.5, 0, 1.7, 1.7)], accent)
	# Forward-swept wings
	k.slab(_quad(Vector3(3.1, 0, 0.8), Vector3(6.4, -0.35, -2.4), Vector3(6.4, -0.35, -0.6), Vector3(3.1, 0, 4.4)), Vector3.UP, 0.24, HULL)
	k.slab(_quad(Vector3(6.4, -0.35, -2.4), Vector3(7.0, -0.42, -3.0), Vector3(7.0, -0.42, -0.9), Vector3(6.4, -0.35, -0.6)), Vector3.UP, 0.26, accent)
	# Tail fins
	k.slab(_quad(Vector3(2.7, 0.7, 2.6), Vector3(3.7, 2.7, 5.4), Vector3(3.7, 2.7, 6.6), Vector3(2.7, 0.7, 5.4)), Vector3(0.89, -0.45, 0), 0.18, HULL)
	k.slab(_quad(Vector3(3.45, 2.2, 4.75), Vector3(3.75, 2.8, 5.55), Vector3(3.75, 2.8, 6.7), Vector3(3.45, 2.2, 6.35)), Vector3(0.89, -0.45, 0), 0.22, accent)
	k.slab(_quad(Vector3(2.6, -0.7, 3.2), Vector3(3.2, -1.7, 5.2), Vector3(3.2, -1.7, 6.0), Vector3(2.6, -0.7, 5.2)), Vector3(0.86, 0.5, 0), 0.16, SHADE)
	return k.commit()


## Swept delta around one large engine, with drooping wingtips.
static func _build_kestrel(k: MeshKit) -> ArrayMesh:
	var accent := ORANGE
	var R := MeshKit.ring
	k.loft([R.call(-10.4, 0, -0.35, 0.5, 0.35), R.call(-8.2, 0, -0.25, 1.6, 0.95), R.call(-5.4, 0, -0.1, 2.5, 1.7)], HULL)
	k.loft([R.call(-8.25, 0, -0.25, 1.66, 1.0), R.call(-7.7, 0, -0.22, 1.86, 1.16)], accent)
	k.loft([R.call(-5.4, 0, -0.1, 2.5, 1.7), R.call(-1.0, 0, 0.1, 3.2, 2.3), R.call(4.0, 0, 0.3, 3.0, 2.5), R.call(7.0, 0, 0.3, 2.3, 2.1)], HULL)
	k.loft([R.call(7.0, 0, 0.3, 2.1, 1.9), R.call(8.0, 0, 0.3, 2.4, 2.2)], DARK)
	k.loft([R.call(8.01, 0, 0.3, 1.8, 1.6), R.call(8.05, 0, 0.3, 1.8, 1.6)], FIRE, true, true, true)
	k.loft([R.call(-6.0, 0, 0.6, 0.7, 0.3), R.call(-4.6, 0, 1.05, 1.5, 1.1), R.call(-2.6, 0, 1.35, 1.65, 1.4), R.call(-0.8, 0, 1.3, 1.2, 0.8)], GLASS)
	k.loft([R.call(-1.2, 0, 1.3, 1.4, 1.0), R.call(5.8, 0, 1.4, 0.5, 0.5)], SHADE)
	k.loft([R.call(-8.6, 0, -1.2, 0.9, 0.5), R.call(-4.0, 0, -1.3, 1.5, 0.9)], SHADE) # chin mount
	# One tall fin
	k.slab(_quad(Vector3(0, 1.3, 2.6), Vector3(0, 3.7, 6.2), Vector3(0, 3.7, 7.8), Vector3(0, 1.3, 6.8)), Vector3.RIGHT, 0.24, HULL)
	k.slab(_quad(Vector3(0, 3.1, 5.3), Vector3(0, 3.75, 6.25), Vector3(0, 3.75, 7.9), Vector3(0, 3.1, 7.55)), Vector3.RIGHT, 0.29, accent)
	k.mirror = true
	# Cheek intakes, then the wing in two bends
	k.loft([R.call(-3.6, 2.1, -0.2, 1.1, 1.3), R.call(-3.2, 2.15, -0.2, 1.3, 1.5)], DARK)
	k.loft([R.call(-3.2, 2.15, -0.2, 1.3, 1.5), R.call(2.0, 2.5, -0.1, 1.6, 1.5), R.call(6.0, 3.6, -0.2, 1.1, 1.1)], SHADE)
	k.loft([R.call(6.0, 3.6, -0.2, 1.0, 1.0), R.call(6.9, 3.6, -0.2, 1.2, 1.2)], DARK)
	k.loft([R.call(6.91, 3.6, -0.2, 0.9, 0.9), R.call(6.95, 3.6, -0.2, 0.9, 0.9)], FIRE, true, true, true)
	k.slab(_quad(Vector3(2.4, 0.1, -3.0), Vector3(6.6, 0.45, 1.4), Vector3(6.6, 0.45, 5.4), Vector3(2.4, 0.1, 6.0)), Vector3.UP, 0.36, HULL)
	k.slab(_quad(Vector3(6.6, 0.45, 1.4), Vector3(9.2, -1.0, 4.2), Vector3(9.2, -1.0, 6.4), Vector3(6.6, 0.45, 5.4)), Vector3(0.48, 0.87, 0), 0.26, HULL)
	k.slab(_quad(Vector3(8.5, -0.6, 3.45), Vector3(9.4, -1.1, 4.4), Vector3(9.4, -1.1, 6.5), Vector3(8.5, -0.6, 6.1)), Vector3(0.48, 0.87, 0), 0.32, accent)
	k.slab(_quad(Vector3(3.4, 0.33, -1.6), Vector3(4.2, 0.4, -0.8), Vector3(4.2, 0.4, 5.6), Vector3(3.4, 0.33, 5.8)), Vector3.UP, 0.36, accent)
	k.loft([R.call(-2.0, 6.6, -0.6, 0.7, 0.8), R.call(3.2, 6.6, -0.1, 0.6, 0.7)], SHADE) # wing gun pylons
	return k.commit()


## A broad armoured slab between two pairs of stacked engines.
static func _build_condor(k: MeshKit) -> ArrayMesh:
	var accent := ORANGE
	var R := MeshKit.ring
	k.loft([R.call(-12.4, 0, -0.5, 1.8, 0.9), R.call(-10.4, 0, -0.3, 3.4, 2.1), R.call(-6.0, 0, 0, 4.6, 3.4)], HULL)
	k.loft([R.call(-10.45, 0, -0.3, 3.46, 2.16), R.call(-9.6, 0, -0.25, 3.72, 2.4)], accent)
	k.loft([R.call(-6.0, 0, 0, 4.6, 3.4), R.call(1.0, 0, 0.1, 5.4, 4.0), R.call(7.5, 0, 0.1, 4.6, 3.6), R.call(9.4, 0, 0.1, 3.0, 2.4)], HULL)
	k.loft([R.call(-9.4, 0, 0.8, 1.2, 0.4), R.call(-7.8, 0, 1.6, 2.2, 1.4), R.call(-5.4, 0, 2.1, 2.3, 1.7), R.call(-3.8, 0, 2.0, 2.0, 1.3)], GLASS)
	k.loft([R.call(-4.0, 0, 2.0, 2.4, 1.6), R.call(3.0, 0, 2.2, 2.2, 1.4), R.call(8.0, 0, 1.8, 1.0, 0.8)], SHADE)
	k.loft([R.call(-9.0, 0, -1.6, 1.6, 0.8), R.call(4.0, 0, -2.0, 2.6, 1.0)], DARK)
	k.loft([R.call(-1.4, 0, 0.1, 5.42, 3.98), R.call(-0.4, 0, 0.1, 5.5, 4.08)], accent)
	k.mirror = true
	# Engine stacks
	for y: float in [1.3, -1.3]:
		k.loft([R.call(1.0, 4.6, y, 1.7, 1.7), R.call(1.6, 4.6, y, 2.0, 2.0)], DARK)
		k.loft([R.call(1.6, 4.6, y, 2.0, 2.0), R.call(5.4, 4.6, y, 2.3, 2.3), R.call(8.6, 4.6, y, 1.9, 1.9)], HULL)
		k.loft([R.call(3.6, 4.6, y, 2.36, 2.36), R.call(4.4, 4.6, y, 2.4, 2.4)], accent)
		k.loft([R.call(8.6, 4.6, y, 1.75, 1.75), R.call(9.6, 4.6, y, 2.0, 2.0)], DARK)
		k.loft([R.call(9.61, 4.6, y, 1.5, 1.5), R.call(9.65, 4.6, y, 1.5, 1.5)], FIRE, true, true, true)
	# Straight thick wings with a gun on each half
	k.slab(_quad(Vector3(2.4, 0, -4.4), Vector3(9.8, -0.1, -1.6), Vector3(9.8, -0.1, 4.6), Vector3(2.4, 0, 6.6)), Vector3.UP, 0.7, HULL)
	k.slab(_quad(Vector3(9.8, -0.1, -1.6), Vector3(11.4, -0.5, 0.2), Vector3(11.4, -0.5, 4.4), Vector3(9.8, -0.1, 4.6)), Vector3.UP, 0.55, accent)
	k.slab(_quad(Vector3(6.9, 0.03, -2.4), Vector3(8.5, 0.0, -1.8), Vector3(8.5, 0.0, 4.8), Vector3(6.9, 0.03, 5.2)), Vector3.UP, 0.78, SHADE)
	k.loft([R.call(-2.4, 6.2, -1.1, 1.0, 1.1), R.call(3.4, 6.2, -0.6, 0.9, 0.9)], SHADE)
	k.loft([R.call(-1.8, 9.4, -0.6, 0.9, 0.9), R.call(3.4, 9.4, -0.4, 0.8, 0.8)], SHADE)
	# Twin stub fins
	k.slab(_quad(Vector3(4.6, 2.3, 4.0), Vector3(5.6, 4.3, 7.4), Vector3(5.6, 4.3, 9.2), Vector3(4.6, 2.3, 8.2)), Vector3(0.89, -0.45, 0), 0.3, HULL)
	k.slab(_quad(Vector3(5.3, 3.7, 6.4), Vector3(5.65, 4.4, 7.5), Vector3(5.65, 4.4, 9.3), Vector3(5.3, 3.7, 8.9)), Vector3(0.89, -0.45, 0), 0.36, accent)
	return k.commit()


## Seen from inside, with the pilot's eye at the origin.
static func _build_cockpit(k: MeshKit) -> ArrayMesh:
	var accent := ORANGE
	var X := Transform3D.IDENTITY
	var panel := Color(0.30, 0.35, 0.44)
	var screen := Color(0.05, 0.22, 0.30)
	k.box(X.translated(Vector3(0, -0.52, -1.06)), Vector3(0.86, 0.035, 0.22), panel)
	k.box(X.translated(Vector3(0, -0.498, -1.15)), Vector3(0.86, 0.01, 0.016), accent)
	k.box(X.translated(Vector3(0, -0.80, -1.02)), Vector3(1.7, 0.54, 0.08), DARK)
	k.mirror = true
	k.box(Transform3D(Basis(Vector3.UP, -0.3), Vector3(0.62, -0.55, -0.96)), Vector3(0.46, 0.035, 0.24), panel)
	k.box(Transform3D(Basis(Vector3.UP, -0.3) * Basis(Vector3.RIGHT, -0.25), Vector3(0.62, -0.68, -0.90)), Vector3(0.3, 0.13, 0.01), screen, true)
	k.box(X.translated(Vector3(0.92, -0.64, -0.2)), Vector3(0.22, 0.16, 1.7), SHADE)
	k.box(X.translated(Vector3(0.86, -0.55, -0.3)), Vector3(0.04, 0.02, 1.2), accent)
	k.beam(Vector3(0.88, -0.58, -1.05), Vector3(0.52, 0.78, -0.62), 0.04, SHADE)
	k.beam(Vector3(0.52, 0.78, -0.62), Vector3(0.46, 0.82, 0.5), 0.04, SHADE)
	k.mirror = false
	k.beam(Vector3(-0.54, 0.78, -0.62), Vector3(0.54, 0.78, -0.62), 0.04, SHADE)
	k.loft([MeshKit.ring(-6.4, 0, -1.8, 0.25, 0.2), MeshKit.ring(-4.6, 0, -1.65, 0.85, 0.5), MeshKit.ring(-1.6, 0, -1.35, 1.3, 0.7)], HULL)
	return k.commit()
