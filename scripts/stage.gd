class_name Stage
extends Node3D
## The turntable behind the menus.

var _ship := Node3D.new()
var _model: ShipModel
var _key := ""
var _pop := 1.0
var _slot := -1
var _time := 0.0


func _init() -> void:
	var k := MeshKit.new()
	var deck := func(r: float, y: float) -> PackedVector3Array:
		var out := PackedVector3Array()
		for i in 10:
			out.append(Vector3(cos(TAU * i / 10) * r, y, sin(TAU * i / 10) * r))
		return out
	k.loft([deck.call(16.0, -5.0), deck.call(16.6, -5.6)], Color(0.32, 0.40, 0.55))
	k.loft([deck.call(16.6, -5.6), deck.call(10.0, -9.0)], Color(0.20, 0.25, 0.36))
	k.loft([deck.call(16.68, -5.45), deck.call(16.68, -5.25)], ShipModel.ORANGE, true, true, true)
	k.loft([deck.call(9.0, -5.02), deck.call(9.0, -4.95)], Color(0.40, 0.49, 0.66))
	var base := MeshInstance3D.new()
	base.mesh = k.commit()
	base.material_override = Style.hull(0.35, Color.WHITE, 12.0, 1.0)
	add_child(base)
	add_child(_ship)


func show_ship(id: String, guns: Array[String], skin: Dictionary) -> void:
	var key := "%s %s" % [id, skin.id]
	if key == _key:
		_model.set_guns(guns)
		return
	var same_ship := _key.begins_with(id + " ")
	_key = key
	if _model:
		_model.queue_free()
	_model = ShipModel.new(ShipStats.by_id(id), guns, skin)
	_model.idle_flames()
	_ship.add_child(_model)
	_pop = 0.6 if same_ship else 0.0


func mark_slot(slot: int) -> void:
	_slot = slot


func place_camera(camera: Camera3D, page: String) -> void:
	# Leaves room for the panels: the ship sits right of centre on the title page.
	var aim := Vector3(-13, -1.5, 0) if page in ["title", "opponent", "settings", "paint", "pick"] else Vector3(1.0, -4.5, 0) if page == "guns" else Vector3(3.0, -4.5, 0)
	camera.fov = 45.0
	var back := Vector3(8, 9, 47)
	if page == "paint": # close enough to see the paint
		aim = Vector3(-8.5, -0.8, 0)
		back = Vector3(5.5, 7.5, 31)
	elif page == "pick": # between the choices and the players
		aim = Vector3(-3.0, 0.0, 0)
		back = Vector3(5.5, 8.5, 48)
	# Turned so that the planet sits to the right, clear of the text.
	var turn := Basis(Vector3.UP, deg_to_rad(56.0))
	camera.look_at_from_position(turn * (aim + back), turn * aim)


func _process(dt: float) -> void:
	if not visible or _model == null:
		return
	_time += dt
	_pop = minf(_pop + dt * 4.0, 1.0)
	var s := 1.0 + 0.12 * sin(_pop * PI) - 0.4 * pow(1.0 - _pop, 2.0)
	_ship.scale = Vector3.ONE * s
	_ship.rotation.y = deg_to_rad(270.0) + _time * 0.35
	_ship.position.y = 0.3 + sin(_time * 1.2) * 0.25
	if _slot >= 0 and fmod(_time, 0.5) < 0.25:
		_model.show_shot(_slot)
	_model.animate(dt)
