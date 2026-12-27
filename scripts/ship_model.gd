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

const MOST_MESHES := 90 ## kept for later; every skin and number makes more

static var _meshes := {}

var hull := MeshInstance3D.new()
var cockpit := Node3D.new() ## what only the pilot sees; the rest of the cockpit is in the hull
var inside := false ## seen from the seat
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
var _seat: MeshInstance3D ## the cockpit in the hull, while it can be seen
var _frame := Node3D.new() ## the canopy seen from the seat: two side bars and one overhead
var _frame_fit := Vector2.ZERO
var _skin := {}
var _plumes := {} ## local thrust direction -> material
var _levels := {}


func _init(stats: ShipStats, loadout: Array[String], skin := {}, with_cockpit := false) -> void:
	_stats = stats
	add_child(_outside)
	if skin.is_empty():
		skin = Skins.BY_SHIP[stats.id][0]
	_skin = skin
	Skins.polish(_material, skin)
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
		cockpit.position = stats.eye
		cockpit.visible = false
		add_child(cockpit)
		var bar := _cached("frame %s %s" % [stats.id, skin.id], func() -> ArrayMesh:
			var kit := MeshKit.new()
			Skins.dress(kit, skin)
			return _build_bar(kit))
		for n in 3:
			var part := MeshInstance3D.new()
			part.mesh = bar
			part.material_override = _material
			part.layers = 2 # out of the cockpit light's reach
			_frame.add_child(part)
		_frame.position.z = FRAME_HINGE
		cockpit.add_child(_frame)
		fit_frame(75.0, 16.0 / 9.0)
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


## From the seat the ship is the same one as from outside, with its cockpit open
## to view, less the glass and what would only get in the way.
func set_cockpit_view(seated: bool) -> void:
	inside = seated
	cockpit.visible = seated
	if seated:
		_open_hull()
	elif _canopy == null:
		_close_hull()
	for part: Node3D in _outside.get_children():
		if part != hull and part != _guns and part != _seat and part != _bubble:
			part.visible = not seated
	_bubble.layers = 0 if seated else 1


## Runs the frame's side bars dead straight from the hull beside the dashboard to
## the top corners of the screen, for a view this many degrees high and this wide
## for its height. The bar that joins them overhead stays out of view.
func fit_frame(lens: float, shape: float) -> void:
	if _frame_fit.is_equal_approx(Vector2(lens, shape)):
		return
	_frame_fit = Vector2(lens, shape)
	const PAST := 1.3 # how far beyond the corner they go on
	var foot := frame_foot(_stats)
	var up := tan(deg_to_rad(lens * 0.5))
	var corner := Vector3(up * shape, up, -1.0) * 0.6
	var end := foot.lerp(corner, PAST)
	_lay_bar(_frame.get_child(0), foot, end)
	_lay_bar(_frame.get_child(1), foot * Vector3(-1, 1, 1), end * Vector3(-1, 1, 1))
	_lay_bar(_frame.get_child(2), end, end * Vector3(-1, 1, 1))


## Where the right side bar grows out of the hull, from the pilot's eye.
static func frame_foot(stats: ShipStats) -> Vector3:
	const AHEAD := 1.05
	var z := stats.eye.z - AHEAD
	return Vector3(canopy_size(stats.id, z).x * 0.5, decking(stats.id, z) - 0.06 - stats.eye.y, -AHEAD)


## Both ends are seen from the eye.
static func _lay_bar(bar: Node3D, from: Vector3, to: Vector3) -> void:
	var along := to - from
	var flat := (-from).slide(along.normalized()).normalized() # faces the pilot
	bar.transform = Transform3D(Basis(along.cross(flat).normalized(), along, flat), from - Vector3(0, 0, FRAME_HINGE))


## Swings the canopy, 0 shut to 1 open, with a seat to see underneath.
func open_canopy(open: float) -> void:
	if _canopy == null:
		_open_hull()
		_canopy = MeshInstance3D.new()
		_canopy.mesh = _cached("canopy %s %s" % [_stats.id, _skin.id], func() -> ArrayMesh:
			var kit := MeshKit.new()
			Skins.dress(kit, _skin)
			return _build_canopy(kit, _stats.id))
		_canopy.material_override = _material
		_canopy.position = canopy_hinge(_stats.id)
		_canopy.visible = not inside
		_outside.add_child(_canopy)
	_canopy.rotation.x = open * CANOPY_SWING
	_frame.rotation.x = open * CANOPY_SWING


func _open_hull() -> void:
	hull.mesh = _hull_mesh(true)
	if _seat == null:
		_seat = MeshInstance3D.new()
		_seat.mesh = _cached("seat %s %s" % [_stats.id, _skin.id], func() -> ArrayMesh:
			var kit := MeshKit.new() # the accent comes from the skin, the rest does not
			var accent: Color = _skin.get("accent", ORANGE)
			kit.painter = func(color: Color, _zone: String) -> Color: return accent if color == ORANGE else color
			_add_seat(kit, _stats)
			return kit.commit())
		_seat.material_override = _material
		_outside.add_child(_seat)
		var glow := OmniLight3D.new()
		glow.position = seat_head(_stats) + Vector3(0, 0.25, -0.45)
		glow.light_color = Color(0.85, 0.95, 1.0)
		glow.light_energy = 1.3
		glow.omni_range = 2.2
		glow.light_cull_mask = 1
		_seat.add_child(glow)


func _close_hull() -> void:
	hull.mesh = _hull_mesh(false)
	if _seat:
		_seat.queue_free()
		_seat = null


## The canopy is shut for good: one solid hull, unless the pilot is looking.
func seal_canopy() -> void:
	_frame.rotation.x = 0.0
	if _canopy:
		_canopy.queue_free()
		_canopy = null
	if not inside:
		_close_hull()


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
		Skins.dress(kit, skin, stats.id)
		if open:
			kit.hole = _well_planes(stats)
		return _build_hull(kit, stats.id, open))


static func _build_hull(kit: MeshKit, id: String, open := false) -> ArrayMesh:
	match id:
		"kestrel": return _build_kestrel(kit, open)
		"condor": return _build_condor(kit, open)
		"stinger": return _build_stinger(kit)
		"mite": return _build_mite(kit)
		"keyling": return _build_keyling(kit)
	return _build_skua(kit, open)


## The convex parts the closed hull is made of, for what can be hit.
static func solid_parts(id: String) -> Array[Piece]:
	var kit := MeshKit.new()
	kit.keep_parts = true
	_build_hull(kit, id)
	return kit.parts


static func solid_gun(id: String) -> Array[Piece]:
	var kit := MeshKit.new()
	kit.keep_parts = true
	build_gun(id, kit)
	return kit.parts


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
		while _meshes.size() >= MOST_MESHES: # the oldest; whoever shows it keeps it
			_meshes.erase(_meshes.keys()[0])
		_meshes[key] = build.call()
	return _meshes[key]


func _add_thrusters() -> void:
	var main_jets: Array = {
		"skua": [[Vector3(2.5, 0, 6.5), 0.55, 7.0], [Vector3(-2.5, 0, 6.5), 0.55, 7.0]],
		"kestrel": [[Vector3(0, 0.3, 8.1), 0.95, 10.0], [Vector3(3.6, -0.2, 7.0), 0.5, 6.0], [Vector3(-3.6, -0.2, 7.0), 0.5, 6.0]],
		"condor": [[Vector3(4.6, 1.3, 9.7), 0.8, 9.0], [Vector3(-4.6, 1.3, 9.7), 0.8, 9.0], [Vector3(4.6, -1.3, 9.7), 0.8, 9.0], [Vector3(-4.6, -1.3, 9.7), 0.8, 9.0]],
		"stinger": [[Vector3(0, 0.1, 5.2), 0.75, 8.0]],
		"mite": [[Vector3(1.0, 0.0, 4.6), 0.35, 5.0], [Vector3(-1.0, 0.0, 4.6), 0.35, 5.0]],
		"keyling": [[Vector3(0, 2.0, 5.5), 0.28, 4.5], [Vector3(0, -1.6, 5.5), 0.28, 4.5]],
	}[_stats.id]
	var jets := []
	for j: Array in main_jets:
		jets.append([j[0], Vector3.BACK, Vector2(j[1], j[2])])
	_add_plumes(Vector3.FORWARD, jets)
	# Small steering jets sit on the ship's outline, whatever its size.
	var body: AABB = _stats.bulk[0]
	var wing: AABB = _stats.bulk[1]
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
static func build_gun(id: String, k := MeshKit.new()) -> ArrayMesh:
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
		"sting", "spit", "shard":
			k.loft([R.call(-0.3, 0, 0, 0.18, 0.18), R.call(0.6, 0, 0, 0.42, 0.42), R.call(1.8, 0, 0.1, 0.3, 0.3)], tint, true, true, true)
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
	var screen := Color(0.04, 0.17, 0.24) # dark, so that the HUD reads well over it
	var X := Transform3D.IDENTITY
	var z := stats.eye.z
	var ground: float = w.floor
	var hips := seat_head(stats).y - PilotFigure.HEAD
	var half := func(at: float) -> float: return remap(at, w.front, w.back, w.wide_front, w.wide_back)
	var sill := func(at: float) -> float: return decking(id, at) + 0.05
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
	# A slim lip on the hull's edge
	k.beam(Vector3(w.wide_front + 0.012, sill.call(w.front) + 0.004, w.front + 0.01), Vector3(w.wide_back + 0.012, sill.call(w.back) + 0.004, w.back), 0.03, trim)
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
			k.box(X.translated(Vector3(edge_a + spare * 0.62, shelf + 0.055, a + 0.135)), Vector3(spare * 0.5, 0.015, 0.17), Color(0.08, 0.36, 0.30) if n % 2 else Color(0.09, 0.33, 0.42), true)
		for i in 3:
			k.box(X.translated(Vector3(edge_a + 0.045 + 0.04 * (i % 2), shelf + 0.055, a + 0.06 + i * 0.07)), Vector3(0.022, 0.02, 0.03), [glow, amber, Color(0.5, 1.0, 0.6)][(i + n) % 3], true)
	k.box(Transform3D(Basis(Vector3.RIGHT, 0.7), Vector3(0.12, ground + 0.13, w.front + 0.16)), Vector3(0.12, 0.03, 0.20), deep.lerp(trim, 0.3))
	# Seat: side bolsters
	k.box(X.translated(Vector3(0.20, hips - 0.12, z - 0.10)), Vector3(0.07, 0.15, 0.46), soft)
	k.box(Transform3D(Basis(Vector3.RIGHT, 0.14), Vector3(0.21, hips + 0.22, z + 0.31)), Vector3(0.08, 0.56, 0.13), soft)
	k.box(Transform3D(Basis(Vector3.RIGHT, 0.14), Vector3(0.10, hips + 0.30, z + 0.235)), Vector3(0.05, 0.42, 0.02), ORANGE) # harness
	# Screens either side of the middle one
	var face := Basis(Vector3.RIGHT, -0.3)
	var top: float = sill.call(w.front) + 0.10
	var panel_z: float = w.front + 0.10
	var wide: float = w.wide_front * 2.0
	k.box(Transform3D(face, Vector3(wide * 0.34, top - 0.14, panel_z + 0.085)), Vector3(wide * 0.22, 0.14, 0.015), screen, true)
	for i in 4: # a small readout
		var tall := 0.026 * (i % 3 + 1)
		k.box(Transform3D(face, Vector3(wide * (0.275 + 0.043 * i), top - 0.14, panel_z + 0.085) + face * Vector3(0, tall * 0.5 - 0.045, 0.012)), Vector3(wide * 0.026, tall, 0.004), Color(0.22, 0.60, 0.48) if i % 2 else Color(0.32, 0.60, 0.70), true)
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
	k.box(Transform3D(face, Vector3(0, top - 0.14, panel_z + 0.085)), Vector3(wide * 0.38, 0.17, 0.012), glow, true) # a bright edge
	k.box(Transform3D(face, Vector3(0, top - 0.14, panel_z + 0.087)), Vector3(wide * 0.36, 0.155, 0.015), screen, true)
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
	k.zone = "body"
	k.loft([R.call(-9.0, 0, -0.15, 0.25, 0.2), R.call(-7.2, 0, -0.1, 0.9, 0.6), R.call(-4.6, 0, 0, 1.6, 1.15)], HULL)
	k.loft([R.call(-4.6, 0, 0, 1.6, 1.15), R.call(-4.2, 0, 0, 1.75, 1.25)], accent)
	k.loft([R.call(-4.2, 0, 0, 1.75, 1.25), R.call(-0.5, 0, 0.05, 2.1, 1.6), R.call(3.0, 0, 0.1, 2.0, 1.5), R.call(6.0, 0, 0.15, 1.1, 0.8)], HULL)
	k.silent = open
	_add_glass(k, "skua")
	k.silent = false
	k.zone = "spine"
	if open:
		_add_surround(k, "skua")
	k.loft([R.call(-0.6, 0, 0.9, 0.9, 0.7), R.call(4.6, 0, 0.7, 0.4, 0.4)], SHADE)
	k.loft([R.call(-5.6, 0, -0.75, 0.35, 0.3), R.call(-1.0, 0, -0.9, 0.7, 0.6)], DARK)
	k.mirror = true
	# Shoulders and engine pods
	k.zone = "trim"
	k.slab(_quad(Vector3(0.7, 0, -1.6), Vector3(2.2, 0, 0.2), Vector3(2.2, 0, 5.0), Vector3(0.7, 0, 4.4)), Vector3.UP, 0.7, SHADE)
	k.zone = "pod"
	k.loft([R.call(-1.0, 2.5, 0, 1.25, 1.2), R.call(-0.7, 2.5, 0, 1.45, 1.4)], DARK)
	k.loft([R.call(-0.7, 2.5, 0, 1.45, 1.4), R.call(2.4, 2.5, 0, 1.6, 1.6), R.call(5.4, 2.5, 0, 1.3, 1.3)], HULL)
	k.loft([R.call(5.4, 2.5, 0, 1.2, 1.2), R.call(6.4, 2.5, 0, 1.35, 1.35)], DARK)
	k.loft([R.call(6.41, 2.5, 0, 1.0, 1.0), R.call(6.45, 2.5, 0, 1.0, 1.0)], FIRE, true, true, true)
	k.loft([R.call(1.2, 2.5, 0, 1.68, 1.68), R.call(1.8, 2.5, 0, 1.7, 1.7)], accent)
	# Forward-swept wings
	k.zone = "wing"
	k.slab(_quad(Vector3(3.1, 0, 0.8), Vector3(6.4, -0.35, -2.4), Vector3(6.4, -0.35, -0.6), Vector3(3.1, 0, 4.4)), Vector3.UP, 0.24, HULL)
	k.slab(_quad(Vector3(6.4, -0.35, -2.4), Vector3(7.0, -0.42, -3.0), Vector3(7.0, -0.42, -0.9), Vector3(6.4, -0.35, -0.6)), Vector3.UP, 0.26, accent)
	# Tail fins
	k.zone = "tail"
	k.slab(_quad(Vector3(2.7, 0.7, 2.6), Vector3(3.7, 2.7, 5.4), Vector3(3.7, 2.7, 6.6), Vector3(2.7, 0.7, 5.4)), Vector3(0.89, -0.45, 0), 0.18, HULL)
	k.slab(_quad(Vector3(3.45, 2.2, 4.75), Vector3(3.75, 2.8, 5.55), Vector3(3.75, 2.8, 6.7), Vector3(3.45, 2.2, 6.35)), Vector3(0.89, -0.45, 0), 0.22, accent)
	k.slab(_quad(Vector3(2.6, -0.7, 3.2), Vector3(3.2, -1.7, 5.2), Vector3(3.2, -1.7, 6.0), Vector3(2.6, -0.7, 5.2)), Vector3(0.86, 0.5, 0), 0.16, SHADE)
	return k.commit()


## Swept delta around one large engine, with drooping wingtips.
static func _build_kestrel(k: MeshKit, open := false) -> ArrayMesh:
	var accent := ORANGE
	var R := MeshKit.ring
	k.zone = "body"
	k.loft([R.call(-10.4, 0, -0.35, 0.5, 0.35), R.call(-8.2, 0, -0.25, 1.6, 0.95), R.call(-5.4, 0, -0.1, 2.5, 1.7)], HULL)
	k.loft([R.call(-8.25, 0, -0.25, 1.66, 1.0), R.call(-7.7, 0, -0.22, 1.86, 1.16)], accent)
	k.loft([R.call(-5.4, 0, -0.1, 2.5, 1.7), R.call(-1.0, 0, 0.1, 3.2, 2.3), R.call(4.0, 0, 0.3, 3.0, 2.5), R.call(7.0, 0, 0.3, 2.3, 2.1)], HULL)
	k.loft([R.call(7.0, 0, 0.3, 2.1, 1.9), R.call(8.0, 0, 0.3, 2.4, 2.2)], DARK)
	k.loft([R.call(8.01, 0, 0.3, 1.8, 1.6), R.call(8.05, 0, 0.3, 1.8, 1.6)], FIRE, true, true, true)
	k.silent = open
	_add_glass(k, "kestrel")
	k.silent = false
	k.zone = "spine"
	if open:
		_add_surround(k, "kestrel")
	k.loft([R.call(-1.2, 0, 1.3, 1.4, 1.0), R.call(5.8, 0, 1.4, 0.5, 0.5)], SHADE)
	k.zone = "trim"
	k.loft([R.call(-8.6, 0, -1.2, 0.9, 0.5), R.call(-4.0, 0, -1.3, 1.5, 0.9)], SHADE) # chin mount
	# One tall fin
	k.zone = "tail"
	k.slab(_quad(Vector3(0, 1.3, 2.6), Vector3(0, 3.7, 6.2), Vector3(0, 3.7, 7.8), Vector3(0, 1.3, 6.8)), Vector3.RIGHT, 0.24, HULL)
	k.slab(_quad(Vector3(0, 3.1, 5.3), Vector3(0, 3.75, 6.25), Vector3(0, 3.75, 7.9), Vector3(0, 3.1, 7.55)), Vector3.RIGHT, 0.29, accent)
	k.mirror = true
	# Cheek intakes, then the wing in two bends
	k.zone = "trim"
	k.loft([R.call(-3.6, 2.1, -0.2, 1.1, 1.3), R.call(-3.2, 2.15, -0.2, 1.3, 1.5)], DARK)
	k.loft([R.call(-3.2, 2.15, -0.2, 1.3, 1.5), R.call(2.0, 2.5, -0.1, 1.6, 1.5), R.call(6.0, 3.6, -0.2, 1.1, 1.1)], SHADE)
	k.loft([R.call(6.0, 3.6, -0.2, 1.0, 1.0), R.call(6.9, 3.6, -0.2, 1.2, 1.2)], DARK)
	k.loft([R.call(6.91, 3.6, -0.2, 0.9, 0.9), R.call(6.95, 3.6, -0.2, 0.9, 0.9)], FIRE, true, true, true)
	k.zone = "wing"
	k.slab(_quad(Vector3(2.4, 0.1, -3.0), Vector3(6.6, 0.45, 1.4), Vector3(6.6, 0.45, 5.4), Vector3(2.4, 0.1, 6.0)), Vector3.UP, 0.36, HULL)
	k.slab(_quad(Vector3(6.6, 0.45, 1.4), Vector3(9.2, -1.0, 4.2), Vector3(9.2, -1.0, 6.4), Vector3(6.6, 0.45, 5.4)), Vector3(0.48, 0.87, 0), 0.26, HULL)
	k.slab(_quad(Vector3(8.5, -0.6, 3.45), Vector3(9.4, -1.1, 4.4), Vector3(9.4, -1.1, 6.5), Vector3(8.5, -0.6, 6.1)), Vector3(0.48, 0.87, 0), 0.32, accent)
	k.zone = "strip"
	k.slab(_quad(Vector3(3.4, 0.33, -1.6), Vector3(4.2, 0.4, -0.8), Vector3(4.2, 0.4, 5.6), Vector3(3.4, 0.33, 5.8)), Vector3.UP, 0.36, accent)
	k.zone = "trim"
	k.loft([R.call(-2.0, 6.6, -0.6, 0.7, 0.8), R.call(3.2, 6.6, -0.1, 0.6, 0.7)], SHADE) # wing gun pylons
	return k.commit()


## A broad armoured slab between two pairs of stacked engines.
static func _build_condor(k: MeshKit, open := false) -> ArrayMesh:
	var accent := ORANGE
	var R := MeshKit.ring
	k.zone = "body"
	k.loft([R.call(-12.4, 0, -0.5, 1.8, 0.9), R.call(-10.4, 0, -0.3, 3.4, 2.1), R.call(-6.0, 0, 0, 4.6, 3.4)], HULL)
	k.loft([R.call(-10.45, 0, -0.3, 3.46, 2.16), R.call(-9.6, 0, -0.25, 3.72, 2.4)], accent)
	k.loft([R.call(-6.0, 0, 0, 4.6, 3.4), R.call(1.0, 0, 0.1, 5.4, 4.0), R.call(7.5, 0, 0.1, 4.6, 3.6), R.call(9.4, 0, 0.1, 3.0, 2.4)], HULL)
	k.silent = open
	_add_glass(k, "condor")
	k.silent = false
	k.zone = "spine"
	if open:
		_add_surround(k, "condor")
	k.loft([R.call(-4.0, 0, 2.0, 2.4, 1.6), R.call(3.0, 0, 2.2, 2.2, 1.4), R.call(8.0, 0, 1.8, 1.0, 0.8)], SHADE)
	k.loft([R.call(-9.0, 0, -1.6, 1.6, 0.8), R.call(4.0, 0, -2.0, 2.6, 1.0)], DARK)
	k.zone = "body"
	k.loft([R.call(-1.4, 0, 0.1, 5.42, 3.98), R.call(-0.4, 0, 0.1, 5.5, 4.08)], accent)
	k.mirror = true
	# Engine stacks
	for y: float in [1.3, -1.3]:
		k.zone = "pod"
		k.loft([R.call(1.0, 4.6, y, 1.7, 1.7), R.call(1.6, 4.6, y, 2.0, 2.0)], DARK)
		k.loft([R.call(1.6, 4.6, y, 2.0, 2.0), R.call(5.4, 4.6, y, 2.3, 2.3), R.call(8.6, 4.6, y, 1.9, 1.9)], HULL)
		k.loft([R.call(3.6, 4.6, y, 2.36, 2.36), R.call(4.4, 4.6, y, 2.4, 2.4)], accent)
		k.loft([R.call(8.6, 4.6, y, 1.75, 1.75), R.call(9.6, 4.6, y, 2.0, 2.0)], DARK)
		k.loft([R.call(9.61, 4.6, y, 1.5, 1.5), R.call(9.65, 4.6, y, 1.5, 1.5)], FIRE, true, true, true)
	# Straight thick wings with a gun on each half
	k.zone = "wing"
	k.slab(_quad(Vector3(2.4, 0, -4.4), Vector3(9.8, -0.1, -1.6), Vector3(9.8, -0.1, 4.6), Vector3(2.4, 0, 6.6)), Vector3.UP, 0.7, HULL)
	k.slab(_quad(Vector3(9.8, -0.1, -1.6), Vector3(11.4, -0.5, 0.2), Vector3(11.4, -0.5, 4.4), Vector3(9.8, -0.1, 4.6)), Vector3.UP, 0.55, accent)
	k.zone = "strip"
	k.slab(_quad(Vector3(6.9, 0.03, -2.4), Vector3(8.5, 0.0, -1.8), Vector3(8.5, 0.0, 4.8), Vector3(6.9, 0.03, 5.2)), Vector3.UP, 0.78, SHADE)
	k.zone = "trim"
	k.loft([R.call(-2.4, 6.2, -1.1, 1.0, 1.1), R.call(3.4, 6.2, -0.6, 0.9, 0.9)], SHADE)
	k.loft([R.call(-1.8, 9.4, -0.6, 0.9, 0.9), R.call(3.4, 9.4, -0.4, 0.8, 0.8)], SHADE)
	# Twin stub fins
	k.zone = "tail"
	k.slab(_quad(Vector3(4.6, 2.3, 4.0), Vector3(5.6, 4.3, 7.4), Vector3(5.6, 4.3, 9.2), Vector3(4.6, 2.3, 8.2)), Vector3(0.89, -0.45, 0), 0.3, HULL)
	k.slab(_quad(Vector3(5.3, 3.7, 6.4), Vector3(5.65, 4.4, 7.5), Vector3(5.65, 4.4, 9.3), Vector3(5.3, 3.7, 8.9)), Vector3(0.89, -0.45, 0), 0.36, accent)
	return k.commit()


## What the alien carrier launches: a beetle's body with one eye, between two claws that
## reach forward.
static func _build_stinger(k: MeshKit) -> ArrayMesh:
	var R := MeshKit.ring
	k.zone = "body"
	k.loft([R.call(-4.6, 0, -0.1, 0.9, 0.8), R.call(-3.4, 0, 0.05, 2.0, 1.7), R.call(-0.6, 0, 0.2, 2.7, 2.3)], HULL)
	k.loft([R.call(-0.6, 0, 0.2, 2.7, 2.3), R.call(2.2, 0, 0.2, 2.2, 1.9), R.call(4.6, 0, 0.1, 1.2, 1.2)], SHADE)
	k.loft([R.call(4.5, 0, 0.1, 1.3, 1.3), R.call(5.1, 0, 0.1, 1.5, 1.5)], DARK)
	k.loft([R.call(5.11, 0, 0.1, 1.1, 1.1), R.call(5.16, 0, 0.1, 1.1, 1.1)], FIRE, true, true, true)
	k.loft([R.call(-4.9, 0, 0.0, 0.5, 0.45), R.call(-4.5, 0, 0.0, 0.95, 0.85), R.call(-3.9, 0, 0.1, 0.9, 1.0)], FIRE, true, true, true) # the eye
	k.zone = "spine"
	for n in 3:
		k.loft([R.call(-1.8 + n * 1.7, 0, 1.15 - n * 0.12, 0.5, 0.5), R.call(-0.3 + n * 1.8, 0, 2.2 - n * 0.3, 0.12, 0.12)], ORANGE)
	k.mirror = true
	k.zone = "wing"
	k.slab(_quad(Vector3(1.0, 0.1, -1.6), Vector3(4.4, 1.0, -0.6), Vector3(4.2, 1.0, 1.9), Vector3(1.0, 0.1, 2.6)), Vector3(-0.25, 0.97, 0), 0.5, HULL)
	k.slab(_quad(Vector3(4.4, 1.0, -0.6), Vector3(6.2, 0.2, -3.0), Vector3(6.4, 0.2, -0.4), Vector3(4.2, 1.0, 1.9)), Vector3(0.4, 0.9, 0), 0.46, SHADE)
	k.slab(_quad(Vector3(6.2, 0.2, -3.0), Vector3(4.7, -0.35, -6.4), Vector3(5.1, -0.35, -5.4), Vector3(6.4, 0.2, -0.4)), Vector3(0.35, 0.93, 0), 0.4, HULL)
	k.beam(Vector3(1.6, 0.52, -0.9), Vector3(4.2, 1.24, -0.2), 0.16, FIRE, true)
	k.beam(Vector3(6.32, 0.46, -2.4), Vector3(5.0, -0.1, -5.4), 0.16, FIRE, true)
	k.zone = "tail"
	k.slab(_quad(Vector3(0.7, -0.4, 1.6), Vector3(2.6, -1.7, 4.8), Vector3(2.5, -1.7, 5.5), Vector3(0.7, -0.4, 3.6)), Vector3(0.55, 0.83, 0), 0.24, ORANGE)
	return k.commit()


## A parasite of the Leviathan: a louse as big as a ship, with a round mouth, plates over its
## back and six hooked legs.
static func _build_mite(k: MeshKit) -> ArrayMesh:
	var R := MeshKit.ring
	k.zone = "body"
	k.loft([R.call(-3.9, 0, -0.1, 1.6, 1.3), R.call(-2.4, 0, 0.1, 3.2, 1.9), R.call(-0.4, 0, 0.25, 4.0, 2.3)], HULL)
	k.loft([R.call(-0.5, 0, 0.3, 4.3, 2.5), R.call(1.2, 0, 0.35, 4.1, 2.4)], SHADE)
	k.loft([R.call(1.1, 0, 0.25, 3.7, 2.1), R.call(2.8, 0, 0.2, 2.8, 1.6)], HULL)
	k.loft([R.call(2.7, 0, 0.1, 2.4, 1.3), R.call(4.6, 0, 0.0, 1.0, 0.6)], SHADE)
	k.loft([R.call(-4.5, 0, -0.1, 0.8, 0.7), R.call(-3.85, 0, -0.1, 1.3, 1.1)], FIRE, true, true, true) # its mouth
	k.mirror = true
	k.zone = "spine"
	k.loft([R.call(-3.4, 1.05, 0.75, 0.42, 0.36), R.call(-2.7, 1.2, 0.85, 0.5, 0.4)], FIRE, true, true, true)
	k.slab(_quad(Vector3(0.45, -0.3, -3.9), Vector3(0.95, -0.4, -5.6), Vector3(1.15, -0.4, -5.3), Vector3(1.0, -0.3, -3.6)), Vector3.UP, 0.4, ORANGE) # jaws
	k.zone = "wing"
	for n in 3:
		var z := -1.7 + n * 1.75
		k.slab(_quad(Vector3(1.6, 0.0, z - 0.45), Vector3(4.0, 1.1, z - 0.75 + n * 0.3), Vector3(4.1, 1.1, z - 0.2 + n * 0.3), Vector3(1.6, 0.0, z + 0.45)), Vector3(-0.4, 0.9, 0), 0.4, SHADE)
		k.slab(_quad(Vector3(3.9, 1.15, z - 0.75 + n * 0.3), Vector3(5.5, -1.0, z - 1.4 + n * 0.9), Vector3(5.6, -1.0, z - 1.1 + n * 0.9), Vector3(4.15, 1.15, z - 0.2 + n * 0.3)), Vector3(0.8, 0.6, 0), 0.34, ORANGE)
	return k.commit()


## A living house key, flying blade first: a round bow with a face on both sides, whose eyes
## bulge so far that they are also seen from ahead, and too many legs. The two faces differ.
static func _build_keyling(k: MeshKit) -> ArrayMesh:
	const MID := Vector2(2.65, 0.2) # of the bow: z, y
	k.zone = "body"
	# The bow, with the hole it hangs from at the back
	var rim := PackedVector2Array()
	for i in 14:
		rim.append(MID + Vector2.from_angle(TAU * (i + 0.5) / 14) * 3.2)
	var plate := func(z0: float, z1: float, y0: float, y1: float) -> void:
		var cut := rim
		for q: Array in [[Vector2(z0, -9), Vector2(z1, 9)]]:
			cut = Geometry2D.intersect_polygons(cut, PackedVector2Array([Vector2(q[0].x, y0), Vector2(q[1].x, y0), Vector2(q[1].x, y1), Vector2(q[0].x, y1)]))[0]
		_extrude(k, cut, 0.62, 0.8, HULL)
	plate.call(-9.0, 4.55, -9.0, 9.0)
	plate.call(4.55, 9.0, 0.75, 9.0)
	plate.call(4.55, 9.0, -9.0, -0.35)
	plate.call(5.35, 9.0, -0.35, 0.75)
	var disc := func(at: Vector2, r: float, half: float, sides: int, color: Color) -> void:
		var round := PackedVector2Array()
		for i in sides:
			round.append(at + Vector2.from_angle(TAU * (i + 0.5) / sides) * r)
		_extrude(k, round, half, half, color)
	disc.call(Vector2(2.2, 0.2), 2.52, 0.86, 14, KeyArt.GROOVE)
	disc.call(Vector2(2.2, 0.2), 2.3, 1.0, 14, HULL)
	# The shaft, its grooves and what is cut into it
	k.zone = "wing"
	_extrude(k, PackedVector2Array([Vector2(-1.3, -0.95), Vector2(-0.2, -1.25), Vector2(-0.2, 1.85), Vector2(-1.3, 1.5)]), 0.72, 0.72, SHADE)
	_extrude(k, PackedVector2Array([Vector2(-1.2, -0.1), Vector2(-1.2, 1.1), Vector2(-5.1, 1.1), Vector2(-6.1, 0.55), Vector2(-5.5, -0.1)]), 0.4, 0.4, ORANGE)
	_extrude(k, PackedVector2Array([Vector2(-1.25, 0.42), Vector2(-1.25, 0.66), Vector2(-5.3, 0.66), Vector2(-5.3, 0.42)]), 0.43, 0.43, KeyArt.GROOVE)
	for t: Array in [[-5.05, 1.0], [-4.1, 0.6], [-3.1, 1.3], [-2.05, 0.85]]:
		_extrude(k, PackedVector2Array([Vector2(t[0] - 0.5, -0.08), Vector2(t[0] + 0.55, -0.08), Vector2(t[0] + 0.12, -0.08 - t[1]), Vector2(t[0] - 0.22, -0.08 - t[1])]), 0.36, 0.3, ORANGE)
	# Two faces, each with one big eye and one small, but not the same one ahead
	k.zone = "face"
	for e: Array in [[1.0, 0.95, 1.2, 1.05], [1.0, 1.1, 3.35, 0.62], [-1.0, 1.05, 0.95, 0.66], [-1.0, 0.9, 2.85, 1.08]]:
		_add_eye(k, Vector3(e[0], e[1], e[2]), e[3])
	k.slab(_quad(Vector3(1.05, 2.5, 0.2), Vector3(1.05, 1.62, -0.3), Vector3(1.95, 1.5, -0.1), Vector3(1.75, 2.35, 2.1)), Vector3(0.3, 0.9, 0.2), 0.3, SHADE) # a brow in anger
	k.slab(_quad(Vector3(-1.05, 2.35, 1.7), Vector3(-1.05, 1.9, 3.95), Vector3(-1.8, 1.8, 3.8), Vector3(-1.8, 2.25, 1.8)), Vector3(-0.3, 0.9, 0.1), 0.28, SHADE)
	# The mouth goes round the front from one side to the other
	k.loft([MeshKit.ring(-0.72, 0, -1.72, 1.1, 0.5), MeshKit.ring(0.2, 0, -1.65, 1.5, 0.9)], KeyArt.THROAT)
	k.mirror = true
	const GRIN: Array = [[0.05, -0.62, -1.05], [0.9, -0.72, -1.55], [1.9, -0.8, -1.72], [2.9, -0.72, -1.55], [3.7, -0.5, -1.0], [4.15, -0.12, -0.3]] # z, lips
	var inside := Vector3(-100, 0, 0)
	for n in GRIN.size() - 1:
		var a: Array = GRIN[n]
		var b: Array = GRIN[n + 1]
		k.face(_quad(Vector3(1.03, a[1], a[0]), Vector3(1.03, b[1], b[0]), Vector3(1.03, b[2], b[0]), Vector3(1.03, a[2], a[0])), inside, KeyArt.THROAT)
		for upper: bool in [true, false]:
			var from: float = a[1 if upper else 2]
			var to: float = b[1 if upper else 2]
			var deep: float = (a[1] + b[1] - a[2] - b[2]) * (0.36 if (n % 2 == 0) == upper else 0.24) * (-1.0 if upper else 1.0)
			var wide: float = b[0] - a[0]
			k.face(PackedVector3Array([Vector3(1.07, from, a[0] + wide * 0.06), Vector3(1.07, to, b[0] - wide * 0.06), Vector3(1.07, (from + to) * 0.5 + deep, b[0] - wide * 0.38), Vector3(1.07, (from + to) * 0.5 + deep, a[0] + wide * 0.3)]), inside, KeyArt.BONE)
	k.face(PackedVector3Array([Vector3(0.05, -1.45, -0.74), Vector3(0.42, -1.45, -0.74), Vector3(0.2, -1.82, -0.76)]), Vector3(0.2, -1.6, 9), KeyArt.BONE)
	# Legs, too many of them
	k.zone = "tail"
	for n in 5:
		var z := 0.1 + n * 1.1
		var knee := Vector3(2.5, -1.5 - (n % 2) * 0.45, z - 1.1 + n * 0.5)
		k.beam(Vector3(0.45, -2.2 - (0.55 if n in [1, 2, 3] else 0.0), z), knee, 0.24, SHADE)
		k.beam(knee, Vector3(3.2 - (n % 2) * 0.35, -4.3 + (n % 2) * 0.5, z - 2.0 + n * 1.0), 0.17, SHADE)
	return k.commit()


## A flat convex outline in (z, y), `half` thick to each side at the edge and `core` further in.
static func _extrude(k: MeshKit, outline: PackedVector2Array, half: float, core: float, color: Color) -> void:
	var middle := Vector2.ZERO
	for p in outline:
		middle += p / outline.size()
	var rings := []
	for r: Vector2 in ([Vector2(-core, 0.9), Vector2(-half, 1.0), Vector2(half, 1.0), Vector2(core, 0.9)] if core > half else [Vector2(-half, 1.0), Vector2(half, 1.0)]):
		var ring := PackedVector3Array()
		for p in outline:
			var q := middle.lerp(p, r.y)
			ring.append(Vector3(r.x, q.y, q.x))
		rings.append(ring)
	k.loft(rings, color)


## A lit eyeball in a dark socket on one side of a key, staring ahead and out.
static func _add_eye(k: MeshKit, at: Vector3, r: float) -> void:
	var side := signf(at.x)
	var socket := []
	for x: float in [0.0, 0.14]:
		var ring := PackedVector3Array()
		for i in 10:
			var p := Vector2.from_angle(TAU * i / 10) * r * 1.22
			ring.append(at + Vector3(x * side, p.y, p.x))
		socket.append(ring)
	k.loft(socket, KeyArt.GROOVE)
	var look := Basis.looking_at(Vector3(side * 0.8, -0.05, -0.6))
	var ball := func(rings: Array, color: Color, lit: bool) -> void:
		k.loft(rings.map(func(p: Vector2) -> PackedVector3Array:
			var ring := PackedVector3Array()
			for i in 10:
				ring.append(at + look * Vector3(cos(TAU * i / 10) * p.x, sin(TAU * i / 10) * p.x, -p.y) * r)
			return ring), color, true, true, lit)
	ball.call([Vector2(0.97, 0.2), Vector2(0.9, 0.44)], KeyArt.EYE_EDGE, true)
	ball.call([Vector2(0.9, 0.44), Vector2(0.62, 0.8), Vector2(0.25, 0.97)], KeyArt.EYE, true)
	ball.call([Vector2(0.26, 0.95), Vector2(0.2, 1.02)], KeyArt.THROAT, false)


## One bar of the canopy's frame: straight up from the origin, 1 long, with the
## same width all along. Its face is towards +Z.
static func _build_bar(k: MeshKit) -> ArrayMesh:
	var rings := []
	const WIDE := 0.036
	for y: float in [0.0, 1.0]:
		rings.append(PackedVector3Array([Vector3(WIDE, y, 0), Vector3(WIDE * 0.35, y, 0.012), Vector3(-WIDE * 0.35, y, 0.012),
			Vector3(-WIDE, y, 0), Vector3(0, y, -0.012)]))
	k.zone = "spine"
	k.loft(rings, SHADE)
	return k.commit()


## The raised edge the glass shuts on, tapering into the hull ahead and behind.
static func _add_surround(k: MeshKit, id: String) -> void:
	var rings := []
	var ends: Array = CANOPY[id]
	for n in 11:
		var t := n / 10.0
		var z := lerpf(ends[0][0] - (0.0 if id == "skua" else 0.25), ends[3][0], t)
		var wide := canopy_size(id, maxf(z, ends[0][0])).x if n < 10 else ends[3][2] as float
		var high := decking(id, z) + lerpf(-0.02, 0.055, smoothstep(0.0, 0.25, t))
		wide *= 0.6 if n == 0 else 1.0
		rings.append(PackedVector3Array([Vector3(wide * 0.48, high, z), Vector3(wide * 0.53, high - 0.035, z), Vector3(wide * 0.53, high - 0.5, z),
			Vector3(-wide * 0.53, high - 0.5, z), Vector3(-wide * 0.53, high - 0.035, z), Vector3(-wide * 0.48, high, z)]))
	k.loft(rings, SHADE)
