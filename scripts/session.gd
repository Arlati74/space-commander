class_name Session
extends Node3D
## One match or free flight: runs the rules at 60 Hz and shows the result.

signal finished(won: bool)

var settings: GameSettings
var arena: Arena
var camera: Camera3D
var sounds: Sounds
var pilot: Pilot
var controls: Controls
var duel: Duel
var foe_name := ""
var running := false
var next_gate := 0
var lap := -1.0
var ship_place := Transform3D.IDENTITY ## smoothed, for drawing
var _old_aims := {} ## shot speed -> aiming mark one step ago
var foe_place := Transform3D.IDENTITY
var fly: Callable ## tests put an AI in the player's seat with this

var _space: SpaceView
var _hud: Hud
var _ai: AiPilot
var _models: Array[ShipModel] = []
var _effects := Effects.new()
var _old: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D.IDENTITY]
var _shake := 0.0
var _sway := Vector3.ZERO
var _chase_rotation := Quaternion.IDENTITY
var _free_look := Vector2.ZERO


func _init(game_settings: GameSettings, world: Arena, view: SpaceView, eye: Camera3D, sound: Sounds, game_controls: Controls) -> void:
	settings = game_settings
	arena = world
	_space = view
	camera = eye
	sounds = sound
	controls = game_controls
	pilot = Pilot.new(settings, controls)
	add_child(_effects)


func set_hud(hud: Hud) -> void:
	_hud = hud


func begin(ship: String, guns: Array[String], foe_ship := "", skill := "") -> void:
	end()
	var practice := foe_ship == ""
	var foe := foe_ship if not practice else "skua"
	var foe_guns: Array[String] = []
	for slot in ShipStats.by_id(foe).gun_slots.size():
		# Paired guns, sometimes with a different one mixed in
		foe_guns.append("pulse" if slot % 3 == 0 else ["pulse", "repeater", "cannon"].pick_random())
	duel = Duel.new(arena, Fighter.new(ship, guns), Fighter.new(foe, foe_guns), randi() % 100000, practice)
	apply_settings()
	if not practice:
		_ai = AiPilot.new(skill, randi() % 100000)
		foe_name = AiPilot.SKILLS[skill].name
	_models = [ShipModel.new(duel.fighters[0].stats, guns, settings.skin(ship), true),
		ShipModel.new(duel.fighters[1].stats, foe_guns, Skins.RIVAL)]
	for m in _models:
		add_child(m)
	_space.show_arena(true)
	_space.show_gates(practice)
	_space.highlight_gate(0)
	next_gate = 0
	lap = -1.0
	pilot.coupled = true
	pilot.limiter = 1.0
	_new_round()
	apply_view()
	running = true


func end() -> void:
	running = false
	duel = null
	_ai = null
	for m in _models:
		m.queue_free()
	_models.clear()
	_effects.clear()
	sounds.set_engine(false)
	_hud.reset()


func apply_settings() -> void:
	apply_view()


func apply_view() -> void:
	if _models:
		_models[0].set_cockpit_view(settings.cockpit_view)


func gate_position() -> Vector3:
	return arena.gates[next_gate].origin


func look_around(relative: Vector2) -> void:
	_free_look = (_free_look + relative * 0.004).clamp(Vector2(-2.6, -1.2), Vector2(2.6, 1.2))


func toggle_coupled() -> void:
	pilot.coupled = not pilot.coupled
	_hud.toast("COUPLED: DRIFT IS CANCELLED" if pilot.coupled else "DECOUPLED: YOU KEEP DRIFTING")


func restart_flight() -> void:
	if duel.practice:
		duel.restart_round()
		next_gate = 0
		lap = -1.0
		_space.highlight_gate(0)
		_new_round()


func _physics_process(dt: float) -> void:
	if not running:
		return
	for i in 2:
		_old[i] = _place(i)
	_old_aims = _aims()
	var from := duel.fighters[0].flight.position
	duel.fighters[0].input = fly.call(duel, dt) if fly.is_valid() else pilot.sample(dt)
	if _ai:
		duel.fighters[1].input = _ai.think(duel, 1, dt)
	duel.step(dt)
	for event in duel.events:
		_show_event(event)
		if not running:
			return
	if duel.practice:
		_step_course(from, dt)


func _process(dt: float) -> void:
	if duel == null:
		return
	var live := dt if running else 0.0
	var t := Engine.get_physics_interpolation_fraction() if running else 1.0
	var places: Array[Transform3D] = []
	for i in 2:
		var now := _place(i)
		places.append(_old[i].interpolate_with(now, t))
		var f := duel.fighters[i]
		_models[i].visible = f.is_alive()
		_models[i].transform = places[i]
		_models[i].show_thrust(f.flight, live)
		_models[i].aim_guns(f.gimbals)
		_models[i].animate(live)
	ship_place = places[0]
	foe_place = places[1]
	_effects.draw_bolts(duel.shots, (1.0 - t) / Engine.physics_ticks_per_second)
	_effects.animate(live)
	if running:
		_place_camera(dt)
	_space.follow(camera.position, duel.fighters[0].flight.velocity if duel.fighters[0].is_alive() else Vector3.ZERO)
	var me := duel.fighters[0].flight
	sounds.set_engine(running and duel.fighters[0].is_alive(), clampf(me.acceleration.length() / me.stats.accel_forward, 0, 1), me.boosting, dt)


## Where the aiming mark for shots of this speed belongs in the picture being
## drawn, between two steps of the rules like the ships are. Null if nowhere.
func aim_point(shot_speed: float, t := Engine.get_physics_interpolation_fraction()) -> Variant:
	var now: Variant = _aim(shot_speed)
	var old: Variant = _old_aims.get(shot_speed)
	if now == null or old == null or not running:
		return now
	return (old as Vector3).lerp(now, t)


func _aim(shot_speed: float) -> Variant:
	if settings.pip == "lag":
		return Duel.lag_point(duel.fighters[0], duel.fighters[1], shot_speed)
	return Duel.lead_point(duel.fighters[0], duel.fighters[1], shot_speed)


func _aims() -> Dictionary:
	var out := {}
	for gun in duel.fighters[0].guns:
		var speed: float = Blaster.ALL[gun].speed
		if not out.has(speed):
			out[speed] = _aim(speed)
	return out


func _place(i: int) -> Transform3D:
	var ship := duel.fighters[i].flight
	return Transform3D(Basis(ship.rotation), ship.position)


func _new_round() -> void:
	for i in 2:
		_old[i] = _place(i)
	_old_aims.clear()
	_chase_rotation = duel.fighters[0].flight.rotation
	_effects.clear()
	_hud.reset()
	_shake = 0.0
	pilot.reset()


func _show_event(e: Dictionary) -> void:
	var ear := camera.position
	match e.type:
		"round":
			_new_round()
		"count":
			_hud.shout("%d" % e.left)
			sounds.play("count")
		"go":
			_hud.shout("FIGHT", Ui.ORANGE)
			sounds.play("go")
		"shot":
			_models[e.who].show_shot(e.slot)
			var away: float = 0.0 if e.who == 0 else maxf(ear.distance_to(foe_place.origin), 120.0)
			sounds.play(e.gun, away, randf_range(0.94, 1.06))
		"hit":
			_show_hit(e)
		"lock":
			if e.who == 0:
				_hud.lock_changed(e.on)
				if e.on:
					sounds.play("hit_confirm", 0.0, 0.7)
		"spark":
			if ear.distance_to(e.at) < 900.0:
				_effects.sparks(e.at, Vector3.ZERO, Color(0.8, 0.88, 0.95), 4, 25.0, 0.6, 0.5)
		"impact":
			if e.who == 0:
				_shake = clampf(e.speed / 90.0, 0.25, 1.0)
				controls.rumble(0.4, clampf(e.speed / 80.0, 0.2, 1.0), 0.25)
				if e.speed > Duel.SAFE_IMPACT:
					sounds.play("impact")
		"destroyed":
			var ship := duel.fighters[e.who].flight
			_effects.explode(ship.position, ship.velocity * 0.4, ship.stats.collision_radius)
			sounds.play("explosion", 0.0 if e.who == 0 else minf(ear.distance_to(ship.position), 500.0))
			if e.who == 1:
				_hud.hit_marker(true)
			else:
				controls.rumble(1.0, 1.0, 0.7)
		"round_over":
			var text: String = {0: "ROUND WON", 1: "ROUND LOST", -1: "DOUBLE KILL"}[e.winner]
			_hud.shout(text, {0: Ui.ORANGE, 1: Ui.RED, -1: Ui.WHITE}[e.winner], 2.6)
		"finished":
			running = false
			sounds.set_engine(false)
			sounds.play("win" if e.winner == 0 else "lose")
			finished.emit(e.winner == 0)


func _show_hit(e: Dictionary) -> void:
	var target := duel.fighters[e.who].flight
	var color := Color(0.4, 0.85, 1.0) if e.shielded else Color(1.0, 0.65, 0.2)
	if e.shielded:
		_models[e.who].show_shield_hit()
	if e.who == 0:
		_hud.hurt(-e.from)
		controls.rumble(0.25, 0.35, 0.12)
		_shake = maxf(_shake, 0.2 + Blaster.ALL[e.gun].damage * 0.013)
		sounds.play("shield_hit" if e.shielded else "hull_hit", 0.0, randf_range(0.9, 1.1))
		if settings.cockpit_view:
			return # sparks at the canopy would only blind the pilot
	else:
		_hud.hit_marker(false)
		sounds.play("hit_confirm", 0.0, 1.0 if e.shielded else 1.25)
	_effects.sparks(e.at, target.velocity, color, 5, 35.0, 0.45, 0.4)


func _step_course(from: Vector3, dt: float) -> void:
	if lap >= 0.0:
		lap += dt
	if not arena.passed_gate(next_gate, from, duel.fighters[0].flight.position):
		return
	sounds.play("ui_accept")
	if next_gate == 0:
		if lap > 0.0:
			var record := settings.best_lap <= 0.0 or lap < settings.best_lap
			_hud.toast(("NEW BEST  " if record else "LAP  ") + Hud.clock_text(lap), Ui.ORANGE, 3.0)
			if record:
				settings.best_lap = lap
				settings.save_file()
		lap = 0.0
	next_gate = (next_gate + 1) % arena.gates.size()
	_space.highlight_gate(next_gate)


func _place_camera(dt: float) -> void:
	_shake = move_toward(_shake, 0.0, dt * 2.0)
	var jolt := Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * _shake * _shake
	var me := duel.fighters[0]
	if not me.is_alive(): # watch the winner from where the ship was lost
		if duel.fighters[1].is_alive():
			var watch := camera.transform.looking_at(foe_place.origin, camera.basis.y)
			camera.transform = camera.transform.interpolate_with(watch, 1.0 - exp(-3.0 * dt)).orthonormalized()
		return
	if not controls.mouse_looking():
		# The stick holds the view to one side; letting go brings it back.
		var glance := controls.stick("look_left", "look_right", "look_up", "look_down") * Vector2(2.4, 1.1) * settings.look_sensitivity
		glance = glance.clamp(Vector2(-2.7, -1.3), Vector2(2.7, 1.3))
		_free_look = _free_look.lerp(glance, 1.0 - exp(-10.0 * settings.look_sensitivity * dt))
	var look := Basis.from_euler(Vector3(-_free_look.y, -_free_look.x, 0))
	if settings.cockpit_view:
		# The pilot's head lags a little behind the thrusters.
		_sway = _sway.lerp(-me.flight.acceleration * 0.0007, 1.0 - exp(-7.0 * dt))
		camera.transform = ship_place * Transform3D(look, me.stats.eye + _sway + jolt * 0.05)
	else:
		_chase_rotation = _chase_rotation.slerp(ship_place.basis.get_rotation_quaternion(), 1.0 - exp(-7.0 * dt)).normalized()
		var basis := Basis(_chase_rotation) * look
		camera.transform = Transform3D(basis, ship_place.origin + basis * (me.stats.chase + jolt * 0.8))
