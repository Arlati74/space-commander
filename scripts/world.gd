class_name World
extends Node3D
## Holds the map being shown. Maps are built when first needed and then kept.

var arena: Arena
var view: SpaceView
var glow := true:
	set(value):
		glow = value
		view.environment.glow_enabled = value

var _built := {}


func _init() -> void:
	use("relay")


func use(map: String) -> void:
	if arena and arena.map == map:
		return
	if view:
		remove_child(view)
	if not _built.has(map):
		var solid := Arena.new(map)
		_built[map] = [solid, SpaceView.new(solid)]
	arena = _built[map][0]
	view = _built[map][1]
	add_child(view)
	glow = glow


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for pair: Array in _built.values():
			if is_instance_valid(pair[1]) and not pair[1].is_inside_tree():
				pair[1].free()
