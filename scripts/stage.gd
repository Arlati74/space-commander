class_name Stage
extends Node3D
## The hangar behind the menus: the player's own ship on the pad, or everyone's ships
## while in a lobby, and a camera that glides from one place to the next with the pages.

const TURN := 130.0 ## how the own ship stands; 0 looks out of the hall
const SKY_TURN := -38.0 ## puts the planet where the opening is
const SKY_LAYER := 512 ## the sun outside only shines on what is far away
const SHAPE := 1.5 ## the poses were made for a window this wide for its height
## Where the camera stands and looks for each page: from, to, how far right of the middle
## that is to be (as a share of half the window) and the angle it sees.
const POSES := {
	"title": [Vector3(-12, 2.6, 21), Vector3(0, 4.6, 0), 0.32, 41.0],
	"ships": [Vector3(-11, 4.6, 27), Vector3(0, 3.2, 0), 0.36, 34.0],
	"guns": [Vector3(-23.5, 4.0, 14.5), Vector3(0, 3.0, 0), 0.36, 34.0],
	"paint": [Vector3(-6, 9.5, 25), Vector3(0, 2.6, 0), 0.36, 34.0],
	"pick": [Vector3(-12, 5.0, 33), Vector3(0, 3.0, 0), 0.14, 34.0],
	"bay": [Vector3(-9, 5.5, -34), Vector3(4, 9.0, -92), 0.0, 46.0],
	"desk": [Vector3(-21, 8.5, 30), Vector3(3, 7.0, -14), 0.1, 40.0],
	"squad": [Vector3(0, 9.0, 52), Vector3(0, 1.4, -4), 0.0, 50.0],
}
## Bigger ships are looked at from further away.
const REACH := {"skua": 1.0, "kestrel": 1.08, "condor": 1.34}
const PAGES := {"title": "title", "ships": "ships", "guns": "guns", "paint": "paint", "pick": "pick", "lobby": "squad", "player": "squad", "leaving": "squad",
	"play": "bay", "maps": "bay", "mission": "bay", "lobbies": "bay", "joining": "bay"}

var pose := ""
var _hall: Hangar
var _sky: SpaceView
var _own := Node3D.new()
var _model: ShipModel
var _key := ""
var _shown := [] ## what show_ship was last asked for
var _reach := 1.0
var _guests := Node3D.new()
var _seats := "" ## who stands where, so that ships are only built when it changes
var _models: Array[ShipModel] = []
var _lamp := SpotLight3D.new() ## on the own ship
var _bright := 1.0
var _lamps: Array[SpotLight3D] = []
var _passer := Node3D.new() ## a ship that crosses outside now and then
var _sparks: Node3D
var _spark_wait := 0.0
var _dark := ColorRect.new()
var _dip := 0.0 ## the picture is dark while the ships are exchanged
var _time := 0.0
# The camera, on springs
var _eye := Vector3.ZERO
var _aim := Vector3.ZERO
var _lens := 40.0
var _eye_speed := Vector3.ZERO
var _aim_speed := Vector3.ZERO
var _lens_speed := 0.0


func _init() -> void:
	add_child(_own)
	add_child(_guests)
	add_child(_passer)
	_aim_lamp(_lamp, Vector3(-22, 11, 18), Vector3(0, 3, 0), 27.0)
	add_child(_lamp)
	for i in 4:
		var lamp := SpotLight3D.new()
		lamp.visible = false
		add_child(lamp)
		_lamps.append(lamp)
	var layer := CanvasLayer.new()
	layer.layer = -1 # over the hangar, under the menus
	add_child(layer)
	_dark.color = Color(0.008, 0.012, 0.025, 0.0)
	_dark.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_dark)
	visibility_changed.connect(func() -> void:
		layer.visible = visible
		if _hall:
			_hall.awake = visible)
	build()


## The hall in the style in use, with the own ship. Those in a lobby are built again when next asked for.
func build() -> void:
	for old: Node in [_hall, _sky.get_parent() if _sky else null]:
		if old:
			old.queue_free()
	_hall = Hangar.new()
	_hall.awake = visible
	add_child(_hall)
	_hall.add_crew(Vector3(-7.6, 0, 1.4), 285, "tablet")
	_hall.add_crew(Vector3(-9.8, 0, -1.2), 300, "point", Color("ff781f"))
	_hall.add_crew(Vector3(-15.2, 0, -10.0), 90, "kneel", Color("ff781f"))
	_hall.add_crew(Vector3(-19.5, 0, -34), 20, "stand")
	_hall.add_crew(Vector3(12.5, 0, -9.0), 230, "tablet")
	_hall.add_crew(Vector3(22.0, 0, 8.0), 200, "stand", Color("ff781f"))
	_sparks = _hall.add_sparks(Vector3(-15.95, 0.8, -10.0))
	var turned := Node3D.new()
	turned.rotation.y = deg_to_rad(SKY_TURN)
	add_child(turned)
	_sky = SpaceView.new(Arena.new("relay"))
	turned.add_child(_sky)
	_sky.show_arena(false)
	_sky.show_gates(false)
	for node in _sky.get_children():
		if node is WorldEnvironment:
			node.queue_free()
		elif node is DirectionalLight3D:
			node.light_cull_mask = SKY_LAYER
			node.shadow_enabled = false
			node.light_energy = 1.6
	for node: MeshInstance3D in _sky._far.get_children():
		node.layers = SKY_LAYER
		if node.material_override is StandardMaterial3D:
			node.material_override.disable_fog = true
	_sky._far.get_child(-1).visible = false # the planet's ring would cut through the opening
	for old: Node in _passer.get_children() + _own.get_children() + _guests.get_children():
		old.queue_free()
	var ship := _build("kestrel", ["pulse"], Skins.look(Skins.find("kestrel", "arctic")))
	ship.idle_flames()
	_passer.add_child(ship)
	_model = null
	_key = ""
	_seats = ""
	_models.clear()
	if _shown:
		show_ship.callv(_shown)


func environment() -> Environment:
	return _hall.environment


## Lights and glow follow the settings; the floor mirrors only if there is power to spare.
func set_quality(glow: bool, mirror: float) -> void:
	_hall.environment.glow_enabled = glow
	_hall.mirror_size = mirror


# The ships ----------------------------------------------------------------------------

func show_ship(id: String, guns: Array[String], skin: Dictionary) -> void:
	_shown = [id, guns.duplicate(), skin]
	var key := "%s %s" % [id, skin.id]
	if key == _key:
		_model.set_guns(guns)
		return
	var same_ship := _key.begins_with(id + " ")
	if _key != "":
		_bright = minf(_bright, 0.75 if same_ship else 0.0) # the lamp comes on again over it
	_key = key
	_reach = REACH[id]
	for old in _own.get_children():
		old.queue_free()
	_model = _build(id, guns, skin)
	_own.add_child(_hall.stand(_model, id, Vector3.ZERO, TURN))


## Everyone in the lobby. Each has a ship, or none, and `at`: where their name is across
## the window, 0 to 1, so that the ship stands over it.
func show_squad(seats: Array) -> void:
	var key := str(seats.map(func(s: Dictionary) -> Array: return [s.at, s.get("ship"), s.get("guns"), s.get("skin", {}).get("id")]))
	if key == _seats:
		return
	_seats = key
	_models.clear()
	for old in _guests.get_children():
		old.queue_free()
	var tight := seats.size() > 4
	for n in seats.size():
		var s: Dictionary = seats[n]
		if not s.has("ship"):
			continue
		var model := _build(s.ship, s.guns, s.skin)
		var depth: float = [-2.0, -5.0, -5.0, -2.0][n % 4] if not tight else [2.0, -12.0][n % 2]
		var at := Vector3(_across(s.at, depth), 0, depth)
		var lean: float = 24.0 * (1.0 if s.at < 0.5 else -1.0) if absf(s.at - 0.5) > 0.03 else 14.0
		_guests.add_child(_hall.stand(model, s.ship, at, 180.0 - lean))
		_models.append(model)
	for i in 4:
		var x := _across((i + 0.5) / 4.0, -3.0)
		_aim_lamp(_lamps[i], Vector3(x * 0.8, 17, 26), Vector3(x, 3, -4), 25.0)
		_lamps[i].light_energy = 5.5


## Which place across the hall is seen at `share` of the window's width.
func _across(share: float, depth: float) -> float:
	var from: Vector3 = POSES.squad[0]
	return (share * 2.0 - 1.0) * tan(deg_to_rad(_lens_for(POSES.squad[3]) * 0.5)) * _shape() * (from.z - depth)


func _build(id: String, guns: Array, skin: Dictionary) -> ShipModel:
	var fitted: Array[String] = []
	fitted.assign(guns)
	var model := ShipModel.new(ShipStats.by_id(id), fitted, skin)
	model.warm_engines(0.0)
	return model


## Where a gun of the own ship is, for the marks on the page that picks them.
func gun_at(slot: int) -> Vector3:
	return _model.to_global(_model._stats.gun_slots[slot]) if _model and _model.is_inside_tree() else Vector3.ZERO


static func _aim_lamp(lamp: SpotLight3D, from: Vector3, to: Vector3, angle: float) -> void:
	lamp.transform = Transform3D(Basis.looking_at(to - from), from)
	lamp.spot_angle = angle
	lamp.spot_angle_attenuation = 1.4
	lamp.spot_range = 70.0
	lamp.spot_attenuation = 0.5
	lamp.light_color = Color(1.0, 0.92, 0.82)


# The camera ---------------------------------------------------------------------------

func _shape() -> float:
	var window := get_viewport().get_visible_rect().size
	return window.x / maxf(window.y, 1.0)


## A wider window shows as much from side to side, up to a point.
func _lens_for(angle: float) -> float:
	return rad_to_deg(2.0 * atan(tan(deg_to_rad(angle * 0.5)) * SHAPE / clampf(_shape(), 1.3, 1.8)))


## Glides towards the place that belongs to the page.
func place_camera(camera: Camera3D, page: String, dt: float) -> void:
	var wanted: String = PAGES.get(page, pose if page in ["ask", ""] and pose != "" else "desk")
	if wanted != pose:
		var cut := pose == ""
		if pose != "" and (wanted == "squad") != (pose == "squad"):
			_dip = 1.0
			cut = true
		pose = wanted
		_own.visible = wanted != "squad"
		_guests.visible = not _own.visible
		_lamp.visible = _own.visible
		for lamp in _lamps:
			lamp.visible = not _own.visible
		if cut:
			_glide(1000.0)
			_eye += (_eye - _aim).normalized() * 3.5 # and then moves in a little
	_glide(minf(dt, 0.05))
	var sway := Vector3(sin(_time * 0.21) * 0.35, sin(_time * 0.17) * 0.16, 0.0)
	camera.fov = _lens
	camera.h_offset = 0.0
	camera.v_offset = 0.0
	camera.look_at_from_position(_eye + sway, _aim + sway * 0.4)
	_sky.follow(camera.position.rotated(Vector3.UP, deg_to_rad(-SKY_TURN)), Vector3.ZERO)


## After a match the camera starts in place.
func forget() -> void:
	pose = ""


func _glide(dt: float) -> void:
	var p: Array = POSES[pose]
	var lens := _lens_for(p[3] * (lerpf(1.0, _reach, 0.9) if pose == "guns" else 1.0)) # the guns are out on the wings
	var way: Vector3 = (p[1] - p[0]) * (_reach if pose in ["title", "ships", "guns", "paint", "pick"] else 1.0)
	var eye: Vector3 = p[1] - way
	var right := way.cross(Vector3.UP).normalized()
	var aim: Vector3 = p[1] - right * way.length() * tan(deg_to_rad(lens * 0.5)) * minf(_shape(), 1.8) * p[2]
	if dt > 100.0:
		_eye = eye
		_aim = aim
		_lens = lens
		_eye_speed = Vector3.ZERO
		_aim_speed = Vector3.ZERO
		_lens_speed = 0.0
		return
	const PULL := 4.6 # a critically damped spring: starts and stops softly
	_eye_speed += ((eye - _eye) * PULL * PULL - _eye_speed * 2.0 * PULL) * dt
	_eye += _eye_speed * dt
	_aim_speed += ((aim - _aim) * PULL * PULL - _aim_speed * 2.0 * PULL) * dt
	_aim += _aim_speed * dt
	_lens_speed += ((lens - _lens) * PULL * PULL - _lens_speed * 2.0 * PULL) * dt
	_lens += _lens_speed * dt


func _process(dt: float) -> void:
	if not visible:
		return
	_time += dt
	_dip = maxf(_dip - dt * 2.4, 0.0)
	_dark.color.a = smoothstep(0.0, 1.0, _dip)
	_bright = minf(_bright + dt * 2.8, 1.0)
	_lamp.light_energy = 3.9 * smoothstep(0.0, 1.0, _bright)
	if _model and _own.visible:
		_model.animate(dt)
	for model in _models:
		if _guests.visible:
			model.animate(dt)
	# Somebody flies past outside every now and then
	var t := fmod(_time, 19.0) / 7.0
	_passer.visible = t < 1.0
	if _passer.visible:
		_passer.position = Vector3(-150, 6, -210).lerp(Vector3(170, 34, -150), t)
		_passer.rotation = Vector3(0.08, deg_to_rad(-100.0), 0.25)
	# The welder works in bursts
	_spark_wait -= dt
	if _spark_wait <= 0.0:
		_sparks.visible = not _sparks.visible
		_spark_wait = randf_range(0.4, 1.8) if _sparks.visible else randf_range(0.15, 1.3)
	if _sparks.visible:
		_sparks.get_child(0).light_energy = randf_range(2.0, 6.0)
		_sparks.get_child(1).rotation.y = randf() * TAU
