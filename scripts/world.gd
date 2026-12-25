class_name World
extends Node3D
## Holds the map being shown. Maps are built when first needed and then kept,
## except planets for low flying, whose land is new every time.

var arena: Arena
var view: MapView
var glow := true:
	set(value):
		glow = value
		view.environment.glow_enabled = value

var _built := {}


func _init() -> void:
	use("relay")


## `seed_value` and `start` (in whole-world metres) make the same land for everyone in a race.
func use(map: String, seed_value := randi() % 1000000, start: Variant = null) -> void:
	if arena and arena.map == map:
		return
	if view:
		remove_child(view)
		if arena is Surface:
			view.queue_free()
	if Planets.knows(map):
		var land := Surface.make(seed_value, Planets.resolve(map))
		if start != null:
			land.start_at(start)
		_show_land(land, land.spawn.origin)
		return
	if not _built.has(map):
		var solid := Arena.new(map)
		_built[map] = [solid, SpaceView.new(solid)]
	arena = _built[map][0]
	view = _built[map][1]
	add_child(view)
	glow = glow


func _show_land(land: Surface, eye: Vector3) -> void:
	land.set_detailed(Style.realistic)
	var drawn: SurfaceView = SurfaceView.make(land)
	arena = land
	view = drawn
	add_child(view)
	drawn.fill(eye)
	glow = glow


## Draws the same place again after the style has changed.
func restyle(eye: Vector3) -> void:
	for pair: Array in _built.values():
		pair[1].queue_free()
	_built.clear()
	remove_child(view)
	if arena is Surface:
		view.free() # finishes the work it had handed out
		_show_land(arena, eye)
	else:
		view = SpaceView.new(arena)
		_built[arena.map] = [arena, view]
		add_child(view)
		glow = glow


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for pair: Array in _built.values():
			if is_instance_valid(pair[1]) and not pair[1].is_inside_tree():
				pair[1].free()
