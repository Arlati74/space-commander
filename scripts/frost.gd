class_name Frost
extends Surface
## The frozen ranges, with ice caves over some of the canyons.

var _caves: IceCaves


func _init(seed_value := 1, on := "frost") -> void:
	_caves = IceCaves.new(seed_value, 0.27)
	super(seed_value, on)


func obstacles(chunk: Vector2i) -> Array[Obstacle]:
	var out: Array[Obstacle] = []
	out.append_array(super(chunk))
	out.append_array(_caves.pieces(self, chunk))
	return out


## Nothing else is built under the ice.
func _feature(chunk: Vector2i) -> Obstacle:
	return null if _caves.close_by(self, _middle(middle_of(chunk)), 200.0) else super(chunk)


func _spires(chunk: Vector2i) -> Array[Obstacle]:
	if _caves.close_by(self, _middle(middle_of(chunk)), 480.0):
		return []
	return super(chunk)


func shade(x: float, z: float) -> float:
	return _caves.shade(self, x, z)


func in_tunnel(at: Vector3) -> bool:
	var whole := at + shift()
	if _to_middle(_paths, whole.x, whole.z) > floor_at(whole.x, whole.z) * 1.1:
		return false
	return _caves.roofed(self, whole.x, whole.z) and whole.y < height(whole.x, whole.z) + IceCaves.HIGH


func dive_pays_after() -> float:
	return 300.0


func dive_kind() -> String:
	return "ice_cave"


func _starts_well(spot: Vector2) -> bool:
	return super(spot) and not _caves.close_by(self, spot, 500.0)


## Further off if there is only ice close by.
func start_near(at: Vector3) -> Transform3D:
	var out := Transform3D.IDENTITY
	for n in 12:
		out = super(at + Vector3(n * 700.0, 0, 0).rotated(Vector3.UP, n * 2.4))
		if out != Transform3D.IDENTITY:
			break
	return out
