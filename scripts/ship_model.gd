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

## The glass over the seat, as rings from front to back: z, y, width, height.
const CANOPY := {
	"skua": [[-4.4, 0.55, 0.4, 0.2], [-3.4, 0.8, 1.05, 0.85], [-1.8, 0.95, 1.15, 1.05], [-0.4, 0.9, 0.8, 0.5]],
	"kestrel": [[-6.0, 0.6, 0.7, 0.3], [-4.6, 1.05, 1.5, 1.1], [-2.6, 1.35, 1.65, 1.4], [-0.8, 1.3, 1.2, 0.8]],
	"condor": [[-9.4, 0.8, 1.2, 0.4], [-7.8, 1.6, 2.2, 1.4], [-5.4, 2.1, 2.3, 1.7], [-3.8, 2.0, 2.0, 1.3]],
}
## Height of the hull's back under each of those rings.
const DECKING := {"skua": [0.61, 0.69, 0.78, 0.86], "kestrel": [0.70, 0.88, 1.09, 1.27], "condor": [1.02, 1.38, 1.79, 1.87]}
const FRAME_HINGE := 0.6 ## behind the pilot's eye
const CANOPY_SWING := 1.05 ## radians when fully open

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
var _material := Style.hull(0.35)
var _canopy: MeshInstance3D ## only while boarding
var _seat: MeshInstance3D
var _frame := MeshInstance3D.new() ## the canopy seen from the seat
var _skin := {}
var _plumes := {} ## local thrust direction -> material
var _levels := {}


func _init(stats: ShipStats, loadout: Array[String], skin := {}, with_cockpit := false) -> void:
	_stats = stats
	add_child(_outside)
	if skin.is_empty():
		skin = Skins.BY_SHIP[stats.id][0]
	_skin = skin
	_flame = skin.get("fire", FIRE)
	hull.mesh = _hull_mesh(false)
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
		_frame.mesh = _cached("frame %s %s" % [stats.id, skin.id], func() -> ArrayMesh:
			var kit := MeshKit.new()
			Skins.dress(kit, skin, 10.0)
			return _build_frame(kit))
		_frame.material_override = _material
		_frame.position.z = FRAME_HINGE
		cockpit.add_child(_frame)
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
		_gun_meshes[slot].mesh = gun_mesh(id)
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


## The main engines waking up, 0 to 1, before the ship can fly.
func warm_engines(heat: float) -> void:
	for direction: Vector3 in _plumes:
		_levels[direction] = 0.14 * heat if direction == Vector3.FORWARD else 0.0
		_plumes[direction].set_shader_parameter("power", _levels[direction])


func idle_flames() -> void:
	_plumes[Vector3.FORWARD].set_shader_parameter("power", 0.2)


func set_cockpit_view(inside: bool) -> void:
	_outside.visible = not inside
	cockpit.visible = inside


## Swings the canopy, 0 shut to 1 open, with a seat to see underneath.
func open_canopy(open: float) -> void:
	if _canopy == null:
		hull.mesh = _hull_mesh(true)
		_canopy = MeshInstance3D.new()
		_canopy.mesh = _cached("canopy %s %s" % [_stats.id, _skin.id], func() -> ArrayMesh:
			var kit := MeshKit.new()
			Skins.dress(kit, _skin, 10.0)
			return _build_canopy(kit, _stats.id))
		_canopy.material_override = _material
		_canopy.position = canopy_hinge(_stats.id)
		_outside.add_child(_canopy)
		_seat = MeshInstance3D.new()
		_seat.mesh = _cached("seat %s %s" % [_stats.id, _skin.id], func() -> ArrayMesh:
			var kit := MeshKit.new() # the accent comes from the skin, the rest does not
			var accent: Color = _skin.get("accent", ORANGE)
			kit.painter = func(color: Color, _at: Vector3, _normal: Vector3) -> Color: return accent if color == ORANGE else color
			_add_seat(kit, _stats)
			return kit.commit())
		_seat.material_override = _material
		_outside.add_child(_seat)
	_canopy.rotation.x = open * CANOPY_SWING
	_frame.rotation.x = open * CANOPY_SWING


## Back to one solid hull, as it flies.
func seal_canopy() -> void:
	_frame.rotation.x = 0.0
	if _canopy:
		_canopy.queue_free()
		_seat.queue_free()
		_canopy = null
		hull.mesh = _hull_mesh(false)


static func canopy_hinge(id: String) -> Vector3:
	return Vector3(0, DECKING[id][3], CANOPY[id][3][0])


## How high the hull's back is under the glass.
static func decking(id: String, z: float) -> float:
	for r in 3:
		if z <= CANOPY[id][r + 1][0]:
			return remap(z, CANOPY[id][r][0], CANOPY[id][r + 1][0], DECKING[id][r], DECKING[id][r + 1])
	return DECKING[id][3]


## Width of the glass, and the height of its top.
static func canopy_size(id: String, z: float) -> Vector2:
	var rings: Array = CANOPY[id]
	for r in 3:
		if z <= rings[r + 1][0]:
			var t := inverse_lerp(rings[r][0], rings[r + 1][0], z)
			return Vector2(lerpf(rings[r][2], rings[r + 1][2], t), lerpf(rings[r][1] + rings[r][3] * 0.5, rings[r + 1][1] + rings[r + 1][3] * 0.5, t))
	return Vector2.ZERO


func _hull_mesh(open: bool) -> ArrayMesh:
	return _painted_hull(_stats, _skin, open)


static func _painted_hull(stats: ShipStats, skin: Dictionary, open: bool) -> ArrayMesh:
	return _cached("%s %s%s" % [stats.id, skin.id, " open" if open else ""], func() -> ArrayMesh:
		var kit := MeshKit.new()
		Skins.dress(kit, skin, stats.hit_boxes[0].size.z)
		if open:
			kit.hole = _well_planes(stats)
		match stats.id:
			"kestrel": return _build_kestrel(kit, open)
			"condor": return _build_condor(kit, open)
		return _build_skua(kit, open))


## The closed hull in a skin, for cutting into pieces.
static func hull_of(stats: ShipStats, skin: Dictionary) -> ArrayMesh:
	return _painted_hull(stats, skin, false)


static func gun_mesh(id: String) -> ArrayMesh:
	return _cached("gun " + id, func() -> ArrayMesh: return build_gun(id))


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


static func _add_glass(k: MeshKit, id: String) -> void:
	k.loft(CANOPY[id].map(func(r: Array) -> PackedVector3Array: return MeshKit.ring(r[0], 0, r[1], r[2], r[3])), GLASS)


## The glass as a shell that shows its inside, with the hinge at zero.
static func _build_canopy(k: MeshKit, id: String) -> ArrayMesh:
	var hinge := canopy_hinge(id)
	var rings: Array[PackedVector3Array] = []
	for r: Array in CANOPY[id]:
		var ring := MeshKit.ring(r[0], 0, r[1], r[2], r[3])
		for i in ring.size():
			ring[i] -= hinge
		rings.append(ring)
	var lining := Color(0.10, 0.36, 0.48)
	for r in 3:
		var a := rings[r]
		var b := rings[r + 1]
		var middle := Vector3.ZERO
		for i in 8:
			middle += (a[i] + b[i]) / 16.0
		for i: int in [0, 1, 5, 6, 7]: # not the bottom
			var j := (i + 1) % 8
			var pane := PackedVector3Array([a[i], a[j], b[j], b[i]])
			var center := (a[i] + a[j] + b[i] + b[j]) / 4.0
			k.face(pane, middle, GLASS)
			for n in 4:
				pane[n] = middle + (pane[n] - middle) * 0.95
			k.face(pane, center * 2.0 - middle, lining)
		for i: int in [1, 2, 5, 6]:
			k.beam(a[i], b[i], 0.07 if i in [2, 5] else 0.045, SHADE)
	for r in [1, 2]:
		for i: int in [0, 1, 5, 6, 7]:
			k.beam(rings[r][i], rings[r][(i + 1) % 8], 0.06, SHADE)
	return k.commit()


## Where the pilot's head is when seated. Low enough to sit in the hull, not on it.
static func seat_head(stats: ShipStats) -> Vector3:
	var z := stats.eye.z
	return Vector3(0, minf(minf(stats.eye.y, canopy_size(stats.id, z).y - 0.26), decking(stats.id, z) + 0.42), z)


## The opening in the hull: front and back (z), half widths there, and the floor.
static func _well(stats: ShipStats) -> Dictionary:
	var front := stats.eye.z - 1.22
	var back := stats.eye.z + 0.5
	return {"front": front, "back": back, "wide_front": canopy_size(stats.id, front).x * 0.44, "wide_back": canopy_size(stats.id, back).x * 0.44,
		"floor": seat_head(stats).y - PilotFigure.HEAD - 0.36}


## The same opening as planes, for cutting the hull.
static func _well_planes(stats: ShipStats) -> Array[Plane]:
	var w := _well(stats)
	var out: Array[Plane] = [Plane(Vector3.FORWARD, Vector3(0, 0, w.front)), Plane(Vector3.BACK, Vector3(0, 0, w.back)), Plane(Vector3.DOWN, Vector3(0, w.floor, 0))]
	for side: float in [-1.0, 1.0]:
		var along := Vector3(side * (w.wide_back - w.wide_front), 0, w.back - w.front)
		out.append(Plane(Vector3(side * along.z, 0, -side * along.x).normalized(), Vector3(side * w.wide_front, 0, w.front)))
	return out


## The cockpit under the glass: a well cut into the hull with a floor, walls,
## seat, instruments and controls. Its colours stay the same on every skin.
static func _add_seat(k: MeshKit, stats: ShipStats) -> void:
	var id := stats.id
	var w := _well(stats)
	var lining := Color(0.50, 0.56, 0.65)
	var trim := Color(0.62, 0.68, 0.76)
	var deep := Color(0.38, 0.43, 0.52)
	var soft := Color(0.36, 0.40, 0.48)
	var glow := Color(0.55, 0.90, 1.0)
	var amber := Color(1.0, 0.62, 0.20)
	var X := Transform3D.IDENTITY
	var z := stats.eye.z
	var ground: float = w.floor
	var hips := seat_head(stats).y - PilotFigure.HEAD
	var half := func(at: float) -> float: return remap(at, w.front, w.back, w.wide_front, w.wide_back)
	var sill := func(at: float) -> float: return decking(id, at) + 0.05
	# Decks in front of and behind the well
	var rings: Array = CANOPY[id]
	for span: Array in [[rings[0][0], w.front], [w.back, rings[3][0]]]:
		var from: float = span[0]
		var to: float = span[1]
		for n in 3:
			var a := lerpf(from, to, n / 3.0)
			var b := lerpf(from, to, (n + 1) / 3.0)
			var wa := canopy_size(id, a).x * 0.46
			var wb := canopy_size(id, b).x * 0.46
			k.slab(_quad(Vector3(-wa, decking(id, a) + 0.02, a), Vector3(wa, decking(id, a) + 0.02, a), Vector3(wb, decking(id, b) + 0.02, b), Vector3(-wb, decking(id, b) + 0.02, b)),
				Vector3.UP, 0.06, deep if n % 2 else lining)
	# Floor and end walls
	k.slab(_quad(Vector3(-w.wide_front, ground, w.front), Vector3(w.wide_front, ground, w.front), Vector3(w.wide_back, ground, w.back), Vector3(-w.wide_back, ground, w.back)), Vector3.UP, 0.04, deep)
	for n in 4: # treads
		k.box(X.translated(Vector3(0, ground + 0.025, z - 0.42 - n * 0.16)), Vector3(0.42, 0.02, 0.05), trim)
	for wall: Array in [[w.front, w.wide_front, -1.0], [w.back, w.wide_back, 1.0]]:
		var high: float = sill.call(wall[0])
		k.box(X.translated(Vector3(0, (ground + high) * 0.5, wall[0] + wall[2] * 0.03)), Vector3(wall[1] * 2.0 + 0.1, high - ground, 0.06), lining)
	k.mirror = true
	# Lockers and lights on the wall behind the seat
	var behind: float = sill.call(w.back)
	var room: float = w.wide_back - 0.30
	if room > 0.12:
		for n in 2:
			var tall: float = (behind - ground) * 0.36
			k.box(X.translated(Vector3(0.28 + room * 0.5, ground + (behind - ground) * (0.27 + n * 0.42), w.back - 0.02)), Vector3(room * 0.8, tall, 0.05), trim.lerp(lining, n * 0.6))
			k.box(X.translated(Vector3(0.28 + room * 0.5, ground + (behind - ground) * (0.27 + n * 0.42) + tall * 0.32, w.back - 0.05)), Vector3(room * 0.45, 0.03, 0.02), amber if n else soft, n == 1)
	k.beam(Vector3(0.02, behind - 0.05, w.back - 0.03), Vector3(w.wide_back - 0.05, behind - 0.05, w.back - 0.03), 0.022, glow, true)
	# Side walls in panels, with a light along the top and the bottom
	for n in 4:
		var a := lerpf(w.front, w.back, n / 4.0)
		var b := lerpf(w.front, w.back, (n + 1) / 4.0)
		var out := Vector3(0.03, 0, 0)
		k.slab(_quad(Vector3(half.call(a), ground, a) + out, Vector3(half.call(b), ground, b) + out, Vector3(half.call(b), sill.call(b), b) + out, Vector3(half.call(a), sill.call(a), a) + out),
			Vector3.RIGHT, 0.06, lining if n % 2 else lining.lerp(deep, 0.45))
		k.beam(Vector3(half.call(a) - 0.01, sill.call(a) - 0.07, a + 0.03), Vector3(half.call(b) - 0.01, sill.call(b) - 0.07, b - 0.03), 0.022, glow, true)
		k.beam(Vector3(half.call(a) - 0.015, ground + 0.05, a + 0.03), Vector3(half.call(b) - 0.015, ground + 0.05, b - 0.03), 0.018, amber, true)
		if n > 0:
			k.beam(Vector3(half.call(a) - 0.01, ground, a), Vector3(half.call(a) - 0.01, sill.call(a), a), 0.04, trim)
	# A padded rim round the opening
	k.beam(Vector3(w.wide_front + 0.03, sill.call(w.front) + 0.01, w.front), Vector3(w.wide_back + 0.03, sill.call(w.back) + 0.01, w.back), 0.09, trim)
	# Consoles on both sides, reaching in to the seat, with switches, and pedals
	var shelf := hips + 0.12
	var inner := 0.34
	for n in 3:
		var a := z - 0.68 + n * 0.29
		var b := a + 0.27
		var edge_a := minf(inner, half.call(a) - 0.13)
		var edge_b := minf(inner, half.call(b) - 0.13)
		k.slab(_quad(Vector3(edge_a, shelf, a), Vector3(half.call(a), shelf, a), Vector3(half.call(b), shelf, b), Vector3(edge_b, shelf, b)), Vector3.UP, 0.10, soft if n % 2 else trim.lerp(deep, 0.5))
		var spare: float = half.call(a) - edge_a
		if spare > 0.3: # room for a screen
			k.box(X.translated(Vector3(edge_a + spare * 0.62, shelf + 0.055, a + 0.135)), Vector3(spare * 0.5, 0.015, 0.17), Color(0.35, 0.95, 0.75) if n % 2 else glow, true)
		for i in 3:
			k.box(X.translated(Vector3(edge_a + 0.045 + 0.04 * (i % 2), shelf + 0.055, a + 0.06 + i * 0.07)), Vector3(0.022, 0.02, 0.03), [glow, amber, Color(0.5, 1.0, 0.6)][(i + n) % 3], true)
	k.box(Transform3D(Basis(Vector3.RIGHT, 0.7), Vector3(0.12, ground + 0.13, w.front + 0.16)), Vector3(0.12, 0.03, 0.20), trim)
	# Seat: side bolsters
	k.box(X.translated(Vector3(0.20, hips - 0.12, z - 0.10)), Vector3(0.07, 0.15, 0.46), soft)
	k.box(Transform3D(Basis(Vector3.RIGHT, 0.14), Vector3(0.21, hips + 0.22, z + 0.31)), Vector3(0.08, 0.56, 0.13), soft)
	k.box(Transform3D(Basis(Vector3.RIGHT, 0.14), Vector3(0.10, hips + 0.30, z + 0.235)), Vector3(0.05, 0.42, 0.02), ORANGE) # harness
	# Screens either side of the middle one
	var face := Basis(Vector3.RIGHT, -0.3)
	var top: float = sill.call(w.front) + 0.10
	var panel_z: float = w.front + 0.10
	var wide: float = w.wide_front * 2.0
	k.box(Transform3D(face, Vector3(wide * 0.34, top - 0.14, panel_z + 0.085)), Vector3(wide * 0.22, 0.13, 0.015), Color(0.35, 0.95, 0.75), true)
	for i in 3:
		k.box(Transform3D(face, Vector3(0.04 + i * wide * 0.13, top - 0.25, panel_z + 0.115)), Vector3(0.03, 0.02, 0.015), amber if i % 2 else glow, true)
	k.mirror = false
	k.box(X.translated(Vector3(0, hips - 0.15, z - 0.12)), Vector3(0.34, 0.12, 0.50), soft)
	k.box(X.translated(Vector3(0, hips - 0.085, z - 0.13)), Vector3(0.28, 0.03, 0.44), ORANGE)
	k.box(X.translated(Vector3(0, (ground + hips - 0.2) * 0.5, z - 0.08)), Vector3(0.26, hips - 0.2 - ground, 0.36), trim)
	k.box(Transform3D(Basis(Vector3.RIGHT, 0.14), Vector3(0, hips + 0.24, z + 0.33)), Vector3(0.38, 0.62, 0.10), soft)
	k.box(Transform3D(Basis(Vector3.RIGHT, 0.14), Vector3(0, hips + 0.68, z + 0.37)), Vector3(0.26, 0.18, 0.12), ORANGE)
	# Instrument panel under a hood
	k.box(Transform3D(face, Vector3(0, top - 0.18, panel_z + 0.03)), Vector3(wide * 0.96, 0.30, 0.10), deep)
	k.box(Transform3D(Basis(Vector3.RIGHT, 0.12), Vector3(0, top + 0.0, panel_z + 0.03)), Vector3(wide * 0.98, 0.035, 0.26), soft)
	k.box(Transform3D(Basis(Vector3.RIGHT, 0.12), Vector3(0, top + 0.004, panel_z + 0.163)), Vector3(wide * 0.98, 0.02, 0.012), ORANGE)
	k.box(Transform3D(face, Vector3(0, top - 0.14, panel_z + 0.085)), Vector3(wide * 0.36, 0.15, 0.015), glow, true)
	# Stick on the right, throttle on the left, where the hands rest
	k.beam(Vector3(0.26, shelf, z - 0.36), Vector3(0.24, hips + 0.25, z - 0.37), 0.035, trim)
	k.box(X.translated(Vector3(0.24, hips + 0.26, z - 0.37)), Vector3(0.05, 0.10, 0.05), soft)
	k.box(X.translated(Vector3(0.24, hips + 0.32, z - 0.37)), Vector3(0.03, 0.02, 0.03), Color(1.0, 0.25, 0.2), true)
	k.beam(Vector3(-0.27, shelf, z - 0.30), Vector3(-0.25, hips + 0.22, z - 0.37), 0.035, trim)
	k.box(X.translated(Vector3(-0.24, hips + 0.23, z - 0.37)), Vector3(0.10, 0.05, 0.06), ORANGE)


static func _build_skua(k: MeshKit, open := false) -> ArrayMesh:
	var accent := ORANGE
	var R := MeshKit.ring
	# Spine
	k.loft([R.call(-9.0, 0, -0.15, 0.25, 0.2), R.call(-7.2, 0, -0.1, 0.9, 0.6), R.call(-4.6, 0, 0, 1.6, 1.15)], HULL)
	k.loft([R.call(-4.6, 0, 0, 1.6, 1.15), R.call(-4.2, 0, 0, 1.75, 1.25)], accent)
	k.loft([R.call(-4.2, 0, 0, 1.75, 1.25), R.call(-0.5, 0, 0.05, 2.1, 1.6), R.call(3.0, 0, 0.1, 2.0, 1.5), R.call(6.0, 0, 0.15, 1.1, 0.8)], HULL)
	k.silent = open
	_add_glass(k, "skua")
	k.silent = false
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
static func _build_kestrel(k: MeshKit, open := false) -> ArrayMesh:
	var accent := ORANGE
	var R := MeshKit.ring
	k.loft([R.call(-10.4, 0, -0.35, 0.5, 0.35), R.call(-8.2, 0, -0.25, 1.6, 0.95), R.call(-5.4, 0, -0.1, 2.5, 1.7)], HULL)
	k.loft([R.call(-8.25, 0, -0.25, 1.66, 1.0), R.call(-7.7, 0, -0.22, 1.86, 1.16)], accent)
	k.loft([R.call(-5.4, 0, -0.1, 2.5, 1.7), R.call(-1.0, 0, 0.1, 3.2, 2.3), R.call(4.0, 0, 0.3, 3.0, 2.5), R.call(7.0, 0, 0.3, 2.3, 2.1)], HULL)
	k.loft([R.call(7.0, 0, 0.3, 2.1, 1.9), R.call(8.0, 0, 0.3, 2.4, 2.2)], DARK)
	k.loft([R.call(8.01, 0, 0.3, 1.8, 1.6), R.call(8.05, 0, 0.3, 1.8, 1.6)], FIRE, true, true, true)
	k.silent = open
	_add_glass(k, "kestrel")
	k.silent = false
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
static func _build_condor(k: MeshKit, open := false) -> ArrayMesh:
	var accent := ORANGE
	var R := MeshKit.ring
	k.loft([R.call(-12.4, 0, -0.5, 1.8, 0.9), R.call(-10.4, 0, -0.3, 3.4, 2.1), R.call(-6.0, 0, 0, 4.6, 3.4)], HULL)
	k.loft([R.call(-10.45, 0, -0.3, 3.46, 2.16), R.call(-9.6, 0, -0.25, 3.72, 2.4)], accent)
	k.loft([R.call(-6.0, 0, 0, 4.6, 3.4), R.call(1.0, 0, 0.1, 5.4, 4.0), R.call(7.5, 0, 0.1, 4.6, 3.6), R.call(9.4, 0, 0.1, 3.0, 2.4)], HULL)
	k.silent = open
	_add_glass(k, "condor")
	k.silent = false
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
	var panel := Color(0.42, 0.47, 0.56)
	var screen := Color(0.04, 0.17, 0.24)
	var glow := Color(0.40, 0.72, 0.82)
	var amber := Color(0.85, 0.50, 0.16)
	k.box(X.translated(Vector3(0, -0.52, -1.06)), Vector3(0.86, 0.035, 0.22), panel)
	k.box(X.translated(Vector3(0, -0.498, -1.15)), Vector3(0.86, 0.01, 0.016), accent)
	# The front wall goes down to a floor, which shows at a wide field of view
	k.box(X.translated(Vector3(0, -0.98, -1.02)), Vector3(2.0, 0.90, 0.08), Color(0.31, 0.36, 0.44))
	k.box(X.translated(Vector3(0, -1.45, -0.1)), Vector3(2.2, 0.06, 2.0), Color(0.30, 0.34, 0.42))
	for n in 4: # treads
		k.box(X.translated(Vector3(0, -1.41, -0.78 + n * 0.16)), Vector3(0.7, 0.02, 0.05), panel)
	k.box(X.translated(Vector3(0, -0.655, -0.977)), Vector3(0.42, 0.20, 0.01), screen, true) # behind the radar
	k.mirror = true
	k.box(X.translated(Vector3(0.325, -0.625, -0.977)), Vector3(0.17, 0.12, 0.01), screen, true)
	for n in 4: # a small readout
		k.box(X.translated(Vector3(0.27 + 0.035 * n, -0.668 + 0.012 * (n % 3 + 1), -0.970)), Vector3(0.018, 0.024 * (n % 3 + 1), 0.004), glow, true)
	for n in 4:
		k.box(X.translated(Vector3(0.265 + 0.04 * n, -0.712, -0.970)), Vector3(0.020, 0.014, 0.012), amber if n == 1 else glow, true)
	k.beam(Vector3(0.83, -0.60, -0.95), Vector3(0.83, -0.60, 0.4), 0.014, glow, true)
	k.box(X.translated(Vector3(1.02, -1.05, -0.1)), Vector3(0.06, 0.80, 2.0), Color(0.34, 0.39, 0.48)) # side wall
	k.beam(Vector3(0.98, -1.36, -0.96), Vector3(0.98, -1.36, 0.6), 0.02, amber, true)
	k.box(Transform3D(Basis(Vector3.RIGHT, 0.7), Vector3(0.24, -1.26, -0.86)), Vector3(0.18, 0.03, 0.24), panel) # pedal
	k.box(Transform3D(Basis(Vector3.RIGHT, 0.7), Vector3(0.24, -1.245, -0.85)), Vector3(0.12, 0.03, 0.16), DARK)
	k.box(Transform3D(Basis(Vector3.UP, -0.3), Vector3(0.62, -0.55, -0.96)), Vector3(0.46, 0.035, 0.24), panel)
	k.box(Transform3D(Basis(Vector3.UP, -0.3) * Basis(Vector3.RIGHT, -0.25), Vector3(0.62, -0.68, -0.90)), Vector3(0.3, 0.13, 0.01), screen, true)
	k.box(X.translated(Vector3(0.92, -0.64, -0.2)), Vector3(0.22, 0.16, 1.7), SHADE)
	k.box(X.translated(Vector3(0.86, -0.55, -0.3)), Vector3(0.04, 0.02, 1.2), accent)
	k.mirror = false
	k.loft([MeshKit.ring(-6.4, 0, -1.8, 0.25, 0.2), MeshKit.ring(-4.6, 0, -1.65, 0.85, 0.5), MeshKit.ring(-1.6, 0, -1.35, 1.3, 0.7)], HULL)
	return k.commit()


## The canopy's frame as the pilot sees it, with the hinge at zero.
static func _build_frame(k: MeshKit) -> ArrayMesh:
	var hinge := Vector3(0, 0, FRAME_HINGE)
	var corner := Vector3(0.52, 0.78, -0.62) - hinge
	k.mirror = true
	k.beam(Vector3(0.88, -0.58, -1.05) - hinge, corner, 0.04, SHADE)
	k.beam(corner, Vector3(0.46, 0.82, 0.5) - hinge, 0.04, SHADE)
	k.mirror = false
	k.beam(corner + Vector3(0.02, 0, 0), Vector3(-0.54, 0.78, -0.62) - hinge, 0.04, SHADE)
	return k.commit()
