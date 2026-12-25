class_name SleighView
extends Node3D
## Shows Santa's sleigh with its reindeer, the presents that fall off it, and the snow in the air.

const PAIRS := 3 ## of reindeer behind the one with the nose

var _snow: MeshInstance3D
var _sleigh := Node3D.new()
var _deer: Array[MeshInstance3D] = []
var _nose: MeshInstance3D
var _presents: Array[ArrayMesh] = []
var _chute: ArrayMesh
var _shown: Array[Node3D] = [] ## a present and its parachute, used over again
var _paint: Material


func _init(view: SurfaceView) -> void:
	_paint = view._paint_material
	_snow = view._show(ImpactView._specks(), MapView._material(load("res://shaders/snow.gdshader")), self)
	add_child(_sleigh)
	view._show(view.mesh_of(_make_sleigh()), _paint, _sleigh)
	var deer := view.mesh_of(_make_deer())
	for n in PAIRS * 2 + 1:
		_deer.append(view._show(deer, _paint, _sleigh))
	_nose = view._show(view.mesh_of([Solid.ball(Vector3(0, 13.2, -11.2), 1.5).painted(Color("ff3a2a"), 0.0, 1.0)]), _paint, _deer[0])
	for n in NorthPoleWorks.TOYS.size():
		var parts: Array[Solid] = []
		NorthPoleWorks._present(parts, Vector3.ZERO, Vector3.ONE, Basis.IDENTITY, n)
		for part in parts:
			part.glow = maxf(part.glow, 0.2)
		_presents.append(view.mesh_of(parts))
	_chute = view.mesh_of(_make_chute())
	_sleigh.visible = false


## `yule` as it is now; places count from `shift`.
func show_yule(yule: Yule, shift: Vector3) -> void:
	_sleigh.visible = yule.visiting
	if yule.visiting:
		_sleigh.transform = Transform3D(yule.sleigh.basis, yule.sleigh.origin - shift)
		for n in _deer.size():
			var row := (n + 1) / 2
			var aside := 0.0 if n == 0 else 6.5 * (1.0 if n % 2 else -1.0)
			var bound := Solid.clock * 7.0 - row * 0.8 + n % 2 * 0.5
			_deer[n].transform = Transform3D(Basis(Vector3.RIGHT, 0.16 * cos(bound)), Vector3(aside, 2.2 * sin(bound), -26.0 - (PAIRS - row) * 25.0))
	while _shown.size() < yule.gifts.size():
		var node := MeshInstance3D.new()
		node.material_override = _paint
		var above := MeshInstance3D.new()
		above.material_override = _paint
		above.mesh = _chute
		node.add_child(above)
		add_child(node)
		_shown.append(node)
	for n in _shown.size():
		_shown[n].visible = n < yule.gifts.size()
		if not _shown[n].visible:
			continue
		var gift := yule.gifts[n]
		_shown[n].mesh = _presents[gift.paper]
		_shown[n].transform = Transform3D(gift.turned.scaled(Vector3.ONE * gift.half), gift.at - shift)
		var chute: Node3D = _shown[n].get_child(0)
		chute.visible = gift.chute > 0.02
		chute.scale = Vector3(maxf(gift.chute, 0.05), 0.4 + 0.6 * gift.chute if not gift.landed else maxf(gift.chute, 0.05), maxf(gift.chute, 0.05))


func follow(eye: Vector3) -> void:
	(_snow.material_override as ShaderMaterial).set_shader_parameter("eye", eye)


## It looks along -z, and is some 40 m long.
static func _make_sleigh() -> Array[Solid]:
	var out: Array[Solid] = []
	var red := NorthPoleWorks.RED
	var gold := NorthPoleWorks.GOLD
	NorthPoleWorks._box(out, Vector3(0, 6, 4), Vector3(8, 4, 15), Basis.IDENTITY, red)
	NorthPoleWorks._box(out, Vector3(0, 10.5, 4), Vector3(8.6, 0.7, 15.6), Basis.IDENTITY, gold, 0.3)
	NorthPoleWorks._box(out, Vector3(0, 14, 17), Vector3(8, 8, 1.6), Basis(Vector3.RIGHT, 0.25), red)
	NorthPoleWorks._box(out, Vector3(0, 9, -12), Vector3(8, 5, 1.6), Basis(Vector3.RIGHT, 0.5), red)
	for x: float in [-7.0, 7.0]:
		NorthPoleWorks._bar(out, Vector3(x, -1, 18), Vector3(x, -1, -14), 0.9, 0.9, gold).glow = 0.3
		NorthPoleWorks._bar(out, Vector3(x, -1, -14), Vector3(x, 5, -21), 0.9, 0.7, gold).glow = 0.3
		for z: float in [-8.0, 12.0]:
			NorthPoleWorks._bar(out, Vector3(x, -1, z), Vector3(x, 4, z), 0.7, 0.7, gold)
		NorthPoleWorks._bar(out, Vector3(x * 0.3, 9, -14), Vector3(x * 0.5, 11, -100), 0.25, 0.25, NorthPoleWorks.WOOD, null, 4) # reins
	# Santa, and his sack
	NorthPoleWorks._drum(out, Vector3(0, 8, -3), Vector3(0, 18, -3), 5.6, 3.6, red)
	NorthPoleWorks._drum(out, Vector3(0, 11.4, -3), Vector3(0, 12.8, -3), 5.2, 5.0, Color("20242e"))
	NorthPoleWorks._ball(out, Vector3(0, 20.4, -3.4), 3.0, NorthPoleWorks.SKIN)
	NorthPoleWorks._ball(out, Vector3(0, 18.6, -4.8), 2.7, NorthPoleWorks.WHITE)
	NorthPoleWorks._drum(out, Vector3(0, 22, -3.2), Vector3(0, 23.2, -3.2), 3.3, 3.3, NorthPoleWorks.WHITE)
	NorthPoleWorks._drum(out, Vector3(0, 23, -3.2), Vector3(0, 28, -0.8), 2.9, 0.5, red)
	NorthPoleWorks._ball(out, Vector3(0, 28, -0.8), 1.2, NorthPoleWorks.WHITE)
	for x: float in [-1.0, 1.0]:
		NorthPoleWorks._bar(out, Vector3(x * 3.6, 16.6, -3.4), Vector3(x * 3.0, 14.6, -9.5), 1.5, 1.2, red)
		NorthPoleWorks._ball(out, Vector3(x * 3.0, 14.6, -10), 1.5, Color("20242e"))
	NorthPoleWorks._ball(out, Vector3(0, 15, 9), 8.4, Color("7a5238"))
	NorthPoleWorks._bar(out, Vector3(0, 20, 9), Vector3(0, 25, 8), 4.0, 2.2, Color("7a5238"))
	NorthPoleWorks._present(out, Vector3(-5, 14, 2), Vector3(3, 3, 3), Basis(Vector3.UP, 0.4), 2)
	NorthPoleWorks._present(out, Vector3(5.4, 14, 15), Vector3(3.2, 3.2, 3.2), Basis(Vector3.UP, 0.9), 1)
	NorthPoleWorks._present(out, Vector3(-5, 14, 15), Vector3(2.8, 2.8, 2.8), Basis(Vector3.UP, 0.2), 4)
	return out


static func _make_deer() -> Array[Solid]:
	var out: Array[Solid] = []
	var coat := Color("9a6844")
	var pale := Color("d8b48c")
	NorthPoleWorks._bar(out, Vector3(0, 7, 5), Vector3(0, 7.4, -5), 2.7, 2.6, coat)
	NorthPoleWorks._bar(out, Vector3(0, 8, -5), Vector3(0, 13, -8), 1.7, 1.2, coat)
	NorthPoleWorks._bar(out, Vector3(0, 13.6, -7.6), Vector3(0, 13, -10.6), 1.6, 1.0, coat)
	NorthPoleWorks._ball(out, Vector3(0, 8.4, 7.4), 1.1, NorthPoleWorks.WHITE)
	NorthPoleWorks._drum(out, Vector3(0, 9.4, -5.4), Vector3(0, 10.4, -6.0), 2.2, 2.0, NorthPoleWorks.RED).glow = 0.2
	for x: float in [-1.0, 1.0]:
		NorthPoleWorks._bar(out, Vector3(x * 1.6, 6, -4.4), Vector3(x * 1.7, 2.6, -8.6), 0.9, 0.5, coat, null, 5)
		NorthPoleWorks._bar(out, Vector3(x * 1.7, 2.6, -8.6), Vector3(x * 1.7, -0.6, -7.0), 0.5, 0.45, pale, null, 5)
		NorthPoleWorks._bar(out, Vector3(x * 1.6, 6, 4.4), Vector3(x * 1.7, 2.4, 7.6), 1.0, 0.5, coat, null, 5)
		NorthPoleWorks._bar(out, Vector3(x * 1.7, 2.4, 7.6), Vector3(x * 1.7, -0.8, 11.0), 0.5, 0.45, pale, null, 5)
		NorthPoleWorks._bar(out, Vector3(x * 0.8, 14.8, -7.4), Vector3(x * 3.4, 18.4, -6.2), 0.45, 0.35, pale, null, 4)
		NorthPoleWorks._bar(out, Vector3(x * 3.4, 18.4, -6.2), Vector3(x * 3.2, 21.6, -7.4), 0.35, 0.12, pale, null, 4)
		NorthPoleWorks._bar(out, Vector3(x * 2.4, 17.0, -6.6), Vector3(x * 2.0, 19.8, -8.6), 0.35, 0.12, pale, null, 4)
	return out


## For a present that is 2 units wide.
static func _make_chute() -> Array[Solid]:
	var out: Array[Solid] = []
	var last_edge := PackedVector3Array()
	for n in 8:
		var a := TAU * n / 8.0
		last_edge.append(Vector3(cos(a) * 2.7, 4.6, sin(a) * 2.7))
	for n in 8: # gores, red and white
		var p := last_edge[n]
		var q := last_edge[(n + 1) % 8]
		var middle := (p + q) * 0.5
		var color := NorthPoleWorks.RED if n % 2 else NorthPoleWorks.WHITE
		var low := Vector3(middle.x * 0.62, 5.7, middle.z * 0.62)
		out.append(Landmarks._plate(middle, low, (q - p).normalized(), p.distance_to(q) * 0.5, 0.05).painted(color, 0.0, 0.2))
		out.append(Landmarks._plate(low, Vector3(0, 6.2, 0), (q - p).normalized(), p.distance_to(q) * 0.32, 0.05).painted(color, 0.0, 0.2))
		if n % 2:
			NorthPoleWorks._bar(out, p, Vector3(0, 1.0, 0), 0.04, 0.04, NorthPoleWorks.WHITE, null, 3)
	return out
