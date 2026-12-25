class_name DebrisView
extends Node3D
## Draws everything that spirals into the black holes, many of a kind at once.

var _groups: Array[Array] = [] ## a MultiMesh and the movers it shows


## `meshes` and `materials` are by kind; see Horizon.Fall.
func _init(movers: Array[MapMover], meshes: Callable, materials: Array[Material]) -> void:
	var kinds := {}
	for mover in movers:
		if mover is Horizon.Fall:
			kinds.get_or_add(mover.kind, []).append(mover)
	for kind: int in kinds:
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = meshes.call(kinds[kind][0])
		multi.instance_count = kinds[kind].size()
		var node := MultiMeshInstance3D.new()
		node.multimesh = multi
		node.material_override = materials[0 if kind < 5 else 1]
		node.custom_aabb = AABB(Vector3.ONE * -1600.0, Vector3.ONE * 3200.0)
		add_child(node)
		_groups.append([multi, kinds[kind]])


func show_time(time: float) -> void:
	for group in _groups:
		var multi: MultiMesh = group[0]
		for i: int in group[1].size():
			multi.set_instance_transform(i, group[1][i].shown(time))
