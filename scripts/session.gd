class_name Session
extends Node3D
## One match or free flight: runs the rules at 60 Hz and shows the result. The
## match may be played here alone, hosted here for others, or hosted elsewhere.

signal finished(won: bool)

const CORRECTION_FADE := 0.86 ## per tick, how much of a network correction still shows
const FAR_OUT := 4000.0 ## metres from zero where the endless land is moved back
const LOW := 120.0 ## metres above the ground that still count as low
const WRECK_SECONDS := 1.5 ## before a new start after hitting the ground
const WATCH_AWAY := Vector3(0, 6, 26)

var settings: GameSettings
var world: World
var camera: Camera3D
var sounds: Sounds
var pilot: Pilot
var controls: Controls
var net: Net
var duel: Duel
var me := 0 ## the fighter flown here
var running := false
var online := false
var menu_open := false ## online the match goes on behind the menu
var next_gate := 0
var lap := -1.0
var land: Surface ## when flying low over a planet, else null
var run := 0.0 ## metres flown low since the last crash
var low := LowRun.new() ## points for daring, while flying low
var turrets := Turrets.new() ## what shoots at whoever flies low over the battle station
var places: Array[Transform3D] = [] ## every ship, smoothed for drawing
var watching := -1 ## a team mate to follow after being shot down
var boarding: Boarding ## the opening scene, while it lasts
var fly: Callable ## tests put an AI in the player's seat with this

var _hud: Hud
var _ais := {} ## fighter -> AiPilot
var _ids: Array[int] = [] ## fighter -> the network id of its player, 0 for none
var _leavers: Array[int] = []
var _round := 0
var _models: Array[ShipModel] = []
var _effects := Effects.new()
var _old: Array[Transform3D] = []
var _old_aims := {} ## shot speed -> aiming mark one step ago
var _slips: Array[Vector3] = [] ## what is left of network corrections: position
var _twists: Array[Quaternion] = [] ## and rotation
var _wreck_left := 0.0
var _shake := 0.0
var _sway := Vector3.ZERO
var _chase_rotation := Quaternion.IDENTITY
var _free_look := Vector2.ZERO


func _init(game_settings: GameSettings, maps: World, eye: Camera3D, sound: Sounds, game_controls: Controls, network: Net) -> void:
	settings = game_settings
	world = maps
	camera = eye
	sounds = sound
	controls = game_controls
	net = network
	pilot = Pilot.new(settings, controls)
	add_child(_effects)
	net.news.connect(_hear_news)
	net.player_left.connect(func(id: int) -> void:
		if duel and online and _ids.has(id):
			_leavers.append(_ids.find(id)))


func set_hud(hud: Hud) -> void:
	_hud = hud


func mine() -> Fighter:
	return duel.fighters[me]


## A duel with the AI, or free flight when `foe_ship` is empty.
func begin(ship: String, guns: Array[String], foe_ship := "", skill := "", map := "relay", scene := false) -> void:
	end()
	world.use(map)
	var everyone: Array[Fighter] = [Fighter.new(ship, guns, 0, settings.username)]
	everyone[0].skin = settings.skins[ship]
	if foe_ship != "":
		var foe_guns: Array[String] = []
		for slot in ShipStats.by_id(foe_ship).gun_slots.size():
			# Paired guns, sometimes with a different one mixed in
			foe_guns.append("pulse" if slot % 3 == 0 else ["pulse", "repeater", "cannon"].pick_random())
		everyone.append(Fighter.new(foe_ship, foe_guns, 1, AiPilot.SKILLS[skill].name))
		everyone[1].skin = "rival"
		_ais[1] = AiPilot.new(skill, randi() % 100000)
	land = world.arena as Surface
	if land:
		everyone[0].retune(Surface.tuned(ship))
	var match_up := Duel.new(world.arena, everyone, randi(), foe_ship == "")
	match_up.wreck_speed = Surface.CRASH if land else 0.0
	_start(match_up, 0, scene)
	if land and not scene:
		_hud.toast(Planets.title(land.planet), Ui.WHITE, 3.0)


## A match from a lobby, hosted here or elsewhere. See Net.start_match for `spec`.
func begin_online(spec: Dictionary) -> void:
	end()
	world.use(spec.map)
	var everyone: Array[Fighter] = []
	var seat := 0
	for i in spec.fighters.size():
		var who: Dictionary = spec.fighters[i]
		var guns: Array[String] = []
		guns.assign(who.guns)
		everyone.append(Fighter.new(who.ship, guns, who.team, who.name))
		everyone[i].skin = who.skin
		_ids.append(who.id)
		if who.id == net.my_id:
			seat = i
		elif who.id == 0 and net.is_host():
			_ais[i] = AiPilot.new(spec.fill, randi() % 100000)
	var match_up := Duel.new(world.arena, everyone, spec.seed)
	match_up.wins = spec.wins
	online = true
	if not net.is_host():
		match_up.predicting = seat
	# The host leaves time for the opening scene, or not.
	var opening: Variant = spec.get("opening")
	var scene: bool = opening is float and opening >= Boarding.SECONDS
	if scene:
		match_up.phase_left += minf(opening, 20.0)
	_start(match_up, seat, scene)


func _start(match_up: Duel, seat: int, scene: bool) -> void:
	duel = match_up
	me = seat
	for i in duel.fighters.size():
		var f := duel.fighters[i]
		_models.append(ShipModel.new(f.stats, f.guns, Skins.RIVAL if f.skin == "rival" else Skins.find(f.stats.id, f.skin), i == me))
		add_child(_models[i])
	_old.resize(duel.fighters.size())
	places.resize(duel.fighters.size())
	_slips.resize(duel.fighters.size())
	_twists.resize(duel.fighters.size())
	world.view.show_arena(true)
	world.view.show_gates(duel.practice)
	world.view.highlight_gate(0)
	next_gate = 0
	lap = -1.0
	run = 0.0
	low.reset()
	_rearm()
	pilot.coupled = true
	pilot.limiter = 1.0
	_round = 0
	_new_round()
	apply_view()
	if scene:
		var f := mine()
		boarding = Boarding.new(f.stats, Skins.find(f.stats.id, f.skin), _models[me], sounds, settings)
		boarding.transform = places[me]
		add_child(boarding)
	menu_open = false
	running = true


func end() -> void:
	_keep_run()
	land = null
	running = false
	online = false
	menu_open = false
	duel = null
	boarding = null
	for scene in get_children():
		if scene is Boarding: # also a deck still falling
			scene.queue_free()
	_ais.clear()
	_ids.clear()
	_leavers.clear()
	for m in _models:
		m.queue_free()
	_models.clear()
	places.clear()
	_effects.clear()
	sounds.set_engine(false)
	_hud.reset()


func apply_view() -> void:
	if _models and boarding == null:
		_models[me].set_cockpit_view(settings.cockpit_view)


## Straight to the seat.
func skip_boarding() -> void:
	if boarding and boarding.time > 0.5: # not with the press that started the match
		boarding.skip()


func _finish_boarding() -> void:
	boarding.release()
	boarding = null
	camera.fov = settings.fov
	_chase_rotation = places[me].basis.get_rotation_quaternion()
	_free_look = Vector2.ZERO
	_sway = Vector3.ZERO
	pilot.reset()
	apply_view()
	if online:
		net.say_ready()
	if land: # thrown off the deck
		_shake = 0.5
		_hud.toast(Planets.title(land.planet), Ui.WHITE, 3.0)
		sounds.play("impact", 0.0, 0.7)


## Every turret is whole again.
func _rearm() -> void:
	turrets.reset()
	if land is Station:
		land.broken.clear()


func gate_position() -> Vector3:
	return world.arena.gates[next_gate].origin


func look_around(relative: Vector2) -> void:
	_free_look = (_free_look + relative * 0.004).clamp(Vector2(-2.6, -1.2), Vector2(2.6, 1.2))


func toggle_coupled() -> void:
	pilot.coupled = not pilot.coupled
	_hud.toast("COUPLED: DRIFT IS CANCELLED" if pilot.coupled else "DECOUPLED: YOU KEEP DRIFTING")


## Turns to the enemy nearest the crosshair, or to the next one if that is
## already the target. Shot down, it changes who the camera follows.
func next_target() -> void:
	if duel.practice:
		return
	if not mine().is_alive():
		_watch_next()
		return
	var choice := duel.pick_target(me)
	if choice == mine().target:
		choice = duel.pick_target(me, choice)
	if choice >= 0:
		pilot.target = choice


func restart_flight() -> void:
	if duel.practice:
		if land:
			_keep_run()
			land.spawn = land.start_near(mine().flight.position)
			_rearm()
		duel.restart_round()
		next_gate = 0
		lap = -1.0
		world.view.highlight_gate(0)
		_new_round()


# Stepping -------------------------------------------------------------------------

func _physics_process(dt: float) -> void:
	if not running:
		return
	if duel.predicting >= 0:
		net.poll()
		if not running:
			return # the connection just closed
	if boarding and not online:
		return # the match waits
	for i in duel.fighters.size():
		_slips[i] *= CORRECTION_FADE
		_twists[i] = _twists[i].slerp(Quaternion.IDENTITY, 1.0 - CORRECTION_FADE)
		_old[i] = _place(i)
	_old_aims = _aims()
	if duel.predicting >= 0:
		_step_copy(dt)
	else:
		_step_match(dt)


## The match is decided here.
func _step_match(dt: float) -> void:
	var from := mine().flight.position
	for i in duel.fighters.size():
		if i == me:
			duel.fighters[i].input = _command(dt)
		elif _ais.has(i):
			duel.fighters[i].input = _ais[i].think(duel, i, dt)
		elif online:
			duel.fighters[i].input = net.next_input(_ids[i])
	if online and boarding == null and duel.phase == Duel.Phase.COUNTDOWN and duel.phase_left > Duel.COUNTDOWN and net.all_ready():
		duel.phase_left = Duel.COUNTDOWN + dt
	Solid.clock += dt
	duel.step(dt)
	for who in _leavers:
		_hud.feed("%s LEFT" % duel.fighters[who].title.to_upper(), Ui.DIM)
		duel.remove(who)
	_leavers.clear()
	if online:
		net.share(duel, _ids)
	for event in duel.events:
		_show_event(event)
		if not running:
			return
	if land is Station:
		for event in turrets.step(duel, me, land, dt):
			_show_event(event)
	if land:
		_step_low(from, dt)
	elif duel.practice:
		_step_course(from, dt)


## The match is decided by the host. Fly ahead of its news, and slide smoothly to
## the true places when a guess was off.
func _step_copy(dt: float) -> void:
	var shown: Array[Transform3D] = []
	for i in duel.fighters.size():
		shown.append(_place(i))
	if net.correct(duel):
		if duel.round_index != _round:
			_round = duel.round_index
			_new_round()
		else:
			for i in duel.fighters.size():
				var s := duel.fighters[i].flight
				_slips[i] = shown[i].origin - s.position
				_twists[i] = (shown[i].basis.get_rotation_quaternion() * s.rotation.inverse()).normalized()
				if _slips[i].length() > 60.0:
					_slips[i] = Vector3.ZERO
					_twists[i] = Quaternion.IDENTITY
	for e in net.take_shots():
		if e.who != me and e.who < duel.fighters.size() and e.slot < duel.fighters[e.who].guns.size():
			duel.add_shots(e.who, e.slot, e.count, e.from, e.aim, e.drift, net.ahead())
			e.gun = duel.fighters[e.who].guns[e.slot]
			_show_event(e)
	var input := Wire.rounded(_command(dt))
	mine().input = input
	net.send_input(input)
	duel.predict(dt)
	for event in duel.events:
		_show_event(event)


func _command(dt: float) -> ShipInput:
	if fly.is_valid():
		return fly.call(duel, dt)
	var input := pilot.sample(dt)
	if menu_open or boarding:
		input = ShipInput.new()
	input.target = pilot.target
	return input


## What the host says happened.
func _hear_news(events: Array) -> void:
	if duel == null or duel.predicting < 0 or not running:
		return
	for e: Variant in events:
		if not e is Dictionary or not e.get("type") is String:
			continue
		var fits := true
		for key: String in ["who", "by"]: # numbers of fighters
			fits = fits and (not e.has(key) or e[key] is int and e[key] >= (0 if key == "who" else -1) and e[key] < duel.fighters.size())
		if not fits:
			continue
		if e.type == "finished":
			duel.phase = Duel.Phase.FINISHED
			Net.set_totals(duel, e.get("totals"))
		_show_event(e)
		if not running:
			return


func _process(dt: float) -> void:
	if duel == null:
		return
	var live := dt if running else 0.0
	var t := Engine.get_physics_interpolation_fraction() if running else 1.0
	for i in duel.fighters.size():
		var f := duel.fighters[i]
		places[i] = _old[i].interpolate_with(_place(i), t)
		_models[i].visible = f.is_alive()
		_models[i].transform = places[i]
		if i != me or boarding == null:
			_models[i].show_thrust(f.flight, live)
		_models[i].aim_guns(f.gimbals)
		_models[i].animate(live)
	_effects.draw_bolts(duel.shots + turrets.bolts, (1.0 - t) / Engine.physics_ticks_per_second)
	_effects.animate(live)
	if boarding:
		var late := duel.phase != Duel.Phase.COUNTDOWN or duel.phase_left < 1.0
		if running and (not boarding.advance(dt) or online and late):
			_finish_boarding()
	if boarding:
		if running:
			camera.transform = places[me] * boarding.view
			camera.fov = boarding.lens
	elif running:
		_place_camera(dt)
	var flight := mine().flight
	if world.view is StationView:
		world.view.turrets = turrets
	world.view.follow(camera.position, flight.velocity if mine().is_alive() and boarding == null else Vector3.ZERO)
	var engines := boarding == null or boarding.power > 0.0
	sounds.set_engine(running and mine().is_alive() and engines, clampf(flight.acceleration.length() / flight.stats.accel_forward, 0, 1), flight.boosting, dt)


## Where the aiming mark for shots of this speed belongs in the picture being
## drawn, between two steps of the rules like the ships are. Null if nowhere.
func aim_point(shot_speed: float, t := Engine.get_physics_interpolation_fraction()) -> Variant:
	var now: Variant = _aim(shot_speed)
	var old: Variant = _old_aims.get(shot_speed)
	if now == null or old == null or not running:
		return now
	return (old as Vector3).lerp(now, t)


func _aim(shot_speed: float) -> Variant:
	var foe := duel.foe_of(me)
	if foe == null:
		return null
	if settings.pip == "lag":
		return Duel.lag_point(mine(), foe, shot_speed)
	return Duel.lead_point(mine(), foe, shot_speed)


func _aims() -> Dictionary:
	var out := {}
	for gun in mine().guns:
		var speed: float = Blaster.ALL[gun].speed
		if not out.has(speed):
			out[speed] = _aim(speed)
	return out


func _place(i: int) -> Transform3D:
	var ship := duel.fighters[i].flight
	return Transform3D(Basis((_twists[i] * ship.rotation).normalized()), ship.position + _slips[i])


func _new_round() -> void:
	if land: # already moving, instead of hanging in the air
		mine().flight.velocity = mine().flight.forward() * mine().stats.cruise_speed * 0.6
	_slips.fill(Vector3.ZERO)
	_twists.fill(Quaternion.IDENTITY)
	for i in duel.fighters.size():
		_old[i] = _place(i)
		places[i] = _old[i]
	_old_aims.clear()
	_chase_rotation = mine().flight.rotation
	watching = -1
	_effects.clear()
	_hud.reset()
	_shake = 0.0
	pilot.reset()


# Showing what happened ---------------------------------------------------------------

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
			var away: float = 0.0 if e.who == me else maxf(ear.distance_to(places[e.who].origin), 120.0)
			sounds.play(e.gun, away, randf_range(0.94, 1.06))
		"hit":
			_show_hit(e)
		"lock":
			if e.who == me:
				_hud.lock_changed(e.on)
				if e.on:
					sounds.play("hit_confirm", 0.0, 0.7)
		"spark":
			if ear.distance_to(e.at) < 900.0:
				_effects.sparks(e.at, Vector3.ZERO, Color(0.8, 0.88, 0.95), 4, 25.0, 0.6, 0.5)
		"impact":
			if e.who == me:
				low.bumped()
				_shake = clampf(e.speed / 90.0, 0.25, 1.0)
				controls.rumble(0.4, clampf(e.speed / 80.0, 0.2, 1.0), 0.25)
				if e.speed > Duel.SAFE_IMPACT:
					sounds.play("impact")
		"destroyed":
			var ship := duel.fighters[e.who].flight
			duel.fighters[e.who].hull = 0.0
			_effects.explode(ship.position, ship.velocity * 0.4, ship.stats.collision_radius)
			sounds.play("explosion", 0.0 if e.who == me else minf(ear.distance_to(ship.position), 500.0))
			if e.by == me:
				_hud.hit_marker(true)
			if e.who == me:
				controls.rumble(1.0, 1.0, 0.7)
				_watch_next()
			_tell_loss(e.who, e.by)
			if land:
				_wreck_left = WRECK_SECONDS
				low.crash()
				var record := run > settings.best_run and run > 500.0
				var high := roundi(low.score) > settings.best_score and low.score > 500.0
				var text := ("NEW BEST RUN  %.1f KM" if record else "SHOT DOWN AFTER %.1f KM" if e.get("shot") else "CRASHED AFTER %.1f KM") % (run / 1000.0)
				if high:
					text += "   -   NEW BEST SCORE  %d" % roundi(low.score)
				_hud.toast(text, Ui.ORANGE if record or high else Ui.RED, WRECK_SECONDS)
		"watched":
			sounds.play("alarm")
		"locked":
			sounds.play("locked")
			controls.rumble(0.3, 0.2, 0.2)
		"turret_shot":
			sounds.play("turret", ear.distance_to(e.at) * 0.4, randf_range(0.94, 1.06))
			_effects.sparks(e.at, Vector3.ZERO, Color(0.5, 1.0, 0.45), 4, 40.0, 1.0, 0.25)
		"chipped":
			_hud.hit_marker(false)
			sounds.play("hit_confirm")
			_effects.sparks(e.at, Vector3.ZERO, Color(1.0, 0.65, 0.2), 6, 40.0, 0.8, 0.5)
		"broken":
			_hud.hit_marker(true)
			_effects.explode(e.at, Vector3.ZERO, 16.0 if e.port else 9.0)
			sounds.play("explosion", ear.distance_to(e.at) * 0.4, 0.8 if e.port else 1.1)
			var prize := low.prize("port" if e.port else "turret", e.points, mine().flight.velocity.length())
			_hud.trick(prize.kind, prize.points, prize.combo, prize.rush)
			sounds.play("combo", 0.0, 1.5 if e.port else 1.2)
		"round_over":
			var won: bool = e.winner == mine().team
			_hud.shout("DOUBLE KILL" if e.winner < 0 else "ROUND WON" if won else "ROUND LOST", Ui.WHITE if e.winner < 0 else Ui.ORANGE if won else Ui.RED, 2.6)
		"finished":
			running = false
			sounds.set_engine(false)
			sounds.play("win" if e.winner == mine().team else "lose")
			finished.emit(e.winner == mine().team)


## One line in the corner when a match has more than two ships.
func _tell_loss(who: int, by: int) -> void:
	if duel.fighters.size() < 3:
		return
	var lost := duel.fighters[who]
	var text := "%s CRASHED" % lost.title if by < 0 else "%s  >  %s" % [duel.fighters[by].title, lost.title]
	_hud.feed(text.to_upper(), Ui.RED if lost.team == mine().team else Ui.ICE)


func _show_hit(e: Dictionary) -> void:
	var target := duel.fighters[e.who].flight
	var color := Color(0.4, 0.85, 1.0) if e.shielded else Color(1.0, 0.65, 0.2)
	if e.shielded:
		_models[e.who].show_shield_hit()
	if e.who == me:
		_hud.hurt(-e.from)
		controls.rumble(0.25, 0.35, 0.12)
		_shake = maxf(_shake, 0.2 + Blaster.ALL[e.gun].damage * 0.013)
		sounds.play("shield_hit" if e.shielded else "hull_hit", 0.0, randf_range(0.9, 1.1))
		if settings.cockpit_view:
			return # sparks at the canopy would only blind the pilot
	elif e.by == me:
		_hud.hit_marker(false)
		sounds.play("hit_confirm", 0.0, 1.0 if e.shielded else 1.25)
	_effects.sparks(e.at, target.velocity, color, 5, 35.0, 0.45, 0.4)


func _step_low(from: Vector3, dt: float) -> void:
	if not mine().is_alive():
		_wreck_left -= dt
		if _wreck_left <= 0.0:
			restart_flight()
		return
	var ship := mine().flight
	if land.in_canyon(ship.position) or land.above_ground(ship.position) < LOW:
		run += Vector2(ship.position.x - from.x, ship.position.z - from.z).length()
	for trick in low.step(from, ship.position, land, ship.stats.collision_radius, dt, ship.stats.cruise_speed, ship.stats.boost_speed):
		_cheer(trick)
	_effects.kick_up(land, ship, dt)
	if Vector2(ship.position.x, ship.position.z).length() > FAR_OUT:
		var by := -land.recentre(ship.position)
		ship.position += by
		_old[me].origin += by
		places[me].origin += by
		camera.position += by
		for shot in duel.shots:
			shot.position += by
		_effects.shift(by)
		turrets.shift(by)


## A trick pays off: say so, and let the pilot feel the air go by.
func _cheer(trick: Dictionary) -> void:
	var close: float = trick.closeness
	_hud.trick(trick.kind, trick.points, trick.combo, trick.rush)
	# Farther away is quieter; a tighter pass rushes past faster.
	sounds.play("whoosh", (1.0 - close) * 350.0, lerpf(0.85, 1.2, close) * randf_range(0.96, 1.04))
	if trick.combo > 1:
		sounds.play("combo", 0.0, pow(2.0, (trick.combo - 2) / 6.0))
	controls.rumble(0.2 + 0.4 * close, 0.1 + 0.25 * close, 0.16)
	_shake = maxf(_shake, 0.18 + 0.22 * close + 0.1 * trick.rush)


## Ends a low run, and remembers its length and score if they were the best.
func _keep_run() -> void:
	if land and (run > settings.best_run or roundi(low.score) > settings.best_score):
		settings.best_run = maxf(settings.best_run, run)
		settings.best_score = maxi(settings.best_score, roundi(low.score))
		settings.save_file()
	run = 0.0
	low.reset()


func _step_course(from: Vector3, dt: float) -> void:
	if lap >= 0.0:
		lap += dt
	if not world.arena.passed_gate(next_gate, from, mine().flight.position):
		return
	sounds.play("ui_accept")
	if next_gate == 0:
		if lap > 0.0:
			var record := settings.best_lap(world.arena.map) <= 0.0 or lap < settings.best_lap(world.arena.map)
			_hud.toast(("NEW BEST  " if record else "LAP  ") + Hud.clock_text(lap), Ui.ORANGE, 3.0)
			if record:
				settings.best_laps[world.arena.map] = lap
				settings.save_file()
		lap = 0.0
	next_gate = (next_gate + 1) % world.arena.gates.size()
	world.view.highlight_gate(next_gate)


func _watch_next() -> void:
	var count := duel.fighters.size()
	for n in range(1, count + 1):
		var i := (maxi(watching, me) + n) % count
		if i != me and duel.fighters[i].team == mine().team and duel.fighters[i].is_alive():
			watching = i
			return
	watching = -1


## After being shot down: behind a team mate if one is left, else look at an enemy.
func _watch(dt: float) -> void:
	if land:
		var wreck := places[me].origin
		var away := (camera.position - wreck + Vector3(0, 8, 0)).normalized()
		var stand := wreck + Vector3(away.x, maxf(away.y, 0.45), away.z).normalized() * 75.0
		stand.y = maxf(stand.y, land.ground(stand.x, stand.z).w + 5.0)
		var seen := Transform3D(Basis.IDENTITY, stand).looking_at(wreck)
		camera.transform = camera.transform.interpolate_with(seen, 1.0 - exp(-5.0 * dt)).orthonormalized()
		return
	if watching >= 0 and not duel.fighters[watching].is_alive():
		_watch_next()
	if watching >= 0:
		var place := places[watching]
		_chase_rotation = _chase_rotation.slerp(place.basis.get_rotation_quaternion(), 1.0 - exp(-5.0 * dt)).normalized()
		var behind := Transform3D(Basis(_chase_rotation), place.origin + _chase_rotation * WATCH_AWAY)
		camera.transform = camera.transform.interpolate_with(behind, 1.0 - exp(-6.0 * dt)).orthonormalized()
		return
	for i in duel.fighters.size():
		if duel.is_foe(me, i):
			var turned := camera.transform.looking_at(places[i].origin, camera.basis.y)
			camera.transform = camera.transform.interpolate_with(turned, 1.0 - exp(-3.0 * dt)).orthonormalized()
			return


func _place_camera(dt: float) -> void:
	_shake = move_toward(_shake, 0.0, dt * 2.0)
	if land: # the view widens with speed
		var rush := clampf(mine().flight.velocity.length() / mine().stats.boost_speed, 0.0, 1.0)
		camera.fov = lerpf(camera.fov, settings.fov + 12.0 * rush * rush, 1.0 - exp(-3.0 * dt))
	var jolt := Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * _shake * _shake
	if not mine().is_alive():
		_watch(dt)
		return
	if not controls.mouse_looking():
		# The stick holds the view to one side; letting go brings it back.
		var glance := controls.stick("look_left", "look_right", "look_up", "look_down") * Vector2(2.4, 1.1) * settings.look_sensitivity
		glance = glance.clamp(Vector2(-2.7, -1.3), Vector2(2.7, 1.3))
		_free_look = _free_look.lerp(glance, 1.0 - exp(-10.0 * settings.look_sensitivity * dt))
	var look := Basis.from_euler(Vector3(-_free_look.y, -_free_look.x, 0))
	if settings.cockpit_view:
		# The pilot's head lags a little behind the thrusters.
		_sway = _sway.lerp(-mine().flight.acceleration * 0.0007, 1.0 - exp(-7.0 * dt))
		camera.transform = places[me] * Transform3D(look, mine().stats.eye + _sway + jolt * 0.05)
	else:
		_chase_rotation = _chase_rotation.slerp(places[me].basis.get_rotation_quaternion(), 1.0 - exp(-7.0 * dt)).normalized()
		var basis := Basis(_chase_rotation) * look
		camera.transform = Transform3D(basis, places[me].origin + basis * (mine().stats.chase + jolt * 0.8))
		if land:
			camera.position.y = maxf(camera.position.y, land.ground(camera.position.x, camera.position.z).w + 3.0)
