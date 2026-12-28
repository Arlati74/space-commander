class_name Session
extends Node3D
## One match or free flight: runs the rules at 60 Hz and shows the result. The
## match may be played here alone, hosted here for others, or hosted elsewhere.

signal finished(won: bool)
signal broke ## the round is over, and everyone may choose a ship for the next
signal resumed ## that round begins
signal new_best ## a run, score or lap was saved as the best

const CORRECTION_FADE := 0.86 ## per tick, how much of a network correction still shows
const FAR_OUT := 4000.0 ## metres from zero where the endless land is moved back
const LOW := 120.0 ## metres above the ground that still count as low
const WRECK_SECONDS := 2.0 ## before a new start after hitting the ground
const WRECK_SKIP := 0.3 ## seconds of that which cannot be skipped, so a held trigger does not
const WRECK_WATCH := 2.3 ## how long the camera stays with one's own wreck in a match
const SLOW := 0.3 ## how slowly time runs right after a crash in low flying
const WATCH_AWAY := Vector3(0, 6, 26)
const CHASE_LAG := 2.0 / 7.0 ## seconds the view from behind lags at the loosest setting

var settings: GameSettings
var world: World
var camera: Camera3D
var sounds: Sounds
var pilot: Pilot
var controls: Controls
var net: Net
var duel: Duel
var me := 0 ## the fighter flown here, or -1 for a spectator
var running := false
var online := false
var resting := false ## between two rounds, with the menu for choosing in front
var menu_open := false ## online the match goes on behind the menu
var next_gate := 0
var lap := -1.0
var land: Surface ## when flying low over a planet, else null
var run := 0.0 ## metres flown low since the last crash
var race: Race ## the same as `duel` while racing low, else null
var chase: Chase ## the same as `race` when one is on the run, else null
var brawl: Brawl ## the same as `duel` in a free for all, else null
var mission: Mission ## the same as `duel` in the mission against a giant, else null
var story: BreachStory ## tells and films what happens over Jupiter, on that mission
var tape: Tape ## the recording that it is seen through
var stranded := false ## in the mission: shot down, and no ship is left to come back in
var low := LowRun.new() ## points for daring, while flying low
var turrets := Turrets.new() ## what shoots at whoever flies low over the battle station
var wilds := Wilds.new() ## what the Cretaceous does to whoever flies there
var perils := Perils.new() ## and what the mined moon does
var yule := Yule.new() ## and the North Pole
var places: Array[Transform3D] = [] ## every ship, smoothed for drawing
var watching := -1 ## a team mate to follow after being shot down; for a spectator, any ship
var boarding: Boarding ## the opening scene, while it lasts
var fly: Callable ## tests put an AI in the player's seat with this

var _hud: Hud
var _ais := {} ## fighter -> AiPilot
var _ids: Array[int] = [] ## fighter -> the network id of its player, 0 for none
var _leavers: Array[int] = []
var _models: Array[ShipModel] = []
var _effects := Effects.new()
var _old: Array[Transform3D] = []
var _old_aims := {} ## shot speed -> aiming mark one step ago
var _old_time := 0.0 ## of the round, a step ago
var _shown_time := 0.0 ## that the moving parts of the map were drawn at
var _slips: Array[Vector3] = [] ## what is left of network corrections: position
var _twists: Array[Quaternion] = [] ## and rotation
var crash_age := -1.0 ## seconds since the player's own ship blew up, or -1
var _wreck: Wreck ## what is left of it
var _wreck_side := Vector3.ZERO ## from the wreck to the camera
var _wreck_focus := Vector3.ZERO
var _wreck_cut := 0.0 ## seconds since the camera last changed its place
var _shake := 0.0
var _lost_sight := 0.0 ## seconds since the ship a spectator follows was lost
var _cut := false ## a spectator's camera goes to its place at once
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
	net.pilot_lost.connect(func(id: int, round_number: int, why: String, points: float, by: int) -> void:
		if race and race.judge and _ids.has(id):
			race.report(_ids.find(id), round_number, why, points, by))
	net.shots_hit.connect(func(id: int, hits: Variant) -> void:
		if chase and chase.judge and _ids.has(id):
			chase.hear_claims(_ids.find(id), hits))


func set_hud(hud: Hud) -> void:
	_hud = hud


## The fighter flown here, or the one a spectator is following.
func mine() -> Fighter:
	return duel.fighters[eye()]


func eye() -> int:
	return me if me >= 0 else maxi(watching, 0)


func spectating() -> bool:
	return me < 0


## Is the player here in the air?
func flying() -> bool:
	return me >= 0 and duel.fighters[me].is_alive()


## A duel with the AI, or free flight when `foe_ship` is empty.
func begin(ship: String, guns: Array[String], foe_ship := "", skill := "", map := "relay", scene := false) -> void:
	end()
	world.use(map)
	var everyone: Array[Fighter] = [Fighter.new(ship, guns, 0, settings.username)]
	everyone[0].skin = settings.skins[ship]
	everyone[0].colors = settings.colors[ship].duplicate()
	everyone[0].number = settings.number
	if foe_ship != "":
		var foe_guns: Array[String] = []
		for slot in ShipStats.by_id(foe_ship).gun_slots.size():
			# Paired guns, sometimes with a different one mixed in
			foe_guns.append("pulse" if slot % 3 == 0 else ["pulse", "repeater", "cannon"].pick_random())
		everyone.append(Fighter.new(foe_ship, foe_guns, 1, AiPilot.SKILLS[skill].name))
		everyone[1].skin = "rival"
		everyone[1].number = randi_range(1, Skins.HIGHEST)
		_ais[1] = AiPilot.new(skill, randi() % 100000)
	land = world.arena as Surface
	if land:
		everyone[0].retune(Surface.tuned(ship))
	var match_up := Duel.new(world.arena, everyone, randi(), foe_ship == "")
	match_up.wreck_speed = Surface.CRASH if land else 0.0
	match_up.breaks = foe_ship != ""
	_start(match_up, 0, scene)
	if land and not scene:
		_hud.toast(Planets.title(land.planet), Ui.WHITE, 3.0)


## A mission alone, with this many wingmen flown by AIs.
func begin_mission(id: String, ship: String, guns: Array[String], level: String, wingmen: int, scene := false) -> void:
	end()
	world.use(id)
	var everyone: Array[Fighter] = [Fighter.new(ship, guns, 0, settings.username)]
	everyone[0].skin = settings.skins[ship]
	everyone[0].colors = settings.colors[ship].duplicate()
	everyone[0].number = settings.number
	for n in wingmen:
		var hull := ShipStats.IDS[(ShipStats.IDS.find(ship) + 1 + n) % ShipStats.IDS.size()]
		everyone.append(Fighter.new(hull, Mission.WING_GUNS, 0, Mission.WINGMEN[n]))
		everyone[-1].skin = Skins.BY_SHIP[hull][0].id
		everyone[-1].number = n + 2
		_ais[n + 1] = _wing_ai(id, Mission.WING_SKILL)
	mission = Missions.make(id, world.arena, everyone, [0] as Array[int], level, randi())
	_start(mission, 0, scene)


## A match from a lobby, hosted here or elsewhere. See Net.start_match for `spec`.
func begin_online(spec: Dictionary) -> void:
	end()
	var racing := Net.racing(spec.mode)
	if racing:
		world.use(spec.map, spec.seed, spec.start)
		land = world.arena as Surface
	else:
		world.use(spec.map)
	var everyone: Array[Fighter] = []
	var seat := -1
	for i in spec.fighters.size():
		var who: Dictionary = spec.fighters[i]
		var guns: Array[String] = []
		guns.assign(who.guns)
		everyone.append(Fighter.new(who.ship, guns, who.team, who.name))
		everyone[i].skin = who.skin
		everyone[i].colors = Paint.check(who.get("colors"))
		everyone[i].number = Net.check_number(who.get("number"))
		_ids.append(who.id)
		if who.id == net.my_id:
			seat = i
		elif who.id == 0 and net.is_host():
			_ais[i] = _wing_ai(spec.map, spec.fill) if spec.mode == "mission" else AiChaser.new(spec.fill, land) if spec.mode == "chase" else AiRacer.new(spec.fill, land) if racing else AiPilot.new(spec.fill, randi() % 100000)
		if racing:
			everyone[i].retune(Surface.tuned(who.ship))
	var match_up: Duel
	if racing:
		var flown: Array[int] = []
		if seat >= 0:
			flown.append(seat)
		flown.append_array(_ais.keys())
		if spec.mode == "chase":
			chase = Chase.new(land, everyone, seat, flown, net.is_host(), spec.minutes, spec.first)
			race = chase
		else:
			race = Race.new(land, everyone, seat, flown, net.is_host(), spec.gap, spec.mode == "solo")
		match_up = race
		if seat >= 0:
			low = race.runs[seat]
			turrets = race.guards[seat]
			wilds = race.wilds
			perils = race.perils
			yule = race.yule
	elif spec.mode == "brawl":
		brawl = Brawl.new(world.arena, everyone, spec.seed)
		match_up = brawl
	elif spec.mode == "mission":
		var players: Array[int] = []
		for i in _ids.size():
			if _ids[i] > 0:
				players.append(i)
		mission = Missions.make(spec.map, world.arena, everyone, players, spec.level, spec.seed)
		match_up = mission
		while _ids.size() < mission.fighters.size(): # nobody flies the aliens and the parts of the giant
			_ids.append(0)
	else:
		match_up = Duel.new(world.arena, everyone, spec.seed)
	if mission == null:
		match_up.wins = spec.wins
		match_up.breaks = true
	online = true
	if not racing and not net.is_host():
		match_up.predicting = seat if seat >= 0 else Duel.NOBODY
	# The host leaves time for the opening scene, or not.
	var opening: Variant = spec.get("opening")
	var scene: bool = opening is float and opening >= Boarding.SECONDS
	if scene:
		match_up.phase_left += minf(opening, 20.0)
	_start(match_up, seat, scene and seat >= 0)
	if seat < 0:
		net.say_ready()
	if racing and not (scene and seat >= 0):
		_hud.toast(Planets.title(land.planet), Ui.WHITE, 3.0)


func _start(match_up: Duel, seat: int, scene: bool) -> void:
	duel = match_up
	me = seat
	for i in duel.fighters.size():
		var f := duel.fighters[i]
		if f.kind == Fighter.PART: # the map draws those
			_models.append(null)
			continue
		_models.append(ShipModel.new(f.stats, f.guns, _skin_of(f), i == me))
		add_child(_models[i])
		if f.kind == Fighter.ALIEN:
			continue
		Wreck.cuts(f.stats, _skin_of(f)) # worked out now, not in the middle of a fight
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
	stranded = false
	if mission:
		meet_giant()
		_giant().reset()
		story = BreachStory.new(self) if mission is Breach else null
	pilot.coupled = true
	pilot.limiter = 1.0
	_new_round()
	apply_view()
	if scene:
		var f := mine()
		boarding = Boarding.new(f.stats, _skin_of(f), _models[me], sounds, settings)
		boarding.transform = places[me]
		add_child(boarding)
	menu_open = false
	running = true


static func _skin_of(f: Fighter) -> Dictionary:
	if f.kind == Fighter.ALIEN:
		return Skins.BY_CREATURE[f.stats.id]
	return Skins.look(Skins.RIVAL if f.skin == "rival" else Skins.find(f.stats.id, f.skin), f.colors, f.number)


func end() -> void:
	if race: # its points are not a record of low flying alone
		race = null
		chase = null
		low = LowRun.new()
		turrets = Turrets.new()
		wilds = Wilds.new()
		perils = Perils.new()
		yule = Yule.new()
	else:
		_keep_run()
	brawl = null
	if story:
		story.stop()
		story = null
	if mission:
		_giant().mission = null
		mission = null
	land = null
	running = false
	online = false
	menu_open = false
	resting = false
	visible = true
	duel = null
	boarding = null
	for scene in get_children():
		if scene is Boarding: # also a deck still falling
			scene.queue_free()
	for ai: RefCounted in _ais.values():
		if ai is AiRacer:
			ai.stop()
	_ais.clear()
	_ids.clear()
	_leavers.clear()
	for m in _models:
		if m:
			m.queue_free()
	_models.clear()
	places.clear()
	_forget_wreck()
	sounds.set_engine(false)
	_hud.reset()


func apply_view() -> void:
	if _models and boarding == null and me >= 0:
		_models[me].set_cockpit_view(settings.cockpit_view)
		_models[me].fit_frame(settings.fov, _screen_shape())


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


func _forget_wreck() -> void:
	_effects.clear()
	_wreck = null
	crash_age = -1.0


## On to the next run without watching the wreck.
func skip_crash() -> void:
	if crash_age > WRECK_SKIP:
		restart_flight()


## Every turret is whole again.
func _rearm() -> void:
	turrets.reset()
	if land is Station:
		land.broken.clear()
	if land is Cretaceous:
		wilds.reset(land)
	if land is Mine:
		perils.reset(land)
	if land is NorthPole:
		yule.reset()


func gate_position() -> Vector3:
	return world.arena.gates[next_gate].origin


func look_around(relative: Vector2) -> void:
	_free_look = (_free_look + relative * 0.004).clamp(Vector2(-2.6, -1.2), Vector2(2.6, 1.2))


func toggle_coupled() -> void:
	pilot.coupled = not pilot.coupled
	if world.arena.wells:
		_hud.toast("COUPLED: THRUSTERS FIGHT THE PULL" if pilot.coupled else "DECOUPLED: THE BLACK HOLES PULL YOU IN")
		return
	_hud.toast(("COUPLED: THE SHIP HOLDS ITSELF UP" if land else "COUPLED: DRIFT IS CANCELLED") if pilot.coupled else "DECOUPLED: GRAVITY PULLS YOU DOWN" if land else "DECOUPLED: YOU KEEP DRIFTING")


## Turns to the enemy nearest the crosshair, or to the next one if that is
## already the target. Shot down, it changes who the camera follows.
func next_target() -> void:
	if duel.practice:
		return
	if not flying():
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
	if online and not net.is_host():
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
	_old_time = duel.arena.time
	if duel.phase == Duel.Phase.BREAK and net.is_host() and not net.picking():
		_refit(net.choices(_ids))
		duel.resume()
	if race:
		_step_race(dt)
	elif duel.predicting >= 0:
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
			if mission == null or duel.fighters[i].is_alive():
				duel.fighters[i].input = _ais[i].think(duel, i, dt)
		elif online and _ids[i] > 0:
			duel.fighters[i].input = net.next_input(_ids[i])
	if online and boarding == null and duel.phase == Duel.Phase.COUNTDOWN and duel.phase_left > Duel.COUNTDOWN and net.all_ready():
		duel.phase_left = Duel.COUNTDOWN + dt
	Solid.clock += dt
	if land is Cretaceous: # the asteroid never ends a run
		duel.wreck_speed = INF if land.impact.forgives() else Surface.CRASH
	duel.step(dt)
	if mission:
		_man_aliens()
	_mind_break()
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
	if land is Cretaceous:
		for event in wilds.step(mine(), land, low, dt, duel.shots, me):
			if event.type == "trick":
				event.who = me
			_show_event(event)
	if land is Mine:
		for event in perils.step(mine(), land, low, dt, duel.shots, me):
			event.who = me
			_show_event(event)
	if land is NorthPole:
		for event in yule.step(mine(), land, low, dt, duel.shots, me):
			event.who = me
			_show_event(event)
	if land:
		_step_low(from, dt)
	elif duel.practice:
		if flying():
			_step_course(from, dt)
		elif crash_age > WRECK_SECONDS:
			restart_flight()
			return
	_feel_pull()
	_burn_giant(dt)


## The mood of the music in the match, or none.
func music() -> String:
	return mission.music() if mission and running and not boarding else ""


## Every alien that launches gets a pilot, good or bad.
func _man_aliens() -> void:
	for e in duel.events:
		if e.type == "respawn" and duel.fighters[e.who].kind == Fighter.ALIEN:
			_ais[e.who] = AiPilot.new(mission.skill_of_alien(), randi() % 100000)


## An AI that knows what to do in this mission.
static func _wing_ai(id: String, skill: String) -> AiPilot:
	if id == "jupiter":
		return AiLocksmith.new(skill, randi() % 100000)
	return AiHunter.new(skill, randi() % 100000) if id == "leviathan" else AiWing.new(skill, randi() % 100000)


## Tells what draws the giant about the mission. Again when the look of the game has changed.
func meet_giant() -> void:
	if mission:
		_giant().mission = mission


## What draws the giant: a CarrierView, a LeviathanView or a VaultView.
func _giant() -> Node3D:
	var view := world.view as SpaceView
	return view.vault if view.vault else view.leviathan if view.leviathan else view.carrier


func _burn_giant(dt: float) -> void:
	if mission:
		_giant().burn(_effects, duel.arena.time, dt, func(id: String, at: Vector3, pitch: float) -> void:
			var far := camera.position.distance_to(at)
			_shake = maxf(_shake, 0.7 * (1.0 - smoothstep(150.0, 700.0, far)))
			sounds.play(id, minf(far * 0.35, 700.0), pitch))


## Everyone flies their own ship here. The host's copy decides who is out and who wins.
func _step_race(dt: float) -> void:
	var shown: Array[Transform3D] = []
	for i in duel.fighters.size():
		shown.append(_place(i))
	for i in net.place_flights(race, _ids):
		var s := duel.fighters[i].flight
		_slips[i] = shown[i].origin - s.position
		_twists[i] = (shown[i].basis.get_rotation_quaternion() * s.rotation.inverse()).normalized()
		if _slips[i].length() > 250.0:
			_slips[i] = Vector3.ZERO
			_twists[i] = Quaternion.IDENTITY
	if me >= 0:
		mine().input = _command(dt)
	if not resting:
		for i: int in _ais:
			duel.fighters[i].input = _ais[i].think(race, i)
	Solid.clock += dt
	if race.judge:
		if boarding == null and race.phase == Duel.Phase.COUNTDOWN and race.phase_left > Duel.COUNTDOWN and net.all_ready():
			race.phase_left = Duel.COUNTDOWN + dt
		race.step(dt)
		_mind_break()
		for who in _leavers:
			_hud.feed("%s LEFT" % duel.fighters[who].title.to_upper(), Ui.DIM)
			race.remove(who)
		_leavers.clear()
		net.share_race(race)
	else:
		race.follow(dt)
		net.tell_flight(race)
		if chase:
			net.tell_hits(chase)
	for event in race.events:
		_show_event(event)
		if not running:
			return
		if event.type == "destroyed" and event.who == me and not race.judge:
			net.tell_lost(race)
	if flying():
		_effects.kick_up(land, mine().flight, dt)
		_stay_near_zero(mine().flight.position)
	elif watching >= 0 and not filming():
		_stay_near_zero(duel.fighters[watching].flight.position)


## Alone, the next round begins when the pilot is ready for it.
func next_round() -> void:
	if online or not resting:
		return
	_refit([settings.player()])
	duel.resume()


## Host: before anyone hears that the round is over for good, or that the next begins.
func _mind_break() -> void:
	if not online:
		return
	for e in duel.events:
		if e.type == "break":
			net.start_break()
		elif e.type == "round":
			e.ships = net.choices(_ids)


## Everyone takes the ship they have chosen, in the same order as the fighters. Null
## keeps the old one, as AIs do.
func _refit(ships: Array) -> void:
	for i in mini(ships.size(), duel.fighters.size()):
		var chosen: Variant = Net.check_player(ships[i])
		if chosen == null:
			continue
		var f := duel.fighters[i]
		var before := [f.stats.id, f.guns.duplicate(), f.skin, f.colors, f.number]
		var guns: Array[String] = []
		guns.assign(chosen.guns)
		f.refit(chosen.ship, guns)
		if race:
			f.retune(Surface.tuned(chosen.ship))
		f.skin = chosen.skin
		f.colors = chosen.colors
		f.number = chosen.number
		if before == [f.stats.id, f.guns, f.skin, f.colors, f.number]:
			continue
		_models[i].queue_free()
		_models[i] = ShipModel.new(f.stats, f.guns, _skin_of(f), i == me)
		add_child(_models[i])
		Wreck.cuts(f.stats, _skin_of(f))
	apply_view()


## Moving parts of the map, where they are between two steps. In a copy of a match the
## time jitters a little with the news from the host, so it is smoothed there.
func _show_moving_parts(t: float, dt: float) -> void:
	if not duel.arena.movers:
		return
	var time := lerpf(_old_time, duel.arena.time, t) if absf(duel.arena.time - _old_time) < 0.25 else duel.arena.time
	if duel.predicting >= 0 and absf(time - _shown_time - dt) < 0.25:
		time = lerpf(_shown_time + dt, time, 1.0 - exp(-6.0 * dt))
	_shown_time = time
	world.view.show_time(time)


## The match is decided by the host. Fly ahead of its news, and slide smoothly to
## the true places when a guess was off.
func _step_copy(dt: float) -> void:
	var shown: Array[Transform3D] = []
	for i in duel.fighters.size():
		shown.append(_place(i))
	if net.correct(duel):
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
	if me >= 0:
		var input := Wire.rounded(_command(dt))
		mine().input = input
		net.send_input(input)
	duel.predict(dt)
	_feel_pull()
	_burn_giant(dt)
	for event in duel.events:
		_show_event(event)


## The ship shudders close to a black hole.
func _feel_pull() -> void:
	if world.arena.wells and flying() and not resting:
		var strain := mine().flight.pull.length() / mine().stats.accel_down
		_shake = maxf(_shake, smoothstep(0.5, 2.0, strain) * 0.35)
		if strain > 0.8 and Engine.get_physics_frames() % 12 == 0:
			controls.rumble(clampf(strain * 0.2, 0.1, 0.5), 0.1, 0.22)


func _command(dt: float) -> ShipInput:
	if fly.is_valid():
		return fly.call(duel, dt)
	var input := pilot.sample(dt)
	if menu_open or boarding:
		input = ShipInput.new()
	if mission and pilot.target == mine().target: # chosen, and free to change again
		pilot.target = -1
	input.target = pilot.target
	return input


## What the host says happened.
func _hear_news(events: Array) -> void:
	if duel == null or net.is_host() or not running:
		return
	for e: Variant in events:
		if not e is Dictionary or not e.get("type") is String:
			continue
		var fits := true
		for key: String in ["who", "by"]: # numbers of fighters
			fits = fits and (not e.has(key) or e[key] is int and e[key] >= (0 if key == "who" else -1) and e[key] < duel.fighters.size())
		if not fits or Mission.is_news(e) and (mission == null or not mission.makes_sense(e)):
			continue
		if e.type == "round":
			if not e.get("index") is int or e.index < 0 or not e.get("ships") is Array:
				continue
			_refit(e.ships)
		if race:
			if race.hear(e):
				_show_event(e)
			if not running:
				return
			continue
		if mission:
			mission.hear(e)
		if e.type == "round":
			duel.follow_round(e.index)
		elif e.type == "respawn":
			if brawl == null and mission == null or not e.get("who") is int or not e.get("at") is Vector3 or not e.at.is_finite() or not e.get("turn") is Quaternion or not e.turn.is_finite() \
					or not e.turn.is_normalized() or not e.get("life") is int:
				continue
			(brawl if brawl else mission).bring_back(e.who, e.at, e.turn, posmod(e.life, 256))
		elif e.type == "break":
			duel.phase = Duel.Phase.BREAK
		elif e.type == "finished":
			duel.phase = Duel.Phase.FINISHED
			Net.set_totals(duel, e.get("totals"))
		_show_event(e)
		if not running:
			return


func _process(dt: float) -> void:
	if duel == null or resting:
		return
	var live := dt if running else 0.0
	var t := Engine.get_physics_interpolation_fraction() if running else 1.0
	for i in duel.fighters.size():
		var f := duel.fighters[i]
		places[i] = _old[i].interpolate_with(_place(i), t)
		if _models[i] == null:
			continue
		_models[i].visible = f.is_alive() or story != null and story.is_empty_ship(i)
		_models[i].transform = places[i]
		if i != me or boarding == null:
			_models[i].show_thrust(f.flight, live)
		_models[i].aim_guns(f.gimbals)
		_models[i].animate(live)
	_effects.draw_bolts(duel.shots + turrets.bolts, (1.0 - t) / Engine.physics_ticks_per_second)
	if crash_age >= 0.0:
		crash_age += live
	_effects.animate(live * _pace())
	_show_moving_parts(t, live)
	if story:
		story.follow(live)
	if boarding:
		var late := duel.phase != Duel.Phase.COUNTDOWN or duel.phase_left < 1.0
		if running and (not boarding.advance(dt) or online and late):
			_finish_boarding()
	if boarding:
		if running:
			camera.transform = places[me] * boarding.view
			camera.fov = boarding.lens
			_models[me].fit_frame(settings.fov, _screen_shape())
	elif running:
		_place_camera(dt)
	var flight := mine().flight
	if world.view is StationView:
		world.view.turrets = turrets
	if land is Mine:
		world.view.show_grip(perils, places[me] if me >= 0 else Transform3D.IDENTITY, flight.stats.collision_radius)
	if land is NorthPole:
		world.view.show_yule(yule)
	world.view.follow(camera.position, flight.velocity if flying() and boarding == null else Vector3.ZERO)
	var engines := boarding == null or boarding.power > 0.0
	sounds.set_engine(running and flying() and engines, clampf(flight.acceleration.length() / flight.stats.accel_forward, 0, 1), flight.boosting, dt)


## Time slows down for a moment after a crash in low flying, where nobody else is about.
func _pace() -> float:
	if land == null or crash_age < 0.0:
		return 1.0
	return lerpf(SLOW, 1.0, smoothstep(0.15, 0.45, crash_age)) if crash_age > 0.05 else 1.0


## Where the aiming mark for shots of this speed belongs in the picture being
## drawn, between two steps of the rules like the ships are. Null if nowhere.
func aim_point(shot_speed: float, t := Engine.get_physics_interpolation_fraction()) -> Variant:
	var now: Variant = _aim(shot_speed)
	var old: Variant = _old_aims.get(shot_speed)
	if now == null or old == null or not running:
		return now
	return (old as Vector3).lerp(now, t)


func _aim(shot_speed: float) -> Variant:
	var foe := duel.foe_of(me) if me >= 0 else null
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
	if land and race == null: # already moving, instead of hanging in the air
		mine().flight.velocity = mine().flight.forward() * mine().stats.cruise_speed * 0.6
	_slips.fill(Vector3.ZERO)
	_twists.fill(Quaternion.IDENTITY)
	for i in duel.fighters.size():
		_old[i] = _place(i)
		places[i] = _old[i]
	_old_aims.clear()
	_chase_rotation = mine().flight.rotation
	_lost_sight = 0.0
	if me >= 0:
		watching = -1
	else:
		if watching < 0 or not duel.fighters[watching].is_alive():
			_watch_next()
		_cut = true
	_forget_wreck()
	camera.fov = settings.fov
	_hud.reset()
	_shake = 0.0
	pilot.reset()


# Showing what happened ---------------------------------------------------------------

func _show_event(e: Dictionary) -> void:
	var ear := camera.position
	match e.type:
		"break":
			resting = true
			visible = false
			menu_open = true
			sounds.set_engine(false)
			_forget_wreck()
			_hud.reset()
			broke.emit()
		"round":
			if resting:
				resting = false
				visible = true
				menu_open = false
				world.view.show_arena(true) # hidden if the look was changed during the break
				resumed.emit()
			_new_round()
		"count":
			_hud.shout("%d" % e.left)
			sounds.play("count")
		"go":
			_hud.shout("LAUNCH" if mission else ("RUN" if chase.runner == me else "HUNT") if chase and me >= 0 else "GO" if race else "FIGHT", Ui.ORANGE)
			sounds.play("go")
		"shot":
			_models[e.who].show_shot(e.slot)
			var away: float = 0.0 if e.who == me else maxf(ear.distance_to(places[e.who].origin), 120.0)
			sounds.play(e.gun, away, randf_range(0.94, 1.06))
		"hit":
			_show_hit(e)
		"struck":
			e.at = duel.fighters[e.who].flight.position + e.off
			_show_hit(e)
		"runner":
			_tell_runner(e.who)
		"loose":
			_hud.toast("NOBODY IS ON THE RUN", Ui.WHITE, 2.5)
		"respawn":
			_show_return(e.who)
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
				if land is Cretaceous and e.speed >= Surface.CRASH:
					land.impact.crashed(mine().flight.position + land.shift())
				_shake = clampf(e.speed / 90.0, 0.25, 1.0)
				controls.rumble(0.4, clampf(e.speed / 80.0, 0.2, 1.0), 0.25)
				if e.speed > Duel.SAFE_IMPACT:
					sounds.play("impact")
		"ripple", "hull", "generator", "shield_down", "section", "carrier_lost", "wave", "rail_charge", "rail_lock", "rail_fire":
			_show_mission(e)
		_ when story != null and story.tells(e):
			pass
		"hunt", "lunge", "bite", "burst", "thrash", "gasp", "gape", "clamp", "shut", "slain", "crush", "hide", "veil":
			_show_hunt(e)
		"destroyed" when duel.fighters[e.who].kind == Fighter.ALIEN:
			_show_alien_lost(e)
		"destroyed":
			var lost := duel.fighters[e.who]
			lost.hull = 0.0
			lost.fallen = true
			var left := _effects.wreck(lost, _skin_of(lost), duel.arena, func(id: String, at: Vector3, pitch: float) -> void:
				sounds.play(id, camera.position.distance_to(at), pitch * lerpf(0.7, 1.0, _pace())))
			sounds.play("explosion", 0.0 if e.who == me else minf(ear.distance_to(lost.flight.position), 500.0))
			if e.by == me:
				_hud.hit_marker(true)
			if e.who == me:
				controls.rumble(1.0, 1.0, 0.7)
				sounds.play("crash")
				_shake = 1.6
				crash_age = 0.0
				_wreck = left
				_place_wreck_camera()
				_watch_next()
			if brawl:
				_tell_kill(e.who, e.by, e.get("accident") == true, e.get("swallowed") == true)
			elif mission:
				_tell_loss_in_mission(e)
			else:
				_tell_loss(e.who, e.by, e.get("swallowed") == true)
			if e.get("swallowed") and e.who == me and not brawl:
				_hud.toast("SWALLOWED BY THE BLACK HOLE", Ui.RED, WRECK_WATCH)
			if chase:
				_tell_fate_in_chase(e.who, e.by)
			elif race:
				_tell_fate(e.who)
			elif land:
				low.crash()
				var record := run > settings.best_run_on(land.planet) and run > 500.0
				var high := roundi(low.score) > settings.best_score_on(land.planet) and low.score > 500.0
				var text := ("NEW BEST RUN  %.1f KM" if record else "SHOT DOWN AFTER %.1f KM" if e.get("shot") else "EATEN AFTER %.1f KM" if e.get("eaten") else "CRASHED AFTER %.1f KM") % (run / 1000.0)
				if high:
					text += "   -   NEW BEST SCORE  %d" % roundi(low.score)
				_hud.toast(text, Ui.ORANGE if record or high else Ui.RED, WRECK_SECONDS)
		"trick":
			if e.who == me:
				_cheer(e)
		"asteroid":
			_show_asteroid(e.what)
		"woken":
			var large: bool = e.kind != "flock"
			sounds.play("roar" if large else "screech", ear.distance_to(e.at) * (0.5 if land is NorthPole or not large else 0.15), randf_range(0.92, 1.08) * (0.62 if e.kind == "walrus" else 1.0))
			if e.kind == "walrus":
				sounds.play("latch", ear.distance_to(e.at) * 0.1, 0.5) # the ice
			if large:
				controls.rumble(0.12 if land is NorthPole else 0.35, 0.0 if land is NorthPole else 0.1, 0.3 if land is NorthPole else 0.5)
		"stung":
			_hud.hit_marker(false)
			_effects.sparks(e.at, Vector3.ZERO, Color(1.0, 0.4, 0.6), 10, 60.0, 1.2, 0.5)
			sounds.play("impact", ear.distance_to(e.at) * 0.1, 1.3)
		"felled":
			_hud.hit_marker(true)
			_effects.sparks(e.at, Vector3.ZERO, Color(1.0, 0.55, 0.25), 24, 90.0, 1.4, 0.8)
			sounds.play("roar", ear.distance_to(e.at) * 0.15, 0.7)
			controls.rumble(0.5, 0.3, 0.5)
		"santa":
			sounds.play("bells")
			_hud.toast("SANTA IS IN A HURRY: SHOOT THE PRESENTS OPEN", Ui.ORANGE, 2.6)
		"dropped":
			sounds.play("whoosh", ear.distance_to(e.at) * 0.3, 0.8)
		"unwrapped":
			_hud.hit_marker(true)
			for n in 4:
				_effects.sparks(e.at, Vector3.ZERO, NorthPoleWorks.TOYS[(e.paper + n) % 6].lightened(0.2), 14, 85.0, 2.2, 1.1)
			sounds.play("bells", ear.distance_to(e.at) * 0.15, 1.5)
			sounds.play("combo", 0.0, 1.3)
			controls.rumble(0.3, 0.4, 0.2)
		"siren":
			sounds.play("siren", ear.distance_to(e.at) * 0.08)
			_hud.toast("BLASTING: THE WALL WILL OPEN", Ui.ORANGE, 1.6)
		"blown":
			for n in 5: # around the hole and away from it, so that the way through stays in sight
				var out: Vector3 = Basis(e.across.cross(Vector3.UP), TAU * n / 5.0) * Vector3.UP
				_effects.blast(e.at + out * (MineWorks.BREACH + 14.0), out * 70.0, 3.6, land)
			sounds.play("explosion", ear.distance_to(e.at) * 0.12, 0.75)
			sounds.play("rumble", 200.0, 1.4)
			controls.rumble(0.7, 0.5, 0.6)
			_shake = maxf(_shake, 0.8)
		"stirred":
			sounds.play("roar", ear.distance_to(e.at) * 0.12, 0.55)
			controls.rumble(0.35, 0.1, 0.5)
		"seized":
			_hud.shout("IT HAS YOU", Ui.RED, 1.3)
			sounds.play("roar", 0.0, 0.7)
			sounds.play("impact", 0.0, 0.6)
			controls.rumble(1.0, 0.7, Perils.SECONDS)
			_shake = 1.2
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
			_effects.blast(e.at, Vector3.ZERO, 11.0 if e.port else 6.5, land)
			sounds.play("explosion", ear.distance_to(e.at) * 0.4, 0.8 if e.port else 1.1)
			var prize := low.prize(("getaway" if land is Megacity else "crystal" if land is Atlantis else "port") if e.port else "turret", e.points, mine().flight.velocity.length())
			_hud.trick(prize.kind, prize.points, prize.combo, prize.rush)
			if chase:
				chase.reward(me, prize)
			sounds.play("combo", 0.0, 1.5 if e.port else 1.2)
		"round_over":
			if chase and e.get("early") == true:
				_hud.toast("NOBODY CAN CATCH UP ANY MORE", Ui.WHITE, 3.0)
			if mission:
				if e.winner == 1: # a victory has been cheered already
					_hud.shout("MISSION FAILED", Ui.RED, 3.2)
				return
			if me < 0:
				_hud.shout(("DEAD HEAT" if race else "DOUBLE KILL") if e.winner < 0 else "%s WINS" % side_name(e.winner), Ui.WHITE if e.winner < 0 else Ui.ORANGE, 2.6)
				return
			var won: bool = e.winner == mine().team
			if brawl:
				_hud.shout("YOU WIN" if won else "%s WINS" % side_name(e.winner), Ui.ORANGE if won else Ui.RED, 2.6)
				return
			_hud.shout(("DEAD HEAT" if race else "DOUBLE KILL") if e.winner < 0 else ("CHASE WON" if won else "CHASE OVER") if chase else "ROUND WON" if won else "ROUND LOST", Ui.WHITE if e.winner < 0 else Ui.ORANGE if won else Ui.RED, 2.6)
			if race and duel.solo and e.winner >= 0 and not won:
				_hud.feed("%s WINS%s" % [duel.fighters[e.winner].title.to_upper(), "" if chase else " THE ROUND"], Ui.ORANGE)
		"finished":
			running = false
			sounds.set_engine(false)
			sounds.play("win" if me < 0 and mission == null or e.winner == mine().team else "lose")
			finished.emit(e.winner == mine().team)


# The mission -------------------------------------------------------------------------------

func _show_mission(e: Dictionary) -> void:
	var ear := camera.position
	match e.type:
		"ripple":
			_giant().ripple(e.at, duel.arena.time)
			if e.by == me:
				sounds.play("bubble", minf(ear.distance_to(e.at) * 0.3, 500.0), randf_range(0.92, 1.1))
				_hud.blocked()
		"hull":
			_effects.sparks(e.at, Vector3.ZERO, Color(1.0, 0.6, 0.25), 5, 45.0, 0.9, 0.5)
			if e.by == me:
				_hud.hit_marker(false)
				sounds.play("hit_confirm", 0.0, 0.85)
		"generator":
			var part := duel.fighters[e.who]
			part.hull = 0.0
			_effects.blast(part.flight.position, Vector3.ZERO, 17.0)
			_effects.sparks(part.flight.position, Vector3.ZERO, CarrierView.POWER, 60, 160.0, 2.4, 1.4)
			sounds.play("explosion", minf(ear.distance_to(part.flight.position) * 0.3, 500.0), 0.8)
			if e.by == me:
				_hud.hit_marker(true)
				controls.rumble(0.5, 0.4, 0.4)
			if e.by >= 0:
				_hud.feed("%s  >  SHIELD GENERATOR" % duel.fighters[e.by].title.to_upper(), Ui.ORANGE)
			if e.left > 0:
				_hud.toast("GENERATOR DOWN  -  %d LEFT" % e.left, Ui.ORANGE, 2.6)
				sounds.play("combo", 0.0, 1.0 + (6 - e.left) * 0.12)
		"shield_down":
			_hud.shout("SHIELD DOWN", Ui.ORANGE, 2.0)
			_hud.toast("SHOOT THE HULL. THE GLOWING WEAK SPOTS HURT IT MOST", Ui.WHITE, 5.0)
			sounds.play("shield_down")
			controls.rumble(0.6, 0.6, 0.7)
			_shake = maxf(_shake, 0.7)
		"section":
			if e.index > Carrier.STERN: # in the end the whole ship goes, and that has its own words
				if e.index != Carrier.TOWER:
					_hud.shout("IT IS BREAKING APART", Ui.ORANGE, 1.8)
				var at := duel.arena.carrier.pose(duel.arena.time) * duel.arena.carrier.sections[e.index].hub
				for n in 4:
					_effects.blast(at + Vector3(randfn(0, 1), randfn(0, 0.4), randfn(0, 1)) * 70.0, Vector3.ZERO, randf_range(18.0, 34.0))
				sounds.play("explosion", minf(ear.distance_to(at) * 0.2, 400.0), 0.55)
				sounds.play("rumble", 150.0, 1.2)
				controls.rumble(0.8, 0.6, 0.9)
				_shake = maxf(_shake, 1.0)
		"carrier_lost":
			_hud.shout("CARRIER DESTROYED", Ui.ORANGE, 4.5)
			_hud.toast("MISSION COMPLETE", Ui.WHITE, 7.0)
			for n in 9:
				_effects.blast(duel.arena.carrier.pose(duel.arena.time) * Vector3(randfn(0, 30), randfn(0, 25), -320.0 + n * 85.0), Vector3.ZERO, randf_range(24.0, 44.0))
			sounds.play("explosion", 60.0, 0.45)
			sounds.play("rumble", 0.0, 0.8)
			controls.rumble(1.0, 1.0, 1.6)
			_shake = 1.5
		"wave":
			_hud.feed(("MORE KEYS" if story else "MORE PARASITES CRAWL OUT" if mission is Hunt else "THEY LAUNCH MORE FIGHTERS") if e.extra else "WAVE %d" % e.index, Ui.RED)
			if e.extra or e.index == 1:
				sounds.play("alarm", 0.0, 0.85)
		"rail_charge":
			var at_me: bool = e.who == me
			sounds.play("rail_charge", 0.0 if at_me else 260.0)
			if at_me:
				controls.rumble(0.3, 0.1, 0.5)
		"rail_lock":
			if e.who == me:
				sounds.play("locked")
				controls.rumble(0.7, 0.4, 0.4)
		"rail_fire":
			_giant().fire_beam(e.from, e.to)
			var near := Geometry3D.get_closest_point_to_segment(ear, e.from, e.to).distance_to(ear)
			sounds.play("rail_fire", minf(near * 0.4, 360.0))
			_shake = maxf(_shake, 1.1 * (1.0 - smoothstep(20.0, 500.0, near)))
			controls.rumble(0.8 * (1.0 - smoothstep(20.0, 600.0, near)), 0.4 * (1.0 - smoothstep(20.0, 600.0, near)), 0.4)
			if e.from.distance_to(e.to) < Siege.RANGE - 1.0: # it hit something that stands still
				_effects.blast(e.to, Vector3.ZERO, 22.0)


func _show_hunt(e: Dictionary) -> void:
	var ear := camera.position
	var beast := duel.arena.leviathan
	var time := duel.arena.time
	var mouth := beast.frame(Leviathan.NECK, time) * Vector3(0, -10, -130)
	match e.type:
		"hide":
			_effects.sparks(e.at, Vector3.ZERO, Color(0.45, 0.80, 0.78), 4, 35.0, 0.8, 0.4)
			if e.by == me:
				_hud.blocked()
		"veil":
			_effects.sparks(e.at, Vector3.ZERO, LeviathanView.HEART, 5, 30.0, 0.9, 0.5)
			if e.by == me:
				_hud.blocked()
		"hunt":
			sounds.play("call", 0.0 if e.who == me else minf(ear.distance_to(mouth) * 0.25, 320.0))
			if e.who == me:
				controls.rumble(0.5, 0.2, 0.9)
				_shake = maxf(_shake, 0.4)
			else:
				_hud.feed("IT IS AFTER %s" % duel.fighters[e.who].title.to_upper(), Ui.RED)
		"lunge":
			sounds.play("roar", minf(ear.distance_to(mouth) * 0.25, 400.0), 0.55)
			if e.who == me:
				sounds.play("locked")
				controls.rumble(0.8, 0.5, 0.8)
		"bite":
			var far := ear.distance_to(mouth)
			sounds.play("bite", minf(far * 0.35, 500.0))
			_shake = maxf(_shake, 1.2 * (1.0 - smoothstep(120.0, 650.0, far)))
			controls.rumble(1.0 - smoothstep(120.0, 650.0, far), 0.5 * (1.0 - smoothstep(120.0, 650.0, far)), 0.4)
		"burst":
			var part := duel.fighters[e.who]
			part.hull = 0.0
			var at := part.flight.position
			_effects.blast(at, part.flight.velocity, 16.0)
			_effects.sparks(at, part.flight.velocity, LeviathanView.BLOOD, 70, 120.0, 3.4, 2.2)
			_effects.sparks(at, part.flight.velocity, LeviathanView.SORE, 40, 170.0, 2.2, 1.3)
			sounds.play("explosion", minf(ear.distance_to(at) * 0.3, 500.0), 0.7)
			if e.by == me:
				_hud.hit_marker(true)
				controls.rumble(0.5, 0.4, 0.4)
			if e.by >= 0:
				_hud.feed("%s  >  SORE" % duel.fighters[e.by].title.to_upper(), Ui.ORANGE)
			if e.left > 0:
				_hud.toast("SORE BURST  -  %d LEFT" % e.left if e.left != 4 else "HALF ARE GONE, AND NOW IT IS FURIOUS", Ui.ORANGE, 2.6)
				sounds.play("combo", 0.0, 1.0 + (8 - e.left) * 0.09)
		"thrash":
			sounds.play("roar", minf(ear.distance_to(mission.giant_place()) * 0.15, 320.0), 0.42)
		"gasp":
			_hud.shout("IT CAN'T HOLD ITS BREATH", Ui.ORANGE, 2.4)
			_hud.toast("GET AHEAD OF IT. SOON ITS MOUTH FALLS OPEN", Ui.WHITE, 5.0)
			sounds.play("call", 60.0, 0.8)
			controls.rumble(0.6, 0.6, 0.7)
			_shake = maxf(_shake, 0.6)
		"gape":
			_hud.shout("FLY INTO ITS MOUTH", Ui.ORANGE, 2.4)
			_hud.toast("ITS HEART IS DEEP INSIDE. GET OUT BEFORE THE JAWS SHUT", Ui.WHITE, 5.0)
			sounds.play("roar", 200.0, 0.4)
			sounds.play("shield_down", 100.0, 0.7)
		"clamp":
			sounds.play("alarm", 0.0, 0.85)
			if flying() and me >= 0 and (mission as Hunt).is_inside(me):
				controls.rumble(0.8, 0.5, 0.8)
		"shut":
			sounds.play("bite", minf(ear.distance_to(mouth) * 0.2, 400.0), 0.8)
			_shake = maxf(_shake, 1.0 - smoothstep(200.0, 900.0, ear.distance_to(mouth)))
			_hud.toast("IT CATCHES ITS BREATH. ITS MOUTH WILL OPEN AGAIN", Ui.WHITE, 4.0)
		"crush":
			var rock := beast.boulders[e.index]
			var tint := Color(0.55, 0.55, 0.58)
			_effects.blast(rock.position, Vector3.ZERO, minf(rock.radius * 0.35, 30.0))
			for n in 3:
				_effects.sparks(rock.position + Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)) * rock.radius * 0.5, Vector3.ZERO, tint, 16, rock.radius * 0.9, rock.radius * 0.10, 2.4)
			sounds.play("impact", minf(ear.distance_to(rock.position) * 0.35, 800.0), 0.5)
		"slain":
			_hud.shout("LEVIATHAN SLAIN", Ui.ORANGE, 4.5)
			_hud.toast("MISSION COMPLETE", Ui.WHITE, 8.0)
			var heart := beast.frame(Leviathan.HEART, time)
			_effects.blast(heart.origin, Vector3.ZERO, 30.0)
			_effects.sparks(heart.origin, Vector3.ZERO, LeviathanView.HEART, 80, 90.0, 3.6, 2.4)
			sounds.play("call", 0.0, 0.62)
			sounds.play("explosion", 60.0, 0.45)
			sounds.play("rumble", 0.0, 0.8)
			controls.rumble(1.0, 1.0, 1.6)
			_shake = 1.5


## Aliens go up in a ball of fire, without a wreck to follow: there are so many of them.
func _show_alien_lost(e: Dictionary) -> void:
	var lost := duel.fighters[e.who]
	lost.hull = 0.0
	lost.fallen = true
	var at := lost.flight.position
	_effects.blast(at, lost.flight.velocity * 0.4, lost.stats.collision_radius * 1.1)
	_effects.sparks(at, lost.flight.velocity * 0.6, VaultView.GOLD if story else LeviathanView.BLOOD if mission is Hunt else Carrier.EDGE, 16, 50.0, 1.7, 1.6)
	sounds.play("key_snap" if story else "explosion", minf(camera.position.distance_to(at), 700.0), randf_range(0.8, 0.95) if story else randf_range(1.0, 1.25))
	if e.by == me and me >= 0:
		_hud.hit_marker(true)
	if e.by >= 0:
		_hud.feed("%s  >  %s" % [duel.fighters[e.by].title.to_upper(), lost.title], Ui.ORANGE if e.by == me else Ui.ICE)


func _tell_loss_in_mission(e: Dictionary) -> void:
	if story:
		stranded = e.get("last") == true if e.who == me else stranded
		story.tell_loss(e)
		return
	var lost := duel.fighters[e.who].title.to_upper()
	var by_gun: bool = e.get("rail") == true
	var eaten: bool = e.get("eaten") == true
	if e.who == me:
		stranded = e.get("last") == true
		_hud.toast("HIT BY THE RAILGUN" if by_gun else "EATEN BY THE LEVIATHAN" if eaten else "YOU CRASHED" if e.by < 0 else "SHOT DOWN", Ui.RED, WRECK_WATCH)
	_hud.feed(("RAILGUN  >  %s" if by_gun else "LEVIATHAN  >  %s" if eaten else "%s CRASHED" if e.by < 0 else "PARASITE  >  %s" if mission is Hunt else "ALIEN  >  %s") % lost, Ui.RED)


func _show_asteroid(what: String) -> void:
	match what:
		"coming":
			_hud.toast("LOOK UP: ASTEROID INCOMING", Ui.ORANGE, 3.0)
			sounds.play("rumble", 500.0, 1.3)
		"strike":
			sounds.play("rumble")
			sounds.play("explosion", 120.0, 0.5)
			controls.rumble(1.0, 1.0, 1.2)
			_shake = 1.3
			if flying():
				_hud.shout("OUTRUN THE BLAST", Ui.ORANGE, 2.0)
		"caught":
			_hud.toast("CAUGHT BY THE BLAST: COMBO LOST, HOLD ON", Ui.RED, Impact.SHELTER)
			sounds.play("crash", 60.0, 0.7)
			controls.rumble(1.0, 0.8, 1.6)
			_shake = 1.6
		"clear":
			_hud.toast("THE LAND IS GREEN AGAIN", Ui.ICE, 2.5)


## Someone new is on the run.
func _tell_runner(who: int) -> void:
	if who == me:
		_hud.shout("RUN", Ui.ORANGE, 1.4)
		_hud.toast("THEY ARE COMING FOR YOU", Ui.ORANGE, 2.5)
		sounds.play("alarm")
		controls.rumble(0.6, 0.4, 0.4)
	else:
		_hud.toast("%s IS ON THE RUN" % duel.fighters[who].title.to_upper(), Ui.ORANGE, 2.5)
		sounds.play("go")


## A pilot is back in the chase, somewhere else.
func _show_return(who: int) -> void:
	_slips[who] = Vector3.ZERO
	_twists[who] = Quaternion.IDENTITY
	_old[who] = _place(who)
	places[who] = _old[who]
	if who != me:
		return
	_old_aims.clear()
	_wreck = null
	crash_age = -1.0
	watching = -1
	camera.fov = settings.fov
	_shake = 0.0
	_chase_rotation = mine().flight.rotation
	_free_look = Vector2.ZERO
	pilot.reset()
	if mission:
		sounds.play("go")
	elif brawl:
		_hud.shout("FIGHT", Ui.ORANGE, 0.8)
		sounds.play("go")
	elif chase.runner != me:
		_hud.toast("BACK IN THE HUNT", Ui.ICE, 1.6)


## Who shot whom in a free for all.
func _tell_kill(who: int, by: int, accident: bool, swallowed: bool) -> void:
	var lost := duel.fighters[who].title.to_upper()
	var killer := duel.fighters[by].title.to_upper() if by >= 0 else ""
	if who == me:
		var why := "SWALLOWED BY THE BLACK HOLE" if swallowed else "YOU CRASHED" if accident else "SHOT DOWN BY %s" % killer
		_hud.toast(why + ("  -  KILL FOR %s" % killer if accident and by >= 0 else ""), Ui.RED, WRECK_WATCH)
	elif by == me:
		_hud.toast("YOU TOOK DOWN %s" % lost, Ui.ORANGE, 1.8)
	if by >= 0:
		_hud.feed("%s  >  %s" % [killer, lost], Ui.ORANGE if by == me else Ui.RED if who == me else Ui.ICE)
	else:
		_hud.feed(("%s FELL INTO A BLACK HOLE" if swallowed else "%s CRASHED") % lost, Ui.ICE)


func _tell_fate_in_chase(who: int, by: int) -> void:
	var lost := duel.fighters[who].title.to_upper()
	if who == me:
		_hud.toast("SHOT DOWN BY %s" % duel.fighters[by].title.to_upper() if by >= 0 else {"shot": "SHOT DOWN", "eaten": "THE MAW ATE YOU"}.get(race.fate[who], "YOU CRASHED"), Ui.RED, WRECK_WATCH)
	elif by == me:
		_hud.feed("YOU TOOK DOWN %s" % lost, Ui.ORANGE)
	elif by >= 0:
		_hud.feed("%s  >  %s" % [duel.fighters[by].title.to_upper(), lost], Ui.ICE)
	else:
		_hud.feed({"crash": "%s CRASHED", "shot": "%s WAS SHOT DOWN", "eaten": "%s WAS EATEN"}.get(race.fate[who], "%s IS OUT") % lost, Ui.ICE)


## Why someone is out of a race.
func _tell_fate(who: int) -> void:
	var why := race.fate[who]
	if who == me:
		_hud.toast({"crash": "YOU CRASHED", "shot": "SHOT DOWN", "eaten": "THE MAW ATE YOU", "gap": "LEFT BEHIND BY MORE THAN %d POINTS" % (race.limit[who] if duel.solo else float(race.gap))}.get(why, "OUT"), Ui.RED, WRECK_WATCH)
	else:
		var text: String = {"crash": "%s CRASHED", "shot": "%s WAS SHOT DOWN", "eaten": "%s WAS EATEN", "gap": "%s WAS LEFT BEHIND"}.get(why, "%s IS OUT") % duel.fighters[who].title.to_upper()
		if duel.fighters.size() > 2:
			_hud.feed(text, Ui.RED if duel.fighters[who].team == mine().team else Ui.ICE)
		else:
			_hud.toast(text, Ui.ORANGE, 2.5)


## What a spectator calls a side: by its only pilot, or the first of several.
func side_name(side: int) -> String:
	return side_of(duel, side)


static func side_of(match_up: Duel, side: int) -> String:
	var pilots := match_up.fighters.filter(func(f: Fighter) -> bool: return f.team == side)
	return (pilots[0].title if pilots.size() == 1 else "TEAM " + pilots[0].title).to_upper()


## One line in the corner when a match has more than two ships.
func _tell_loss(who: int, by: int, swallowed := false) -> void:
	if duel.fighters.size() < 3 or race:
		return
	var lost := duel.fighters[who]
	var text := ("%s FELL INTO A BLACK HOLE" if swallowed else "%s CRASHED") % lost.title if by < 0 else "%s  >  %s" % [duel.fighters[by].title, lost.title]
	_hud.feed(text.to_upper(), Ui.RED if lost.team == mine().team else Ui.ICE)


func _show_hit(e: Dictionary) -> void:
	var target := duel.fighters[e.who].flight
	var color := Color(0.4, 0.85, 1.0) if e.shielded else Color(1.0, 0.65, 0.2)
	if e.shielded and _models[e.who]:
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
	if not flying():
		if crash_age > WRECK_SECONDS:
			restart_flight()
		return
	var ship := mine().flight
	if land.in_canyon(ship.position) or land.above_ground(ship.position) < LOW:
		run += Vector2(ship.position.x - from.x, ship.position.z - from.z).length()
	for trick in low.step(from, ship.position, land, ship.stats.shape, dt, ship.stats.cruise_speed, ship.stats.boost_speed, Basis(ship.rotation)):
		_cheer(trick)
	_effects.kick_up(land, ship, dt)
	_stay_near_zero(ship.position)


## Moves the world, and everyone in it, once a place is too far out for exact numbers.
func _stay_near_zero(place: Vector3) -> void:
	if Vector2(place.x, place.z).length() < FAR_OUT:
		return
	var by := -land.recentre(place)
	for i in duel.fighters.size():
		_old[i].origin += by
		places[i].origin += by
	camera.position += by
	_effects.shift(by)
	if race:
		race.shift(by)
		return
	mine().flight.position += by
	for shot in duel.shots:
		shot.position += by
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


## Ends a low run, and remembers its length and score if they were the best on this planet.
func _keep_run() -> void:
	if land and settings.keep_run(land.planet, run, roundi(low.score)):
		settings.save_file()
		new_best.emit()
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
				settings.best_laps[Maps.course(world.arena.map)] = lap
				settings.save_file()
				new_best.emit()
		lap = 0.0
	next_gate = (next_gate + 1) % world.arena.gates.size()
	world.view.highlight_gate(next_gate)


func _watch_next() -> void:
	var count := duel.fighters.size()
	for n in range(1, count + 1):
		var i := (maxi(watching, me) + n) % count
		if i != me and (mission == null or i < mission.pilots) and (me < 0 or race or duel.fighters[i].team == mine().team) and duel.fighters[i].is_alive():
			watching = i
			return
	watching = -1


## Is the camera on one's own wreck?
func filming() -> bool:
	return crash_age >= 0.0 and (crash_age < (Brawl.AWAY + 0.5 if brawl else Mission.AWAY + 0.5 if mission and not stranded else WRECK_WATCH) or land != null and race == null)


## After being shot down: behind a team mate if one is left, else look at an enemy.
func _watch(dt: float) -> void:
	if _wreck and filming():
		_film_wreck(dt)
		return
	if story and story.film(dt):
		return
	if watching >= 0 and not duel.fighters[watching].is_alive():
		_lost_sight += dt
		if me >= 0 or _lost_sight > WRECK_SECONDS: # a spectator sees the end of it
			_lost_sight = 0.0
			_watch_next()
	if me < 0:
		camera.fov = settings.fov
	if watching >= 0:
		var place := places[watching]
		_chase_rotation = _chase_rotation.slerp(place.basis.get_rotation_quaternion(), 1.0 - exp(-5.0 * dt)).normalized()
		var behind := Transform3D(Basis(_chase_rotation), place.origin + _chase_rotation * WATCH_AWAY)
		if _cut:
			_cut = false
			_chase_rotation = place.basis.get_rotation_quaternion()
			behind = Transform3D(Basis(_chase_rotation), place.origin + _chase_rotation * WATCH_AWAY)
			camera.transform = behind
		if race:
			camera.fov = settings.fov
			behind.origin.y = maxf(behind.origin.y, land.ground_below(behind.origin).w + 3.0)
			if camera.position.distance_to(behind.origin) > 300.0:
				camera.transform = behind
		camera.transform = camera.transform.interpolate_with(behind, 1.0 - exp(-6.0 * dt)).orthonormalized()
		return
	if me < 0:
		return
	if mission:
		var there := camera.transform.looking_at(mission.giant_place(), camera.basis.y)
		camera.transform = camera.transform.interpolate_with(there, 1.0 - exp(-3.0 * dt)).orthonormalized()
		return
	for i in duel.fighters.size():
		if duel.is_foe(me, i):
			var turned := camera.transform.looking_at(places[i].origin, camera.basis.y)
			camera.transform = camera.transform.interpolate_with(turned, 1.0 - exp(-3.0 * dt)).orthonormalized()
			return


## Picks the side with the clearest view of the wreck, a little ahead of it.
func _place_wreck_camera() -> void:
	var at := _wreck.core.body.position
	var way := _wreck.core.body.velocity
	if land:
		way.y = 0.0
	way = way.normalized() if way.length() > 5.0 else (mine().flight.forward() * Vector3(1, 0, 1)).normalized()
	var side := way.cross(Vector3.UP).normalized() if absf(way.y) < 0.95 else Vector3.RIGHT
	var far := mine().stats.collision_radius * 3.2 + 12.0
	var places_to_stand: Array[Vector4] = [] # the way there and how good it is
	for turn: float in [0.8, -0.8, 1.4, -1.4, 0.2, 2.1, -2.1, 3.0]:
		for lift: float in [0.28, 0.75]:
			var off := (way * cos(turn) + side * sin(turn) + Vector3.UP * lift).normalized()
			# Staying low, ahead and to the side looks best, but not with a wall in the way.
			var score := _wreck_view(at, off, far) - absf(absf(turn) - 0.8) * 4.0 - lift * 8.0 + randf() * 3.0
			places_to_stand.append(Vector4(off.x, off.y, off.z, score))
	places_to_stand.sort_custom(func(a: Vector4, b: Vector4) -> bool: return a.w > b.w)
	var most := 0.0
	for p in places_to_stand: # the first with truly free sight, or else the one with the most
		var off := Vector3(p.x, p.y, p.z)
		var clear := _sight(at, off, far + 4.0)
		if clear > most:
			most = clear
			_wreck_side = off * clampf(clear - 4.0, 12.0, far)
		if clear >= far + 4.0:
			break
	_wreck_focus = at
	_wreck_cut = 0.0


## How good a place is to film from: metres of free sight, also to the left and right of the wreck.
func _wreck_view(at: Vector3, off: Vector3, far: float) -> float:
	var clear := duel.arena.ray(at + off * 3.0, off, far + 5.0)
	if clear < far * 0.6:
		return clear - 60.0
	var stand := at + off * far
	var score := clear
	for turn: float in [-0.5, 0.5]:
		score += 0.8 * duel.arena.ray(stand, (-off).rotated(Vector3.UP, turn), far)
	return score


## Metres of free sight from a wreck, looking closer than a shot does.
func _sight(at: Vector3, way: Vector3, far: float) -> float:
	var clear := minf(duel.arena.ray(at + way * 3.0, way, far) + 3.0, far)
	if land:
		var along := 4.0
		while along < clear:
			if land.above_ground(at + way * along) < 0.5:
				return along
			along += 3.0
	return clear


## The camera drifts round the wreck and keeps up with it as it tumbles on.
func _film_wreck(dt: float) -> void:
	if _wreck.hole:
		_film_hole(_wreck.hole, dt)
		return
	var live := dt * _pace()
	var core := _wreck.core.body
	_wreck_focus = (_wreck_focus + core.velocity * live).lerp(core.position, 1.0 - exp(-6.0 * dt))
	_wreck_side = _wreck_side.rotated(Vector3.UP, 0.22 * dt) * (1.0 + 0.05 * dt)
	_wreck_cut += dt
	var far := _wreck_side.length()
	var way := _wreck_side / far
	var clear := _sight(_wreck_focus, way, far + 2.0)
	if _wreck_cut > 0.15: # the camera itself lags behind the place meant for it
		var back := camera.position - _wreck_focus
		if _sight(_wreck_focus, back.normalized(), back.length()) < back.length() - 1.0:
			clear = 0.0
	if clear < far and _wreck_cut > 0.3: # something got in the way: cut to a better place
		_place_wreck_camera()
		far = _wreck_side.length()
		way = _wreck_side / far
		clear = far + 2.0
	var stand := _wreck_focus + _wreck_side
	if clear < far:
		stand = _wreck_focus + way * maxf(clear - 3.0, 10.0) + Vector3.UP * 2.0
	if land:
		stand.y = maxf(stand.y, land.ground_below(stand).w + 4.0)
	var here := stand if _wreck_cut < 0.1 else (camera.position + core.velocity * live).lerp(stand, 1.0 - exp(-7.0 * dt))
	if land:
		here.y = maxf(here.y, land.ground_below(here).w + 3.0)
	var jolt := Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * minf(_shake * _shake, 1.6) * 0.022
	camera.transform = Transform3D(Basis.IDENTITY, here).looking_at(_wreck_focus + Vector3.UP * 1.5)
	camera.basis = camera.basis * Basis.from_euler(jolt)
	camera.fov = lerpf(62.0, 54.0, smoothstep(0.0, 1.8, crash_age))


## The wreck is gone, so look at what swallowed it, drifting slowly away.
func _film_hole(hole: Arena.Well, dt: float) -> void:
	var out := (_wreck.core.body.position - hole.position).normalized()
	var side := out.cross(hole.axis).normalized()
	var away := (out + side * 0.7 + hole.axis * 0.35).normalized()
	var stand := hole.position + away * hole.radius * (3.0 + crash_age * 0.35)
	camera.position = stand if crash_age < 0.1 else camera.position.lerp(stand, 1.0 - exp(-4.0 * dt))
	camera.basis = Basis.looking_at(hole.position + out * hole.radius * 0.6 - camera.position, hole.axis)
	camera.fov = 62.0


## Width over height.
func _screen_shape() -> float:
	var size := get_viewport().get_visible_rect().size
	return size.x / maxf(size.y, 1.0)


func _place_camera(dt: float) -> void:
	_shake = move_toward(_shake, 0.0, dt * 2.0)
	if land is Cretaceous and flying(): # the ground growls as the blast comes near
		var blast: Impact = land.impact
		if blast.shelter > 0.0:
			_shake = maxf(_shake, 0.75 * minf(blast.shelter, 1.0))
		elif blast.chasing():
			_shake = maxf(_shake, 0.42 * (1.0 - smoothstep(60.0, 700.0, blast.gap)))
	if land is Mine and flying() and perils.gripped:
		_shake = maxf(_shake, 0.55)
	if not land: # whatever filmed last, a wreck or a story, had its own lens
		camera.fov = settings.fov
	if land and flying(): # the view widens with speed
		var rush := clampf(mine().flight.velocity.length() / mine().stats.boost_speed, 0.0, 1.0)
		camera.fov = lerpf(camera.fov, settings.fov + 12.0 * rush * rush, 1.0 - exp(-3.0 * dt))
	var jolt := Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * _shake * _shake
	if not flying():
		_watch(dt)
		return
	if not controls.mouse_looking():
		# The stick holds the view to one side; letting go brings it back.
		var glance := controls.stick("look_left", "look_right", "look_up", "look_down") * Vector2(2.4, 1.1) * settings.look_sensitivity
		glance = glance.clamp(Vector2(-2.7, -1.3), Vector2(2.7, 1.3))
		_free_look = _free_look.lerp(glance, 1.0 - exp(-10.0 * settings.look_sensitivity * dt))
	var look := Basis.from_euler(Vector3(-_free_look.y, -_free_look.x, 0))
	if settings.cockpit_view:
		_chase_rotation = places[me].basis.get_rotation_quaternion() # for a switch to the view from behind
		# The pilot's head lags a little behind the thrusters.
		_sway = _sway.lerp(-mine().flight.acceleration * 0.0007, 1.0 - exp(-7.0 * dt))
		camera.transform = places[me] * Transform3D(look, mine().stats.eye + _sway + jolt * 0.05)
		_models[me].fit_frame(camera.fov, _screen_shape())
	else:
		# The view turns after the ship, by this many seconds. At the strictest setting it is fixed to it.
		var lag := CHASE_LAG * (1.0 - settings.chase_follow)
		var heading := places[me].basis.get_rotation_quaternion()
		_chase_rotation = _chase_rotation.slerp(heading, 1.0 - exp(-dt / lag)).normalized() if lag > 0.001 else heading
		var basis := Basis(_chase_rotation) * look
		camera.transform = Transform3D(basis, places[me].origin + basis * (mine().stats.chase + jolt * 0.8))
		if land:
			camera.position.y = maxf(camera.position.y, land.ground_below(camera.position).w + 3.0)
