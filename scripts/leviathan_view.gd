class_name LeviathanView
extends Node3D
## Draws the Leviathan: a skin that bends with its spine, its stiff head and fins, its flesh
## inside, the sores and the heart. Blood and fire go through Effects.

const SORE := Color(1.0, 0.56, 0.12)
const HEART := Color(1.0, 0.30, 0.22)
const BLOOD := Color(0.35, 1.0, 0.55)
const REST := 1.15 ## seconds between two heartbeats while it is calm

var beast: Leviathan
var mission: Hunt ## what is going on, or null for a beast nobody has touched
var _hides: Array[ShaderMaterial] = []
var _fleshes: Array[ShaderMaterial] = []
var _bent: Array[ShaderMaterial] = [] ## those that follow the spine
var _skins: Array[MeshInstance3D] = []
var _limbs: Array[Leviathan.Limb] = []
var _stiff: Array[Node3D] = [] ## what is drawn of each
var _sores: Array[Node3D] = []
var _scars: Array[Node3D] = [] ## and what is left of them
var _heart := Node3D.new()
var _veil: MeshInstance3D
var _time := 0.0
var _beat := 0.0
var _life := 1.0
var _rage := 0.0
var _owed := 0.0
var _boom := 0.0
var _beaten := false


func _init(of: Leviathan) -> void:
	beast = of
	_add_skin()
	_add_flesh()
	_add_head_and_fins()
	_add_sores()
	_add_heart()
	reset()


func reset() -> void:
	_life = 1.0
	_rage = 0.0
	_beat = 0.0
	show_time(0.0, 0.0)


# What it is made of ----------------------------------------------------------------------------

func _hide(bent: bool, shift := 0.0) -> ShaderMaterial:
	var m := MapView._material(load("res://shaders/real_beast.gdshader") if Style.realistic else preload("res://shaders/beast.gdshader"), {"bent": bent, "shift": shift})
	if Style.realistic:
		m.set_shader_parameter("surface", Style.texture("crust"))
	_hides.append(m)
	if bent:
		_bent.append(m)
	return m


func _flesh(bent: bool, shift := 0.0) -> ShaderMaterial:
	var m := MapView._material(preload("res://shaders/flesh.gdshader"), {"bent": bent, "shift": shift})
	if Style.realistic:
		m.set_shader_parameter("textured", true)
		m.set_shader_parameter("surface", Style.texture("crust"))
	_fleshes.append(m)
	if bent:
		_bent.append(m)
	return m


func _put(mesh: Mesh, material: Material, parent: Node3D, shadow := true) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node


## Its hide lies in broad plates, each reaching over the next.
static func _skin_at(d: float, degrees: float) -> Vector3:
	var plate := fposmod(d - Leviathan.NECK, 50.0) / 50.0
	var back := maxf(sin(deg_to_rad(degrees)), 0.0)
	var out := Leviathan.girth(d) * (lerpf(0.030, -0.015, plate) + 0.02 * back)
	var at := Leviathan.on_skin(d, degrees, out)
	return Vector3(at.x, at.y, d)


static func _tone(d: float, degrees: float) -> Color:
	var up := sin(deg_to_rad(degrees))
	var plate := fposmod(d - Leviathan.NECK, 50.0) / 50.0
	var color := Leviathan.FLANK.lerp(Leviathan.BACK, smoothstep(0.1, 0.75, up)) if up > 0.0 else Leviathan.FLANK.lerp(Leviathan.BELLY, smoothstep(-0.25, -0.7, up))
	var stripe := 0.5 + 0.5 * sin(d * 0.021 + absf(cos(deg_to_rad(degrees))) * 2.6)
	color = color.darkened(0.30 * smoothstep(0.55, 0.9, stripe) * smoothstep(-0.4, 0.2, up))
	return color.lightened(0.05).darkened(0.26 * plate)


func _add_skin() -> void:
	var real := Style.realistic
	var sides := 48 if real else 20
	var length := 12.5 if real else 25.0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var kit := MeshKit.new()
	kit.shade_variation = 0.05
	var d := Leviathan.NECK - 6.0
	while d < Leviathan.LENGTH - 1.0:
		var next := minf(snappedf(d + length, length), Leviathan.LENGTH)
		for k in sides:
			var a := 360.0 * k / sides
			var b := 360.0 * (k + 1) / sides
			var q := [_skin_at(d + 0.02, a), _skin_at(d + 0.02, b), _skin_at(next - 0.02, b), _skin_at(next - 0.02, a)]
			var middle := Vector3(0, 0, (d + next) * 0.5)
			if real: # smooth round the body, with a step from plate to plate
				for n: int in [0, 2, 1, 0, 3, 2]:
					var p: Vector3 = q[n]
					var turn := a if n == 0 or n == 3 else b
					st.set_normal(Vector3(cos(deg_to_rad(turn)) * 0.9, sin(deg_to_rad(turn)), 0.12).normalized())
					var tone := _tone(d + 0.1 if n < 2 else next - 0.1, turn)
					st.set_color(Color(tone, 1.0))
					st.add_vertex(p)
			else:
				kit.face(PackedVector3Array(q), middle, _tone((d + next) * 0.5, (a + b) * 0.5))
		if is_zero_approx(fposmod(next - Leviathan.NECK, 50.0)) and next < Leviathan.LENGTH - 60.0: # the edge of the plate behind
			for k in sides:
				var a := 360.0 * k / sides
				var b := 360.0 * (k + 1) / sides
				kit.face(PackedVector3Array([_skin_at(next - 0.02, a), _skin_at(next - 0.02, b), _skin_at(next + 0.02, b), _skin_at(next + 0.02, a)]), Vector3(0, 0, next + 40.0), _tone(next, a).lightened(0.12))
		d = next
	_add_lights(kit)
	_add_thorns(kit)
	if real:
		_skins.append(_put(st.commit(), _hide(true), self))
	_skins.append(_put(kit.commit(), _hide(true), self))


## Rows of light along its sides, and spots between them.
func _add_lights(kit: MeshKit) -> void:
	var d := Leviathan.NECK + 45.0
	while d < Leviathan.LENGTH - 120.0:
		var r := Leviathan.girth(d)
		for side: float in [0.0, 1.0]:
			for row: Array in [[14.0, 17.0, 3.0], [38.0, 6.0, 4.0], [-22.0, 7.0, 3.4]]:
				var middle: float = d + (25.0 if row[0] != 14.0 else 0.0)
				var long: float = row[1] * (0.35 + 0.65 * r / 140.0)
				var wide: float = row[2] * (0.6 + 0.4 * 140.0 / maxf(r, 40.0))
				var f := PackedVector3Array()
				for c: Vector2 in [Vector2(-1, 0), Vector2(-0.4, 1), Vector2(1, 0), Vector2(-0.4, -1)]:
					var turn: float = row[0] + c.y * wide
					var z := middle + c.x * long
					var at := Leviathan.on_skin(z, 180.0 - turn if side > 0.0 else turn, Leviathan.girth(z) * 0.05 + 0.8)
					f.append(Vector3(at.x, at.y, z))
				kit.face(f, Vector3(0, 0, middle), Leviathan.GLOW, true)
		d += 50.0


func _add_thorns(kit: MeshKit) -> void:
	for limb in beast.limbs:
		if limb.kind == Leviathan.Limb.BODY:
			for piece in limb.solids.pieces:
				if piece.paint != Color.WHITE and piece.paint.r < piece.paint.g * 1.6:
					_shifted(kit, piece, limb.d)


static func _shifted(kit: MeshKit, piece: Piece, by: float) -> void:
	for f in piece.faces:
		var there := PackedVector3Array()
		for q in f:
			there.append(q + Vector3(0, 0, by))
		kit.face(there, piece.middle + Vector3(0, 0, by), piece.paint, piece.lit)


## A tube seen from within, with folds, and the cords of the heart.
func _add_flesh() -> void:
	const SIDES := 18
	var kit := MeshKit.new()
	kit.shade_variation = 0.09
	var rings: Array[PackedVector3Array] = []
	var tones: Array[Color] = []
	var d := 246.0
	var n := 0
	while d < 946.0:
		var ring := PackedVector3Array()
		var r := maxf(Leviathan.gullet(d), 1.0) * (0.955 if n % 2 else 1.03)
		for k in SIDES:
			var a := TAU * (k + 0.5 * (n % 2)) / SIDES
			ring.append(Vector3(cos(a) * r, sin(a) * r * 0.97, d))
		rings.append(ring)
		tones.append(Leviathan.FLESH.lerp(Color(0.42, 0.10, 0.24), 0.5 + 0.5 * sin(n * 0.7)))
		d += 14.0
		n += 1
	for i in rings.size() - 1:
		for k in SIDES:
			var j := (k + 1) % SIDES
			var out := (rings[i][k] + rings[i][j]) * Vector3(4, 4, 0) + Vector3(0, 0, rings[i][k].z)
			kit.face(PackedVector3Array([rings[i][k], rings[i][j], rings[i + 1][j]]), out, tones[i])
			kit.face(PackedVector3Array([rings[i][k], rings[i + 1][j], rings[i + 1][k]]), out, tones[i])
	for k in SIDES: # the lips of the throat, seen when the jaws are apart
		var a := TAU * k / SIDES
		var b := TAU * (k + 1) / SIDES
		var r := Leviathan.gullet(246.0)
		var g := Leviathan.girth(246.0)
		kit.face(PackedVector3Array([Vector3(cos(a) * r, sin(a) * r * 0.97, 244), Vector3(cos(b) * r, sin(b) * r * 0.97, 244), Vector3(cos(b) * g, sin(b) * g * 0.9, 245), Vector3(cos(a) * g, sin(a) * g * 0.9, 245)]),
			Vector3(0, 0, 600), Leviathan.FLESH.darkened(0.2))
	for limb in beast.limbs:
		if limb.kind == Leviathan.Limb.BODY:
			for piece in limb.solids.pieces:
				if piece.paint != Color.WHITE and piece.paint.r >= piece.paint.g * 1.6:
					_shifted(kit, piece, limb.d)
	_skins.append(_put(kit.commit(), _flesh(true), self, false))
	var disc := MeshKit.new()
	var round_it := PackedVector3Array()
	for k in 24:
		round_it.append(Vector3(cos(TAU * k / 24), sin(TAU * k / 24), 0))
	disc.face(round_it, Vector3(0, 0, 1), Color.WHITE)
	_veil = CarrierView._light(disc.commit(), HEART)
	add_child(_veil)


func _add_head_and_fins() -> void:
	for limb in beast.limbs:
		if limb.kind == Leviathan.Limb.BODY:
			continue
		var node := Node3D.new()
		add_child(node)
		var kit := MeshKit.new()
		for piece: Piece in limb.solids.pieces + limb.decor:
			for f in piece.faces:
				kit.face(f, piece.middle, piece.paint, piece.lit)
		_put(kit.commit(), _hide(false, limb.d), node)
		if limb.kind == Leviathan.Limb.SKULL or limb.kind == Leviathan.Limb.JAW:
			_put(_gums(limb), _flesh(false, limb.d), node, false)
		_limbs.append(limb)
		_stiff.append(node)


## The roof of its mouth, or one half of the floor with half of the tongue.
static func _gums(limb: Leviathan.Limb) -> ArrayMesh:
	var kit := MeshKit.new()
	kit.shade_variation = 0.08
	var up := -1.0 if limb.kind == Leviathan.Limb.SKULL else 1.0
	const FOLDS := 14
	for n in FOLDS:
		var rows: Array[PackedVector3Array] = []
		for z: float in [30.0 - n * 22.0, 8.0 - n * 22.0]:
			var row := PackedVector3Array()
			var spot := maxf(z, -284.0)
			var wide := Leviathan._side_of(minf(spot, 34.0), 0.0).x * 0.77
			var low := _palate(spot) * (1.0 if up < 0.0 else 0.94) - (1.6 if n % 2 == int(z > 30.0 - n * 22.0 - 1.0) else 4.5)
			for x: float in ([-1.0, -0.6, 0.0, 0.6, 1.0] if up < 0.0 else [0.0, 0.5, 1.0]):
				var out := x if up < 0.0 else x * limb.side
				row.append(Vector3(out * wide, -up * (low - (0.0 if absf(x) > 0.9 else 1.5)), spot))
			rows.append(row)
		for k in rows[0].size() - 1:
			kit.face(PackedVector3Array([rows[0][k], rows[0][k + 1], rows[1][k + 1], rows[1][k]]), Vector3(0, -up * 900.0, -120), Leviathan.FLESH.darkened(0.12 * (n % 2)))
	if up > 0.0:
		for n in 5: # the tongue
			var z := 20.0 - n * 38.0
			var one := 24.0 - n * 3.6
			var two := 24.0 - (n + 1) * 3.6
			var rows := []
			for end: Array in [[z, one], [z - 38.0, two]]:
				var foot := -_palate(end[0]) * 0.94
				rows.append(PackedVector3Array([Vector3(limb.side * 1.0, foot, end[0]), Vector3(limb.side * 1.0, foot + 12.0, end[0]), Vector3(limb.side * end[1] * 0.7, foot + 15.0, end[0]), Vector3(limb.side * end[1], foot + 6.0, end[0]), Vector3(limb.side * end[1] * 0.8, foot, end[0])]))
			kit.loft(rows, Leviathan.FLESH.lerp(Color(0.85, 0.35, 0.45), 0.5).darkened(0.08 * (n % 2)))
	return kit.commit()


static func _palate(z: float) -> float:
	for n in Leviathan.SKULL.size() - 1:
		var a: Array = Leviathan.SKULL[n]
		var b: Array = Leviathan.SKULL[n + 1]
		if z > b[0]:
			return lerpf(a[3], b[3], (z - a[0]) / (b[0] - a[0]))
	return Leviathan.SKULL[-1][3]


func _add_sores() -> void:
	for spot in Leviathan.SORES:
		var node := Node3D.new()
		var crater := MeshKit.new()
		var r := Leviathan.SORE_SIZE
		var flesh := Color(0.60, 0.20, 0.26)
		for k in 11: # a torn ring of swollen skin
			var a := TAU * k / 11
			var b := TAU * (k + 1) / 11
			var tall := 7.0 + 5.0 * sin(k * 2.4)
			var next := 7.0 + 5.0 * sin((k + 1) % 11 * 2.4)
			var ring := func(turn: float, wide: float, y: float) -> Vector3: return Vector3(cos(turn) * wide, y, sin(turn) * wide)
			crater.face(PackedVector3Array([ring.call(a, r * 1.9, -9.0), ring.call(b, r * 1.9, -9.0), ring.call(b, r * 1.28, next), ring.call(a, r * 1.28, tall)]), Vector3(0, -30, 0), flesh.darkened(0.15 * (k % 2)))
			crater.face(PackedVector3Array([ring.call(a, r * 1.28, tall), ring.call(b, r * 1.28, next), ring.call(b, r * 0.8, -6.0), ring.call(a, r * 0.8, -6.0)]), ring.call(a, r * 6.0, 0.0), flesh.darkened(0.45))
		_put(crater.commit(), _hide(false, spot.x), node, false)
		var ball := Node3D.new()
		var skin := _put(MeshKit.globe(r * 0.93, 2, func(at: Vector3) -> Color: return SORE.lerp(Color(1.0, 0.92, 0.45), 0.5 + 0.5 * sin(at.x * 8.0 + at.z * 9.0 + at.y * 5.0))), _bright(1.6), ball, false)
		skin.name = "Skin"
		ball.add_child(CarrierView._star(SORE, 88.0, 0.8))
		node.add_child(ball)
		add_child(node)
		_sores.append(ball)
		_scars.append(node)


static func _bright(strength: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.albedo_color = Color(strength, strength, strength)
	return m


func _add_heart() -> void:
	var kit := MeshKit.new()
	kit.shade_variation = 0.10
	var points := MeshKit.ico(2)
	for i in range(0, points.size(), 3):
		var f := PackedVector3Array()
		for n in 3: # two lobes, narrow below
			var p := points[i + n]
			var out := 0.90 + 0.13 * absf(p.x) - 0.16 * exp(-p.x * p.x * 14.0) * maxf(p.y + 0.2, 0.0) + 0.05 * sin(p.y * 9.0 + p.z * 5.0)
			f.append(p * out * Leviathan.HEART_SIZE * Vector3(1.0, 1.06, 0.92))
		kit.face(f, Vector3.ZERO, HEART.lerp(Color(0.72, 0.08, 0.20), 0.5 + 0.5 * sin(points[i].x * 6.0 + points[i].y * 8.0)))
	for side: float in [-1.0, 1.0]: # where the great veins leave it
		for tube: Array in [[Vector3(side * 9, 26, 3), Vector3(side * 21, 47, 9), 9.0], [Vector3(side * 15, 18, -15), Vector3(side * 33, 33, -27), 6.0]]:
			var pipe := Piece.drum(tube[0], tube[1], tube[2], tube[2] * 0.75, 7)
			for f in pipe.faces:
				kit.face(f, pipe.middle, Color(0.80, 0.22, 0.34))
	_put(kit.commit(), _bright(1.25), _heart, false)
	_heart.add_child(CarrierView._star(HEART, 150.0))
	add_child(_heart)


# Every frame ------------------------------------------------------------------------------------------

func show_time(time: float, dt: float) -> void:
	_time += dt
	var dead := mission != null and mission.mood == Hunt.Mood.DEAD
	var left := mission.sores_left() if mission else 8
	_life = move_toward(_life, 0.12 if dead else 1.0, dt * 0.35)
	var angry := mission != null and (mission.mood == Hunt.Mood.STALK or mission.mood == Hunt.Mood.LUNGE)
	_rage = lerpf(_rage, 0.0 if dead else 1.0 if angry else maxf(beast.fury(time) * 0.8, 0.35 if left <= 4 else 0.0), 1.0 - exp(-4.0 * dt))
	_beat += dt / (REST * (0.55 if left == 0 else 1.0)) # in heartbeats
	_beaten = _beaten or _beat >= 1.0
	_beat = fmod(_beat, 1.0) if not dead else 1.0
	var spine := beast.spine(time)
	var places := PackedVector4Array()
	var ways := PackedVector4Array()
	var box := AABB(spine[0][0], Vector3.ZERO)
	for i in Leviathan.NODES:
		var p: Vector3 = spine[0][i]
		var w: Vector3 = spine[1][i]
		places.append(Vector4(p.x, p.y, p.z, 0))
		ways.append(Vector4(w.x, w.y, w.z, 0))
		box = box.expand(p)
	for m in _bent:
		m.set_shader_parameter("places", places)
		m.set_shader_parameter("ways", ways)
	for skin in _skins:
		skin.custom_aabb = box.grow(230.0)
	for m in _hides:
		m.set_shader_parameter("life", _life)
		m.set_shader_parameter("rage", _rage)
	for m in _fleshes:
		m.set_shader_parameter("life", _life)
		m.set_shader_parameter("beat", _beat * REST)
	for i in _stiff.size():
		_stiff[i].transform = _limbs[i].pose(time)
	for n in _scars.size():
		var spot := Leviathan.SORES[n]
		var out := Leviathan.on_skin(spot.x, spot.y, 9.0)
		var up := out.normalized()
		var side := up.cross(Vector3.BACK).normalized()
		_scars[n].transform = beast.frame(spot.x, time) * Transform3D(Basis(side, up, side.cross(up)), out)
		_sores[n].visible = mission == null or mission.fighters[mission.first_part() + n].is_alive()
		_sores[n].scale = Vector3.ONE * (1.0 + 0.07 * sin(_time * 4.5 + n * 1.7))
	var pump := exp(-pow((_beat - 0.10) / 0.07, 2.0)) + 0.6 * exp(-pow((_beat - 0.34) / 0.07, 2.0))
	var chamber := beast.frame(Leviathan.HEART, time)
	_heart.transform = Transform3D(chamber.basis * (0.97 + 0.09 * pump), chamber.origin)
	_heart.visible = not dead
	var veil := beast.frame(Leviathan.VEIL, time)
	_veil.visible = left == 0 and not dead
	_veil.transform = Transform3D(veil.basis * Leviathan.gullet(Leviathan.VEIL) * 1.02, veil.origin)
	(_veil.material_override as StandardMaterial3D).albedo_color = HEART * (0.10 + 0.05 * sin(_time * 3.0) + 0.10 * pump)


## Blood from the wounds, dust that is breathed in, and its end. `heard` plays a sound: (id, place, pitch).
func burn(effects: Effects, time: float, dt: float, heard: Callable) -> void:
	if mission == null:
		return
	_owed += dt * 22.0
	if _beaten:
		_beaten = false
		if mission.sores_left() == 0 and mission.mood != Hunt.Mood.DEAD:
			heard.call("heartbeat", beast.frame(Leviathan.HEART, time).origin, 1.0)
	var often := _owed >= 1.0
	_owed = fmod(_owed, 1.0)
	if often:
		for n in _sores.size():
			if not _sores[n].visible and randf() < 0.30:
				var at := _scars[n].transform
				effects.sparks(at * Vector3(randfn(0, 5), 2, randfn(0, 5)), at.basis.y * randf_range(8.0, 26.0), BLOOD, 1, 7.0, randf_range(1.6, 3.4), randf_range(1.2, 2.4))
		if beast.inhaling:
			var mouth := beast.frame(Leviathan.NECK, time)
			for n in 5:
				var from := mouth * Vector3(randfn(0, 100), randfn(0, 90), randf_range(-620.0, -300.0))
				effects.sparks(from, (mouth * Vector3(0, -15, -90) - from) * 0.9, Color(0.75, 0.95, 1.0), 1, 4.0, 1.6, 0.9)
	if mission.mood != Hunt.Mood.DEAD:
		return
	_boom -= dt
	if _boom <= 0.0:
		_boom = randf_range(0.18, 0.5)
		var d := randf_range(300.0, 2500.0)
		var here := beast.frame(d, time)
		var out := Leviathan.on_skin(d, randf_range(0.0, 360.0), 4.0)
		effects.blast(here * out, here.basis * out.normalized() * 25.0, randf_range(12.0, 30.0))
		effects.sparks(here * out, here.basis * out.normalized() * 40.0, BLOOD, 14, 60.0, 3.0, 1.8)
		heard.call("explosion", here * out, randf_range(0.5, 0.8))
