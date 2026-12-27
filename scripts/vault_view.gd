class_name VaultView
extends Node3D
## Draws what lives over Jupiter: the swarms, the key and the giant key with their faces,
## where they are about to strike, the lamps of the lock, and whoever holds it shut.

const GOLD := Color(1.0, 0.72, 0.22)
const DANGER := Color(1.0, 0.18, 0.10)
const AIR := Color(0.45, 0.90, 1.0)
const LEGS := 14
const STAND := Vector3(0, -2, -9) ## of whoever holds the latch, from there
const TOWARD := Vector3(0.38, 0, 0.92) ## and where they look: at the giant

## All that is drawn of one of the two.
class Beast extends Node3D:
	var body: KeyBody
	var head := Node3D.new()
	var blade := Node3D.new()
	var teeth: Array[Node3D] = []
	var faces: Array[Node3D] = [] ## one for each mood
	var eyes: Array[Array] = [[], []]
	var jaws: Array[Array] = [[], []]
	var legs := MultiMesh.new()
	var hips: Array[Transform3D] = []
	var gape := 0.0
	var gaze := Vector3.ZERO ## what it looks at, in the world
	var lost_at := -1.0 ## when it broke in two
	var rage := 0.0

var vault: Vault
var mission: Breach
var key: Beast
var giant: Beast
var _sky: JupiterSky
var _swarms: Array[MultiMesh] = []
var _swarm_nodes: Array[MultiMeshInstance3D] = []
var _aim := Node3D.new() ## the line it is going to strike along
var _aim_wide: MeshInstance3D
var _aim_core: MeshInstance3D
var _lamps: Array[MeshInstance3D] = []
var _rings: Array[MeshInstance3D] = [] ## round the airlock
var _beacon: MeshInstance3D
var _figure: PilotFigure
var _wheel: Node3D
var _time := 0.0
var _owed := 0.0
var _boom := 0.0
var _jingle := 0.0


func _init(of: Vault, sky: JupiterSky) -> void:
	vault = of
	_sky = sky
	key = _beast(of.key)
	giant = _beast(of.giant)
	for n in Vault.SHOALS:
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = KeyArt.swarm_mesh()
		multi.instance_count = Shoal.MOST
		multi.visible_instance_count = 0
		var node := MultiMeshInstance3D.new()
		node.multimesh = multi
		node.material_override = KeyArt.swarm_material()
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		_swarms.append(multi)
		_swarm_nodes.append(node)
	_add_aim()
	_add_lights()
	_add_latch()
	reset()


func reset() -> void:
	for b: Beast in [key, giant]:
		b.lost_at = -1.0
		b.gape = 0.0
		b.rage = 0.0
		b.head.transform = Transform3D.IDENTITY
		b.blade.transform = Transform3D.IDENTITY
	if _sky:
		_sky.anger = 0.0
	show_time(0.0, 0.0)


# What they are made of -------------------------------------------------------------------------

static func _brass(tile: float) -> ShaderMaterial:
	var m := Style.hull(0.35, Color.WHITE, tile)
	Skins.polish(m, Skins.KEYLING)
	return m


func _put(mesh: Mesh, material: Material, parent: Node3D) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	parent.add_child(node)
	return node


func _beast(body: KeyBody) -> Beast:
	var b := Beast.new()
	b.body = body
	add_child(b)
	b.add_child(b.head)
	b.add_child(b.blade)
	var s := body.size
	var r := body.round_bow
	var thick := KeyBody.THICK * s * (1.35 if s < 1.0 else 1.0)
	var metal := _brass(r * 0.55)
	# The bow: flat where the faces are, with a thick rim, and a ring through the back of it
	var k := MeshKit.new()
	k.shade_variation = 0.07
	const SIDES := 40
	var rings := []
	for p: Array in [[-thick, r * 0.95], [-thick * 0.72, r * 1.02], [thick * 0.72, r * 1.02], [thick, r * 0.95]]:
		var ring := PackedVector3Array()
		for i in SIDES:
			ring.append(body.bow + Vector3(p[0], sin(TAU * i / SIDES) * p[1], cos(TAU * i / SIDES) * p[1]))
		rings.append(ring)
	k.loft(rings, KeyArt.BRASS)
	for i in 18: # links of the ring it hung on, once
		var a := TAU * i / 18
		var next := TAU * (i + 1) / 18
		var hub := body.bow + Vector3(0, r * 0.62, r * 1.02)
		k.beam(hub + Vector3(sin(a) * r * 0.10, cos(a), sin(a) * 0.8) * Vector3(1, r * 0.42, r * 0.42), hub + Vector3(sin(next) * r * 0.10, cos(next), sin(next) * 0.8) * Vector3(1, r * 0.42, r * 0.42), r * 0.05, Color(0.62, 0.64, 0.68))
	k.box(Transform3D(Basis.IDENTITY, Vector3(0, 40 * s, 380 * s)), Vector3(170, 190, 110) * s, KeyArt.OLD_BRASS)
	k.box(Transform3D(Basis.IDENTITY, Vector3(0, 40 * s, 345 * s)), Vector3(136, 214, 34) * s, KeyArt.PALE_BRASS)
	_put(k.commit(), metal, b.head)
	for mood in 2:
		var face := Node3D.new()
		face.visible = mood == 0
		b.head.add_child(face)
		b.faces.append(face)
		var kit := MeshKit.new()
		kit.shade_variation = 0.05
		for side: float in [1.0, -1.0]:
			var at := Transform3D(Basis(Vector3(0, 0, -side), Vector3.UP, Vector3(side, 0, 0)), body.bow + Vector3(side * thick, 0, 0))
			var big := r * 0.90
			KeyArt.face(kit, at, big, mood, false)
			for i in 2:
				var eye := KeyArt.eye(big * KeyArt.EYE_SIZE[i])
				eye.position = at * KeyArt.sockets(big, mood)[i]
				face.add_child(eye)
				b.eyes[mood].append([eye, at.basis])
			var jaw := _put(KeyArt.jaw(big, mood), metal, face)
			jaw.transform = Transform3D(at.basis, at * KeyArt.jaw_hinge(big))
			b.jaws[mood].append([jaw, at.basis])
		_put(kit.commit(), metal, face)
	# The shaft, with grooves along it and what has been cut into it
	k = MeshKit.new()
	k.shade_variation = 0.07
	var half := KeyBody.SHAFT
	var ring := func(x: float, low: float, high: float, z: float) -> PackedVector3Array:
		return PackedVector3Array([Vector3(x, low + 8, z), Vector3(x, high - 8, z), Vector3(x - 10, high, z), Vector3(-x + 10, high, z), Vector3(-x, high - 8, z), Vector3(-x, low + 8, z), Vector3(-x + 10, low, z), Vector3(x - 10, low, z)]).duplicate()
	var parts := []
	for z: float in [340.0, 100.0, -140.0, -380.0, -620.0, -870.0, -1130.0]:
		parts.append(Transform3D(Basis.from_scale(Vector3.ONE * s), Vector3.ZERO) * (ring.call(half.x, half.y, half.z, z) as PackedVector3Array))
	parts.append(Transform3D(Basis.from_scale(Vector3.ONE * s), Vector3.ZERO) * (ring.call(20.0, -5.0, 45.0, -KeyBody.TIP) as PackedVector3Array))
	k.loft(parts, KeyArt.PALE_BRASS)
	for side: float in [-1.0, 1.0]:
		k.box(Transform3D(Basis.IDENTITY, Vector3(side * half.x, 62, -420) * s), Vector3(5, 13, 1400) * s, KeyArt.GROOVE)
		k.box(Transform3D(Basis.IDENTITY, Vector3(side * half.x, 26, -470) * s), Vector3(4, 8, 1280) * s, KeyArt.OLD_BRASS)
		for n in 6: # rings round the neck, scratches of a hundred doors
			k.box(Transform3D(Basis(Vector3.RIGHT, 0.5 + n * 0.37), Vector3(side * half.x, 44, 250.0 - n * 190.0) * s), Vector3(3, 3, 90) * s, KeyArt.GROOVE)
	for n in 3:
		k.box(Transform3D(Basis.IDENTITY, Vector3(0, 38, 290.0 - n * 46.0) * s), Vector3(104, 142, 18) * s, KeyArt.OLD_BRASS)
	_put(k.commit(), metal, b.blade)
	for n in KeyBody.TEETH.size():
		var tooth := MeshKit.new()
		tooth.shade_variation = 0.06
		var piece := body.teeth[n]
		for f in piece.faces:
			tooth.face(f, piece.middle, KeyArt.BRASS)
		var t := KeyBody.TEETH[n]
		for side: float in [-1.0, 1.0]: # polished where it met the pins
			tooth.box(Transform3D(Basis.IDENTITY, Vector3(side * KeyBody.TOOTH_THICK * 0.92, half.y - t.y * 0.45, t.x) * s), Vector3(6, t.y * 0.62, 46) * s, KeyArt.PALE_BRASS)
		b.teeth.append(_put(tooth.commit(), metal, b.blade))
	# And legs. Too many of them
	k = MeshKit.new()
	k.beam(Vector3.ZERO, Vector3(0.62, 0.10, 0), 0.055, KeyArt.OLD_BRASS)
	k.beam(Vector3(0.62, 0.10, 0), Vector3(1.0, -0.85, 0), 0.036, KeyArt.BRASS)
	b.legs.transform_format = MultiMesh.TRANSFORM_3D
	b.legs.mesh = k.commit()
	b.legs.instance_count = LEGS
	for n in LEGS:
		var side := 1.0 if n % 2 else -1.0
		var z := 250.0 - floorf(n / 2.0) * 118.0
		var long := (260.0 - 70.0 * absf(n / float(LEGS) - 0.35)) * s
		b.hips.append(Transform3D(Basis(Vector3(side, 0, 0), Vector3.UP, Vector3(0, 0, side)).scaled(Vector3.ONE * long), Vector3(side * 38.0, half.y + 14.0, z) * s))
	var node := MultiMeshInstance3D.new()
	node.multimesh = b.legs
	node.material_override = metal
	b.blade.add_child(node)
	return b


func _add_aim() -> void:
	var tube := func(r: float) -> ArrayMesh:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 16:
			var a := Vector3(cos(TAU * i / 16), sin(TAU * i / 16), 0) * r
			var c := Vector3(cos(TAU * (i + 1) / 16), sin(TAU * (i + 1) / 16), 0) * r
			for p: Vector3 in [a, c, c + Vector3.FORWARD, a, c + Vector3.FORWARD, a + Vector3.FORWARD]:
				st.add_vertex(p)
		return st.commit()
	_aim_wide = CarrierView._light(tube.call(1.0), DANGER)
	_aim_core = CarrierView._light(tube.call(0.10), DANGER)
	_aim.add_child(_aim_wide)
	_aim.add_child(_aim_core)
	add_child(_aim)


## Three lamps over the keyhole, one for each notch, and rings of light at the airlock.
func _add_lights() -> void:
	for n in 3:
		var box := BoxMesh.new()
		box.size = Vector3(58, 58, 14)
		var lamp := _put(box, LeviathanView._bright(1.0), self)
		lamp.position = Vault.LOCK + Vector3((n - 1) * 92.0, 470, 34)
		lamp.basis = Basis(Vector3.BACK, PI * 0.25)
		_lamps.append(lamp)
	for n in 4:
		var torus := TorusMesh.new()
		torus.inner_radius = Vault.AIRLOCK_WIDE * 0.95
		torus.outer_radius = Vault.AIRLOCK_WIDE
		torus.rings = 36
		torus.ring_segments = 5
		var ring := CarrierView._light(torus, AIR)
		ring.basis = Basis(Vector3.RIGHT, PI * 0.5)
		add_child(ring)
		_rings.append(ring)
	_beacon = CarrierView._star(AIR, 330.0, 1.2)
	_beacon.position = Vault.AIRLOCK
	add_child(_beacon)


## A wheel on a post, as it would be on any airlock, and someone to hold it.
func _add_latch() -> void:
	_wheel = Node3D.new()
	var k := MeshKit.new()
	for i in 12:
		var a := TAU * i / 12
		var b := TAU * (i + 1) / 12
		k.beam(Vector3(cos(a), sin(a), 0) * 0.62, Vector3(cos(b), sin(b), 0) * 0.62, 0.09, Color(0.86, 0.22, 0.14))
	for i in 3:
		var a := TAU * i / 3
		k.beam(Vector3.ZERO, Vector3(cos(a), sin(a), 0) * 0.62, 0.07, Color(0.6, 0.62, 0.66))
	k.box(Transform3D.IDENTITY, Vector3(0.22, 0.22, 0.16), Color(0.75, 0.77, 0.8))
	_put(k.commit(), Style.hull(0.5, Color.WHITE, 2.0), _wheel)
	var post := MeshKit.new()
	post.beam(Vector3(0, -1.32, 0.14), Vector3(0, 0, 0.14), 0.16, Color(0.4, 0.42, 0.46))
	post.box(Transform3D(Basis.IDENTITY, Vector3(0, -1.27, 0.14)), Vector3(0.7, 0.1, 0.7), Color(0.3, 0.31, 0.34))
	var stand := Node3D.new()
	stand.transform = _hold() * Transform3D(Basis.IDENTITY, Vector3(0, 1.32, -0.62))
	stand.add_child(_wheel)
	_put(post.commit(), Style.hull(0.4, Color.WHITE, 2.0), stand)
	add_child(stand)


## Where they stand, looking along -Z like all pilots.
static func _hold() -> Transform3D:
	return Transform3D(Basis.looking_at(TOWARD), Vault.LATCH + STAND)


# Every frame ---------------------------------------------------------------------------------------

func show_time(time: float, dt: float) -> void:
	_time += dt
	_show_swarms(time)
	for b: Beast in [key, giant]:
		_show_beast(b, time, dt)
	_show_aim(time)
	var act := mission.act if mission else Breach.Act.TAPE
	var notches := mission.clunks if mission else 0
	for n in 3:
		var on := n < notches
		_lamps[n].material_override.albedo_color = DANGER * 1.5 if on and (notches < 3 or fmod(_time, 0.7) < 0.45) else Color(0.16, 0.11, 0.07)
	var wanted := mission != null and act == Breach.Act.SACRIFICE and mission.held_at == INF
	_beacon.visible = wanted
	for n in _rings.size():
		_rings[n].visible = wanted
		var u := fposmod(_time * 0.55 + n / float(_rings.size()), 1.0)
		_rings[n].position = Vault.AIRLOCK + Vector3(0, 0, (1.0 - u) * 190.0)
		_rings[n].scale = Vector3.ONE * (1.0 + (1.0 - u) * 0.35)
		(_rings[n].material_override as StandardMaterial3D).albedo_color = AIR * (sin(PI * u) * 0.9)
	if _sky:
		_sky.anger = 0.0 if mission == null else 0.35 if act == Breach.Act.KEY else 1.0 if act == Breach.Act.RISE else 0.75 if act in [Breach.Act.GIANT, Breach.Act.SACRIFICE] else 0.0
	_show_holder(time)


func _show_swarms(time: float) -> void:
	for n in _swarms.size():
		var s := vault.shoals[n]
		var multi := _swarms[n]
		var shown := 0
		if s.whole != 0 and s.course.legs:
			var low := Vector3.INF
			var high := -Vector3.INF
			for k in s.count:
				if s.is_whole(k) and s.is_out(k, time):
					var at := s.pose(k, time)
					multi.set_instance_transform(shown, at.scaled_local(Vector3.ONE * 1.5))
					low = low.min(at.origin)
					high = high.max(at.origin)
					shown += 1
			if shown:
				_swarm_nodes[n].custom_aabb = AABB(low, high - low).grow(8.0)
		multi.visible_instance_count = shown
		_swarm_nodes[n].visible = shown > 0


func _show_beast(b: Beast, time: float, dt: float) -> void:
	var broken := b.lost_at >= 0.0
	b.visible = b.body.here or broken and time < b.lost_at + 16.0
	if not b.visible:
		return
	if broken: # two halves that tumble away from each other
		var t := maxf(time - b.lost_at, 0.0)
		var far := b.body.round_bow
		var slow := (1.0 - exp(-0.25 * t)) * 4.0
		b.head.transform = Transform3D(Basis.from_euler(Vector3(0.10, 0.05, 0.14) * slow), Vector3(0.12, 0.10, 0.34) * far * slow)
		b.blade.transform = Transform3D(Basis.from_euler(Vector3(-0.05, 0.07, -0.10) * slow), Vector3(-0.08, -0.12, -0.22) * far * slow)
	else:
		b.transform = b.body.pose(time)
	var m := mission
	var is_giant := b == giant
	var mine := m != null and m.body() == b.body
	var screaming := broken or mine and (m._halved if not is_giant else m.act != Breach.Act.RISE and m.teeth_left() == 0)
	b.faces[0].visible = not screaming
	b.faces[1].visible = screaming
	var mood := m.mood if mine else Breach.Mood.ROAM
	var angry := mood in [Breach.Mood.AIM, Breach.Mood.STILL, Breach.Mood.CHARGE, Breach.Mood.SWEEP]
	var wide := 1.0 if broken or mood == Breach.Mood.TURN or mood == Breach.Mood.STUCK or mine and m.act == Breach.Act.RISE else 0.85 if angry else 0.25 + 0.25 * sin(_time * (2.0 if is_giant else 4.6))
	b.gape = lerpf(b.gape, wide, 1.0 - exp(-(2.5 if is_giant else 7.0) * dt))
	var shake := 0.0 if mood != Breach.Mood.JAM and mood != Breach.Mood.STUCK else 0.05 * sin(_time * 34.0)
	var i := 1 if screaming else 0
	for pair: Array in b.jaws[i]:
		pair[0].basis = pair[1] * Basis(Vector3.RIGHT, (b.gape + shake) * KeyArt.JAW_OPEN)
	var goal := b.gaze
	if mine and m.prey >= 0 and m.prey < m.pilots:
		goal = m.fighters[m.prey].flight.position
	elif is_giant and m and m.held_at < INF and not m.gone:
		goal = Vault.LATCH
	elif get_viewport() and get_viewport().get_camera_3d():
		goal = get_viewport().get_camera_3d().global_position
	b.gaze = goal
	for n in b.eyes[i].size():
		var eye: Node3D = b.eyes[i][n][0]
		var rest: Basis = b.eyes[i][n][1]
		var out := (b.head.global_transform if is_inside_tree() else b.transform * b.head.transform).affine_inverse() * goal - eye.position
		var way := rest.inverse() * out.normalized()
		way = Vector3(way.x, way.y, maxf(way.z, 0.0) + 0.75).normalized() # never out of its socket
		if broken: # they roll in their own directions
			way = Vector3(sin(_time * 5.0 + n), cos(_time * 4.0 + n * 2.0), 1.4).normalized()
		var wanted := rest * Basis(Vector3.UP.cross(way).normalized(), way.cross(Vector3.UP.cross(way).normalized()), way)
		eye.basis = Basis(eye.basis.orthonormalized().get_rotation_quaternion().slerp(wanted.get_rotation_quaternion(), 1.0 - exp(-9.0 * dt))) if dt > 0.0 else wanted
	for n in b.teeth.size():
		b.teeth[n].visible = not is_giant or m == null or m.act < Breach.Act.GIANT or m.tooth(n).is_alive()
	var beat := (1.4 if is_giant else 5.5) * (2.2 if mood == Breach.Mood.JAM else 1.0)
	for n in LEGS:
		var a := _time * beat + n * 1.9
		b.legs.set_instance_transform(n, b.hips[n] * Transform3D(Basis.from_euler(Vector3(0, sin(a) * 0.42, 0.22 + cos(a) * 0.26)), Vector3.ZERO))


func _show_aim(time: float) -> void:
	var b := mission.body() if mission else null
	_aim.visible = b != null and b.here and mission.mood in [Breach.Mood.AIM, Breach.Mood.STILL, Breach.Mood.CHARGE] and mission.act != Breach.Act.RISE
	if not _aim.visible:
		return
	var small := b == vault.key
	var at := b.pose(time)
	var still := mission.mood != Breach.Mood.AIM
	var far := (640.0 if small else 900.0) if mission.mood != Breach.Mood.CHARGE else (420.0 if small else 600.0)
	_aim.transform = Transform3D(at.basis, at * b.tip())
	var wide := Breach.RAMMED if small else Breach.STABBED
	for tube: MeshInstance3D in [_aim_wide, _aim_core]:
		tube.scale = Vector3(wide, wide, far)
	var flash := 1.0 if not still else 0.65 + 0.35 * sin(_time * 40.0)
	(_aim_wide.material_override as StandardMaterial3D).albedo_color = (DANGER if still else GOLD) * (0.16 if still else 0.06) * flash
	(_aim_core.material_override as StandardMaterial3D).albedo_color = (DANGER if still else GOLD) * (0.9 if still else 0.4) * flash


## Whoever left their ship: floats over, takes the wheel, and holds on.
func _show_holder(time: float) -> void:
	var there := mission != null and mission.held_at < INF and not mission.gone and mission.act == Breach.Act.SACRIFICE
	_wheel.rotation.z = 0.0
	if not there:
		if _figure:
			_figure.queue_free()
			_figure = null
		return
	if _figure == null:
		var accent := Color(0.95, 0.52, 0.16)
		_figure = PilotFigure.new(accent)
		add_child(_figure)
	var t := time - mission.held_at
	_figure.transform = holder(t)
	var held := smoothstep(Breach.FLOAT - 0.5, Breach.FLOAT, t)
	var strain := held * (sin(_time * 23.0) * 0.012 + sin(_time * 9.0) * 0.03)
	_wheel.rotation.z = strain * 1.4
	var hips := Transform3D(Basis.from_euler(Vector3(lerpf(-0.9, -0.24, held) + strain, 0, strain * 0.6)), Vector3(0, PilotFigure.HIP_HEIGHT - 0.12 * held, 0.10 * held))
	var kick := sin(_time * 3.0) * 0.12 * (1.0 - held)
	var feet: Array[Transform3D] = [
		Transform3D(Basis.from_euler(Vector3(-0.8 * (1.0 - held), 0.15, 0)), Vector3(-0.17, 0.0, lerpf(0.75 + kick, 0.34, held))),
		Transform3D(Basis.from_euler(Vector3(-0.8 * (1.0 - held), -0.15, 0)), Vector3(0.17, 0.0, lerpf(0.75 - kick, -0.08, held)))]
	if held < 1.0:
		for f in 2:
			feet[f].origin.y = lerpf(0.45, 0.0, held)
	var grip := Transform3D(Basis.IDENTITY, Vector3(0, 1.32, -0.60))
	var hands: Array[Vector3] = [
		Vector3(-0.35, 1.25, -0.42).lerp(grip * (Basis(Vector3.BACK, _wheel.rotation.z) * Vector3(-0.44, 0.40, 0)), held),
		Vector3(0.35, 1.25, -0.42).lerp(grip * (Basis(Vector3.BACK, _wheel.rotation.z) * Vector3(0.44, -0.30, 0)), held)]
	_figure.pose(hips, feet, hands, Basis.from_euler(Vector3(0.10 + strain, sin(_time * 0.9) * 0.35 * held, 0)))


## Where they are, seconds after they left.
static func holder(t: float) -> Transform3D:
	var u := smoothstep(0.0, Breach.FLOAT, t)
	var hold := _hold()
	var from := Vault.AIRLOCK + Vector3(0, 0, -20)
	var at := from.lerp(hold.origin, u) + Vector3(0, 0, 14.0 * sin(PI * u))
	var way := (hold.origin - from).normalized()
	var turned := Basis.looking_at(way).get_rotation_quaternion().slerp(hold.basis.get_rotation_quaternion(), smoothstep(0.6, 1.0, u))
	return Transform3D(Basis(turned), at)


# News that change the picture -------------------------------------------------------------------------

func break_in_two(b: Beast, time: float) -> void:
	b.lost_at = time


## Gold dust, fire where it was shot, and its end. `heard` plays a sound: (id, place, pitch).
func burn(effects: Effects, time: float, dt: float, heard: Callable) -> void:
	if mission == null:
		return
	_owed += dt * 20.0
	_jingle -= dt
	if _jingle <= 0.0:
		_jingle = randf_range(0.5, 0.9)
		var camera := get_viewport().get_camera_3d()
		for s in vault.shoals:
			if s.whole != 0 and camera and camera.global_position.distance_to(s.hub) < s.reach + 260.0:
				heard.call("key_jingle", s.hub.lerp(camera.global_position, 0.75), randf_range(0.85, 1.2))
				break
	if _owed < 1.0:
		return
	_owed = fmod(_owed, 1.0)
	for b: Beast in [key, giant]:
		if b.lost_at >= 0.0 and time < b.lost_at + 13.0:
			_boom -= 0.05
			if _boom <= 0.0:
				_boom = randf_range(0.10, 0.30) * (1.0 if b == giant else 3.0)
				var half := b.head if randf() < 0.6 else b.blade
				var place := b.transform * (half.transform * (b.body.bow + Vector3(randf_range(-0.2, 0.2), randfn(0, 0.5), randfn(0, 0.5)) * b.body.round_bow if half == b.head else Vector3(0, 30, randf_range(-1200, 300)) * b.body.size))
				effects.blast(place, Vector3.ZERO, randf_range(0.05, 0.12) * b.body.round_bow)
				effects.sparks(place, Vector3.ZERO, GOLD, 16, 0.4 * b.body.round_bow, 0.011 * b.body.round_bow, 2.2)
				heard.call("explosion", place, randf_range(0.5, 0.8))
			continue
		if not b.body.here or mission.body() != b.body:
			continue
		var now := b.transform
		var r := b.body.round_bow
		var hurt := 1.0 - mission.hull / maxf(mission.hull_full, 1.0)
		if randf() < hurt * 0.8:
			var side := 1.0 if randf() < 0.5 else -1.0
			effects.sparks(now * (b.body.bow + Vector3(side * r * 0.3, randfn(0, 0.35) * r, randfn(0, 0.35) * r)), now.basis.x * side * r * 0.12, Color(1.0, 0.5, 0.15), 2, r * 0.12, r * 0.014, 1.3)
		if mission.mood == Breach.Mood.CHARGE:
			effects.sparks(now * Vector3(0, 40, -200) * 1.0, now.basis.z * 60.0, GOLD, 3, r * 0.3, r * 0.010, 0.9)
		if mission.mood in [Breach.Mood.TURN, Breach.Mood.STUCK]:
			var a := randf() * TAU
			effects.sparks(Vault.LOCK + Vector3(cos(a), sin(a), 0) * Vault.PLUG + Vector3(0, 0, 8), Vector3(0, 0, 50), Color(1.0, 0.8, 0.4), 5, 70.0, 4.0, 1.2)
	if mission.held_at < INF and not mission.gone and mission.is_held():
		effects.sparks(_hold() * Vector3(0, 1.3, -0.7), Vector3.ZERO, Color(1.0, 0.8, 0.4), 2, 5.0, 0.05, 0.4)
