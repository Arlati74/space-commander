class_name Boarding
extends Node3D
## The opening scene of a match: the ship waits on a launch deck at its real
## starting place, the pilot walks up and climbs in, and the camera follows into
## the seat. Everything is in the ship's own space, so this node sits where the
## ship does. Afterwards the deck falls away and this removes itself.

const WALK := 2.6 ## seconds each part takes
const CLIMB := 2.2
const ENTER := 1.5
const DIVE := 1.4
const CROUCHED := 0.24 ## parts of ENTER: lowest before the hop, feet off, in the seat
const PUSHED := 0.38
const LANDED := 0.82
const START_UP := 1.7
const SECONDS := WALK + CLIMB + ENTER + DIVE + START_UP
const INSIDE := WALK + CLIMB + ENTER + DIVE ## when the camera reaches the seat
const STEP := 0.72 ## metres
const RUNG := 0.3
const CLIMBED := 1.75 ## metres of ladder shown
const LENS := 52.0 ## field of view outside

## Outer edge of the hull beside the seat (x, y), height of the deck, and where
## the cradle holds the ship (mirrored).
const FIT := {
	"skua": {"flank": Vector2(0.95, 0.30), "deck": -3.0, "wide": 9.5, "from": -13.0, "to": 9.5, "holds": [Vector3(0.0, -1.15, -1.6), Vector3(2.5, -0.75, 3.0)]},
	"kestrel": {"flank": Vector2(1.40, 0.37), "deck": -3.5, "wide": 12.0, "from": -14.5, "to": 11.5, "holds": [Vector3(0.0, -1.7, -5.0), Vector3(2.5, -0.85, 2.5)]},
	"condor": {"flank": Vector2(2.20, 0.60), "deck": -4.6, "wide": 14.0, "from": -16.5, "to": 13.0, "holds": [Vector3(0.0, -2.2, -3.0), Vector3(4.6, -2.4, 5.0)]},
}

var time := 0.0
var inside := false ## the picture is the pilot's own from here on
var power := 0.0 ## how far the HUD has started up
var dark := 0.0 ## the moment the camera passes into the helmet
var view := Transform3D.IDENTITY ## the camera, in the ship's space
var lens := LENS
var leaving := false

var _stats: ShipStats
var _model: ShipModel
var _sounds: Sounds
var _settings: GameSettings
var _figure: PilotFigure
var _deck := Node3D.new()
var _seat: Vector3 ## the pilot's hips when seated
var _head: Vector3
var _top: Vector3 ## where the ladder meets the ship
var _up: Vector3 ## along the ladder
var _foot: Vector3 ## where the walk ends
var _start: Vector3 ## and where it begins
var _sill: float ## half the width of the opening
var _steps := 0
var _said := {}
var _fallen := 0.0


func _init(stats: ShipStats, skin: Dictionary, model: ShipModel, sounds: Sounds, settings: GameSettings) -> void:
	_stats = stats
	_model = model
	_sounds = sounds
	_settings = settings
	var fit: Dictionary = FIT[stats.id]
	var glass := ShipModel.canopy_size(stats.id, stats.eye.z)
	var back := ShipModel.decking(stats.id, stats.eye.z)
	_head = ShipModel.seat_head(stats)
	_seat = _head - Vector3(0, PilotFigure.HEAD, 0)
	_sill = glass.x * 0.5
	_top = Vector3(-_sill - 0.16, back + 0.08, stats.eye.z - 0.3)
	# Leaning far enough to clear the hull
	var lean: float = maxf(0.3, (fit.flank.x + 0.16 + _top.x) / (_top.y - fit.flank.y))
	_up = Vector3(lean, 1, 0).normalized()
	var base: Vector3 = _top - _up * ((_top.y - fit.deck) / _up.y)
	_foot = base - Vector3(0.42, 0, 0)
	_start = _foot + Vector3(-4.6, 0, -2.2)
	_figure = PilotFigure.new(skin.get("accent", ShipModel.ORANGE))
	add_child(_figure)
	add_child(_deck)
	_build_deck(fit, base)
	_model.set_cockpit_view(false)
	_model.open_canopy(1.0)
	advance(0.0)


## Jumps to the seat.
func skip() -> void:
	if time < INSIDE:
		time = INSIDE - 0.1


## Moves the scene on. False once the player should take over.
func advance(dt: float) -> bool:
	time += dt
	var t := time
	if t < WALK:
		_walk(t)
	elif t < WALK + CLIMB:
		_climb(t - WALK)
	else:
		_enter(minf((t - WALK - CLIMB) / ENTER, 1.0))
	_place_camera(t)
	dark = (1.0 - smoothstep(0.12, 0.34, INSIDE - t) if t < INSIDE else 1.0 - smoothstep(0.0, 0.25, t - INSIDE)) if _settings.cockpit_view else 0.0
	if t >= INSIDE and not inside:
		inside = true
		_figure.visible = not _settings.cockpit_view
		_model.set_cockpit_view(_settings.cockpit_view)
	var shut := clampf((t - INSIDE - 0.1) / 0.75, 0.0, 1.0)
	_model.open_canopy(1.0 - shut * shut * (3.0 - 2.0 * shut))
	power = clampf((t - INSIDE - 0.7) / 0.9, 0.0, 1.0)
	_model.warm_engines(power)
	_cue("canopy", INSIDE + 0.08)
	_cue("latch", INSIDE + 0.82)
	_cue("power", INSIDE + 0.6)
	return t < SECONDS


## Hands over: the deck lets go and drops out of sight.
func release() -> void:
	leaving = true
	_model.seal_canopy()
	_figure.visible = false


func _process(dt: float) -> void:
	if not leaving:
		return
	_fallen += dt
	_deck.position.y = -7.0 * _fallen * _fallen
	_deck.rotation.x = -0.05 * _fallen * _fallen
	if _fallen > 4.0:
		queue_free()


func _cue(sound: String, at: float) -> void:
	if time >= at and not _said.has(sound):
		_said[sound] = true
		match sound:
			"hop": _sounds.play("step", 0.0, 1.3)
			"landing": _sounds.play("step", 0.0, 0.7)
			_: _sounds.play(sound)


## Footsteps, as each foot comes down.
func _tread(gone: float, step: float, pitch: float) -> void:
	var count := floori(gone / step)
	if count != _steps:
		_steps = count
		_sounds.play("step", 0.0, pitch * randf_range(0.93, 1.07))


# The pilot -------------------------------------------------------------------------

func _walk(t: float) -> void:
	var way := (_foot - _start).normalized()
	var whole := _start.distance_to(_foot)
	# Steady, then slowing down to stop at the ladder
	var part := t / WALK
	var gone := whole * (part * 1.25 if part < 0.6 else 1.0 - pow((1.0 - part) / 0.4, 2.0) * 0.25)
	_tread(gone, STEP, 1.0)
	var pace := clampf((1.0 - part) / 0.25, 0.0, 1.0)
	var beat := gone / STEP * PI
	var turn := Basis.looking_at(way.slerp(Vector3.RIGHT, 1.0 - pace))
	var hips := Transform3D(turn * Basis(Vector3.RIGHT, -0.07 * pace), _start + way * gone
		+ Vector3(0, PilotFigure.HIP_HEIGHT - 0.05 * pace + 0.025 * cos(beat * 2.0) * pace, 0) + turn.x * sin(beat) * 0.03 * pace)
	var feet: Array[Transform3D] = []
	var hands: Array[Vector3] = []
	for side in 2:
		var out := turn.x * (-0.1 if side == 0 else 0.1)
		var s := PilotFigure.stride(gone, side, STEP)
		var spot := lerpf(gone, s.x, pace)
		feet.append(Transform3D(turn * Basis(Vector3.RIGHT, -0.5 * s.y * pace), _start + way * spot + out + Vector3(0, 0.13 * s.y * pace, 0)))
		var swing := (gone - s.x) * 0.55 * pace # each arm goes against its leg
		hands.append(hips * Vector3(-0.29 if side == 0 else 0.29, 0.0, -0.08) + way * swing + Vector3(0, absf(swing) * 0.25, 0))
	# Looks up at the seat on arriving
	var gaze := Basis.looking_at((_head - hips.origin - Vector3(0, PilotFigure.HEAD, 0)).normalized())
	_figure.pose(hips, feet, hands, turn.slerp(gaze, 0.35 + 0.4 * part))


## Along the ladder: `below` metres down from the top, `off` metres away from it.
func _rung(below: float, off: float, z: float) -> Vector3:
	return _top - _up * below + Vector3(-_up.y, _up.x, 0) * off + Vector3(0, 0, z)


func _ladder_hips(climbed: float) -> Transform3D:
	var below := CLIMBED + 0.5 - climbed
	return Transform3D(Basis.looking_at(Vector3(1, 0.0, 0)) * Basis(Vector3.RIGHT, -atan2(_up.x, _up.y) * 0.8), _rung(below - 0.80, 0.40, 0.0))


func _climb(t: float) -> void:
	var part := t / CLIMB
	var climbed := CLIMBED * (part - sin(part * TAU * 3.0) * 0.012)
	_tread(climbed + 20.0, RUNG, 1.5)
	var hips := _ladder_hips(climbed)
	hips.origin.z += sin(climbed / RUNG * PI) * 0.035
	var feet: Array[Transform3D] = []
	var hands: Array[Vector3] = []
	for side in 2:
		feet.append(_ladder_foot(climbed, side))
		hands.append(_ladder_hand(climbed, side))
	var gaze := Basis.looking_at((_head + Vector3(0, 0.4, 0) - hips * Vector3(0, PilotFigure.HEAD, 0)).normalized())
	_figure.pose(hips, feet, hands, hips.basis.slerp(gaze, 0.7))


func _ladder_foot(climbed: float, side: int) -> Transform3D:
	var s := PilotFigure.stride(climbed, side, RUNG)
	return Transform3D(Basis.looking_at(Vector3.RIGHT), _rung(CLIMBED + 0.5 - s.x, 0.12 + s.y * 0.1, -0.11 if side == 0 else 0.11))


func _ladder_hand(climbed: float, side: int) -> Vector3:
	var s := PilotFigure.stride(climbed, 1 - side, RUNG)
	return _rung(maxf(CLIMBED + 0.5 - s.x - 1.25, -0.12), 0.03 + s.y * 0.07, -0.21 if side == 0 else 0.21)


## A hop into the seat: crouch on the ladder, push off with both legs, tuck them
## up over the sill while turning to face ahead, and drop in.
func _enter(part: float) -> void:
	var stand := _ladder_hips(CLIMBED).origin
	var low := stand + Vector3(0.06, -0.17, 0)
	var off := stand + Vector3(0.22, 0.12, 0)
	var flown := clampf((part - PUSHED) / (LANDED - PUSHED), 0.0, 1.0)
	var settled := clampf((part - LANDED) / (1.0 - LANDED), 0.0, 1.0)
	var spot: Vector3
	if part < CROUCHED:
		spot = stand.lerp(low, smoothstep(0.0, CROUCHED, part))
	elif part < PUSHED:
		spot = low.lerp(off, pow((part - CROUCHED) / (PUSHED - CROUCHED), 2.0))
	else: # thrown: level speed stays the same, height is a parabola
		var peak := maxf(off.y + 0.2, _top.y + 0.60)
		var highest := sqrt(peak - off.y) / (sqrt(peak - off.y) + sqrt(peak - _seat.y))
		spot = off.lerp(_seat, flown)
		spot.y = peak - (peak - off.y) * pow((flown - highest) / highest, 2.0)
		spot.y -= 0.045 * sin(minf(settled / 0.7, 1.0) * PI) # the cushion gives
	if part >= PUSHED:
		_cue("hop", 0.0)
	if part >= LANDED:
		_cue("landing", 0.0)
	var turn := Basis.looking_at(Vector3.RIGHT).slerp(Basis.IDENTITY, smoothstep(PUSHED - 0.02, LANDED - 0.03, part))
	var lean := lerpf(-atan2(_up.x, _up.y) * 0.8, -0.65, smoothstep(0.0, CROUCHED, part))
	lean = lerpf(lean, -0.22, smoothstep(CROUCHED, PUSHED + 0.12, part))
	lean = lerpf(lean, 0.10, smoothstep(0.1, 1.0, settled)) - 0.12 * sin(settled * PI)
	var hips := Transform3D(turn * Basis(Vector3.RIGHT, lean), spot)
	var feet: Array[Transform3D] = []
	var hands: Array[Vector3] = []
	for side in 2:
		var out := -1.0 if side == 0 else 1.0
		var begun := _ladder_foot(CLIMBED, side)
		var tuck := spot + turn * Vector3(out * 0.12, -0.36, -0.38)
		var rest := _seat + Vector3(out * 0.12, -0.33, -0.70)
		var lifted := smoothstep(0.0, 0.42, flown - side * 0.04)
		var foot := begun.origin.lerp(tuck, lifted).lerp(rest, smoothstep(0.72, 1.0, flown))
		var sole := begun.basis.slerp(turn * Basis(Vector3.RIGHT, -0.25 * sin(flown * PI)), lifted)
		# A foot leaves the rung once its leg is straight
		var ankle := sole * Vector3(0, PilotFigure.ANKLE, 0.02)
		var hip := hips * Vector3(out * 0.09, -0.05, 0)
		foot = hip + (foot + ankle - hip).limit_length(PilotFigure.THIGH + PilotFigure.SHIN - 0.01) - ankle
		feet.append(Transform3D(sole, foot))
		# Hands press on the sill, spread for balance, then find the controls
		var sill := Vector3(-_sill + 0.02, _top.y + 0.06, _seat.z - 0.45) if side == 0 else Vector3(-_sill + 0.02, _top.y + 0.06, _seat.z + 0.05)
		var held := _ladder_hand(CLIMBED, side).lerp(sill, smoothstep(0.0, CROUCHED * 0.8, part))
		held = held.lerp(spot + turn * Vector3(out * 0.46, 0.34, -0.26), smoothstep(PUSHED - 0.04, PUSHED + 0.16, part))
		hands.append(held.lerp(_seat + Vector3(out * 0.24, 0.24, -0.36), smoothstep(LANDED - 0.08, 0.97, part)))
	var ahead := Basis.IDENTITY
	if part >= 1.0: # a last look at whoever is watching
		var seen := time - WALK - CLIMB - ENTER
		ahead = Basis(Vector3.UP, 0.75 * smoothstep(0.0, 0.3, seen) * (1.0 - smoothstep(0.75, 1.15, seen)))
	_figure.pose(hips, feet, hands, hips.basis.orthonormalized().slerp(ahead, smoothstep(0.5, 1.0, part)))


# The camera --------------------------------------------------------------------------

func _place_camera(t: float) -> void:
	if t < WALK: # behind the pilot, with the ship ahead
		var part := t / WALK
		var way := (_foot - _start).normalized()
		var pilot := _start.lerp(_foot, lerpf(part, smoothstep(0.0, 1.0, part), 0.5))
		var side := way.cross(Vector3.UP)
		_look(pilot - way * lerpf(2.9, 2.5, part) - side * lerpf(1.5, 0.9, part) + Vector3(0, lerpf(0.55, 1.15, part), 0),
			(pilot + Vector3(0, 0.75, 0)).lerp(_head, lerpf(0.50, 0.30, part)))
		lens = LENS
		return
	var first := _top + Vector3(-1.9, 0.15, -2.7)
	var second := _head + Vector3(-1.25, 1.0, -2.5)
	var seen := t - WALK
	if seen < CLIMB + ENTER: # beside the ladder, rising to look into the seat
		var part := smoothstep(0.0, 1.0, seen / (CLIMB + ENTER))
		var aim := (_top + Vector3(-0.25, 0.1, 0)).lerp(_head - Vector3(0, 0.12, 0), part) + Vector3(0, 0.42 * sin(part * PI), 0) # up with the pilot
		var hop := pow(cos(clampf((seen - CLIMB - ENTER * 0.55) / (ENTER * 0.45), -1.0, 1.0) * PI * 0.5), 2.0) # up and wider for the hop
		_look(first.lerp(second, part), aim + Vector3(0, 0.34 * hop, 0))
		lens = LENS + 6.0 * hop
		return
	var dive := smoothstep(0.0, 1.0, minf((seen - CLIMB - ENTER) / DIVE, 1.0))
	if _settings.cockpit_view: # round to the pilot's side and in through the helmet
		if t >= INSIDE:
			view = Transform3D(Basis.IDENTITY, _stats.eye)
			var settle := clampf((t - INSIDE) / 0.8, 0.0, 1.0)
			view.basis = Basis(Vector3.RIGHT, 0.22 * sin(settle * PI) * (1.0 - settle * 0.5)) # eyes follow the canopy down
			var knock := t - INSIDE - 0.82
			if knock > 0.0:
				view.origin.y += -0.02 * exp(-knock * 9.0) * cos(knock * 40.0)
		else:
			var spot := second.bezier_interpolate(_head + Vector3(-1.9, 0.75, -1.1), _head + Vector3(-1.0, 0.2, 0.35), _head, dive)
			var look := Vector3(0, 0, -1.0) * smoothstep(0.35, 0.95, dive) * 3.0
			_look(spot, _head + look)
	else: # back out and round behind the ship
		var chase := _stats.chase
		var out := smoothstep(0.0, 1.0, clampf((seen - CLIMB - ENTER) / (DIVE + START_UP * 0.75), 0.0, 1.0))
		var spot := second.bezier_interpolate(second + Vector3(-chase.z * 0.35, 1.5, 0), Vector3(-chase.z * 0.55, chase.y, chase.z * 0.7), chase, out)
		var straight := Basis.looking_at((_head - second).normalized()).slerp(Basis.IDENTITY, out)
		_look(spot, _head.lerp(Vector3(0, chase.y * 0.4, -10.0), out))
		view.basis = view.basis.slerp(straight, smoothstep(0.7, 1.0, out)).orthonormalized()
		dive = out
	lens = lerpf(LENS, _settings.fov, dive)


func _look(from: Vector3, at: Vector3) -> void:
	view = Transform3D(Basis.looking_at(at - from), from)


# The deck ------------------------------------------------------------------------------

func _build_deck(fit: Dictionary, base: Vector3) -> void:
	var floor_color := Color(0.30, 0.37, 0.50)
	var side_color := Color(0.18, 0.23, 0.33)
	var plate := Color(0.37, 0.45, 0.60)
	var steel := Color(0.55, 0.63, 0.75)
	var amber := ShipModel.ORANGE
	var y: float = fit.deck
	var w: float = fit.wide
	var a: float = fit.from
	var b: float = fit.to
	var outline := func(grow: float, at: float) -> PackedVector3Array:
		var x := w + grow
		var c := 3.0
		return PackedVector3Array([Vector3(-x + c, at, a - grow), Vector3(x - c, at, a - grow), Vector3(x, at, a - grow + c), Vector3(x, at, b + grow - c),
			Vector3(x - c, at, b + grow), Vector3(-x + c, at, b + grow), Vector3(-x, at, b + grow - c), Vector3(-x, at, a - grow + c)])
	var k := MeshKit.new()
	k.loft([outline.call(0.0, y), outline.call(0.3, y - 0.45)], floor_color)
	k.loft([outline.call(0.3, y - 0.45), outline.call(-2.5, y - 2.2)], side_color)
	k.loft([outline.call(0.32, y - 0.38), outline.call(0.32, y - 0.26)], amber, true, true, true)
	var box := func(at: Vector3, size: Vector3, color: Color, lit := false) -> void:
		k.box(Transform3D(Basis.IDENTITY, at), size, color, lit)
	# Plates, and lights along the way out
	k.mirror = true
	for n in 4:
		var z := lerpf(a + 2.6, b - 2.6, (n + 0.5) / 4.0)
		box.call(Vector3(w * 0.72, y + 0.01, z), Vector3(w * 0.42, 0.05, (b - a - 5.2) / 4.0 - 0.25), plate if n % 2 else floor_color.lerp(plate, 0.5))
	for n in 7:
		box.call(Vector3(w * 0.44, y + 0.03, lerpf(a + 1.0, b - 1.5, n / 6.0)), Vector3(0.14, 0.06, 0.7), ShipModel.FIRE, true)
	k.mirror = false
	# Lines painted to the ladder
	var way := (_foot - _start).normalized()
	for n in 6:
		var spot := _start + way * (n * 0.9 - 0.2)
		k.box(Transform3D(Basis.looking_at(way), Vector3(spot.x, y + 0.045, spot.z)), Vector3(0.9, 0.02, 0.16), amber)
	# The cradle under the ship
	k.mirror = true
	for hold: Vector3 in fit.holds:
		var under := Vector3(hold.x, y, hold.z + 0.5)
		k.beam(under, hold, 0.34, steel)
		box.call(hold + Vector3(0, -0.02, 0), Vector3(0.7, 0.16, 1.1), amber)
		box.call(Vector3(under.x, y + 0.1, under.z), Vector3(1.1, 0.22, 1.4), side_color)
	k.mirror = false
	# The ladder
	for side: float in [-0.26, 0.26]:
		var rail := Vector3(0, 0, _top.z + side)
		k.beam(Vector3(base.x, base.y, 0) + rail, Vector3(_top.x, _top.y, 0) + _up * 0.05 + rail, 0.07, amber)
	var length := base.distance_to(_top)
	for n in range(1, int(length / RUNG) + 1):
		var spot := _top - _up * ((n - 0.5) * RUNG)
		box.call(spot, Vector3(0.10, 0.045, 0.5), steel)
	box.call(Vector3(base.x - 0.1, y + 0.08, _top.z), Vector3(0.7, 0.16, 0.9), side_color)
	# Gear at the edges: a light mast on each corner, crates and a fuel tank
	k.mirror = true
	for z: float in [a + 3.6, b - 3.4]:
		k.beam(Vector3(w - 0.7, y, z), Vector3(w - 0.7, y + 4.2, z), 0.22, steel)
		k.beam(Vector3(w - 0.7, y + 4.1, z), Vector3(w - 1.7, y + 4.4, z), 0.18, steel)
		box.call(Vector3(w - 1.7, y + 4.3, z), Vector3(0.8, 0.12, 0.5), ShipModel.FIRE, true)
	k.mirror = false
	box.call(Vector3(w - 1.8, y + 0.55, a + 6.2), Vector3(1.3, 1.1, 1.3), amber)
	box.call(Vector3(w - 1.9, y + 0.45, a + 7.7), Vector3(1.0, 0.9, 1.1), side_color)
	box.call(Vector3(w - 1.8, y + 1.4, a + 6.3), Vector3(0.8, 0.6, 0.8), plate)
	k.loft([MeshKit.ring(b - 7.4, w - 1.9, y + 0.95, 1.5, 1.5), MeshKit.ring(b - 4.6, w - 1.9, y + 0.95, 1.5, 1.5)], steel)
	k.loft([MeshKit.ring(b - 6.3, w - 1.9, y + 0.95, 1.56, 1.56), MeshKit.ring(b - 5.8, w - 1.9, y + 0.95, 1.56, 1.56)], amber)
	# A wall that takes the blast
	k.slab(PackedVector3Array([Vector3(-w + 3.5, y, b - 0.4), Vector3(w - 3.5, y, b - 0.4), Vector3(w - 4.5, y + 3.6, b + 0.5), Vector3(-w + 4.5, y + 3.6, b + 0.5)]), Vector3(0, 0.25, -1).normalized(), 0.3, side_color)
	for n in 5:
		var x := lerpf(-w + 5.0, w - 5.0, n / 4.0)
		k.beam(Vector3(x, y, b - 0.75), Vector3(x * 0.95, y + 3.5, b + 0.15), 0.16, amber if n % 2 else steel)
	var node := MeshInstance3D.new()
	node.mesh = k.commit()
	node.material_override = Style.hull(0.35, Color.WHITE, 8.0, 1.3)
	_deck.add_child(node)
	var lamp := OmniLight3D.new()
	lamp.position = _top + Vector3(-2.5, 1.6, -2.0)
	lamp.light_color = Color(1.0, 0.93, 0.82)
	lamp.light_energy = 1.6
	lamp.omni_range = 9.0
	_deck.add_child(lamp)
	var glow := OmniLight3D.new() # inside the cockpit
	glow.position = _head + Vector3(0, 0.25, -0.45)
	glow.light_color = Color(0.85, 0.95, 1.0)
	glow.light_energy = 1.3
	glow.omni_range = 2.2
	_deck.add_child(glow)
