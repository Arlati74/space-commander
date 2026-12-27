class_name BreachStory
extends RefCounted
## What the players see and hear of Jupiter 2011, beyond the ships themselves: the recording
## with its voices and titles, the sounds of the keys, and the camera on whoever stays behind.

const STARTS := 26984.0 ## 07:29:44, in seconds since midnight
const VOICES := {"COMMANDER": ["mumble_a", 0.86], "PILOT": ["mumble_b", 1.05], "ENGINEER": ["mumble_c", 0.95], "COMMS": ["mumble_b", 1.22]}
const AFTER := 3.4 ## seconds the camera stays where they were

var session: Session
var mission: Breach
var tape: Tape
var view: VaultView
var _ended := false
var _snaps := 0.0 ## so that a hundred keys don't break at once
var _breaths := 0.0
var _gone_at := INF


func _init(of: Session) -> void:
	session = of
	mission = of.mission as Breach
	tape = of.tape
	view = (of.world.view as SpaceView).vault
	if tape:
		tape.reset()
		tape.on = true
		tape.clock = STARTS
		if not tape.spoke.is_connected(_voice):
			tape.spoke.connect(_voice)


func stop() -> void:
	if tape:
		tape.on = false
		tape.reset()
		if tape.spoke.is_connected(_voice):
			tape.spoke.disconnect(_voice)


func _voice(who: String, _text: String) -> void:
	session.sounds.play("radio_open")
	var voice: Array = VOICES.get(who, ["mumble_b", 0.95])
	session.sounds.play(voice[0], 0.0, voice[1] * randf_range(0.96, 1.04))


## The view may have been built anew, when the look of the game changes.
func follow(dt: float) -> void:
	view = (session.world.view as SpaceView).vault
	_snaps = maxf(_snaps - dt, 0.0)
	if tape:
		tape.on = session.boarding == null and not session.resting
		tape.clock = STARTS + mission.clock
		tape.decay = [0.0, 0.10, 0.18, 0.30, 0.34, 0.5, 0.6][mission.act]
	if is_filming() and mission.arena.time > mission.held_at + 0.6 and not mission.gone:
		_breaths -= dt
		if _breaths <= 0.0:
			_breaths = 2.1
			session.sounds.play("breath")
	if mission.act == Breach.Act.DONE and mission.phase_left < 3.6 and not _ended and tape and mission.phase == Duel.Phase.ROUND_OVER:
		_ended = true
		tape.stop_tape("WE DON'T TALK ABOUT 2011.")
		session.sounds.play("static_burst")


# Whoever stays behind ---------------------------------------------------------------------------

## Is this the ship that someone got out of?
func is_empty_ship(i: int) -> bool:
	return i >= 0 and mission.held_at < INF and mission.volunteer == i


## Is the camera with whoever holds the lock?
func is_filming() -> bool:
	if session.me < 0 or not is_empty_ship(session.me):
		return false
	if mission.act == Breach.Act.DONE and _gone_at < INF: # they are owed the sight of it
		return true
	return mission.arena.time < minf(_gone_at + AFTER, mission.held_at + Breach.HOLDS + AFTER + 2.0)


func film(dt: float) -> bool:
	if not is_filming():
		return false
	var t := mission.arena.time - mission.held_at
	var here := VaultView.holder(t)
	var camera := session.camera
	var stand: Vector3
	var focus: Vector3
	var last := VaultView.holder(99.0)
	if _gone_at < INF: # back and away from it, and round to the giant
		var after := minf(mission.arena.time - _gone_at, 9.0)
		stand = last.origin + Vector3(-30.0 - after * 9.0, 26.0 + after * 6.0, 90.0 + after * 40.0)
		focus = last.origin.lerp(Vault.DOCKED + mission.vault.giant.bow, smoothstep(1.0, 2.6, after))
	else: # they come floating towards it, and then it is over their shoulder
		var close := smoothstep(Breach.FLOAT - 1.0, Breach.FLOAT + 0.8, t)
		var round_it := (t - Breach.FLOAT) * 0.045
		var ahead := (last.origin - VaultView.holder(0.0).origin).normalized()
		stand = (here.origin + ahead * 4.6 + Vector3(0.9, 1.7, 0.0)).lerp(last * Vector3(2.0 - round_it * 1.4, 2.0, 3.7 - round_it), close)
		focus = (here * Vector3(0.0, 1.0, 0.0)).lerp(last * Vector3(-0.4, 1.7, -9.0), close)
	var jolt := Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * (minf(session._shake * session._shake, 1.0) * 0.02 + 0.0016)
	var goal := Transform3D(Basis.IDENTITY, stand).looking_at(focus)
	var hold := 1.0 - exp(-14.0 * dt) if camera.position.distance_to(stand) < 60.0 else 1.0
	camera.transform = Transform3D(Basis(camera.basis.get_rotation_quaternion().slerp(goal.basis.get_rotation_quaternion(), hold)) * Basis.from_euler(jolt), camera.position.lerp(stand, hold))
	camera.fov = 62.0
	return true


# What happened -----------------------------------------------------------------------------------

func _far(at: Vector3, share := 0.35, most := 500.0) -> float:
	return minf(session.camera.position.distance_to(at) * share, most)


func _title(top: String, big: String) -> void:
	if tape:
		tape.title_card(top, big, 3.4)
	else:
		session._hud.shout(big, Ui.WHITE, 2.4)


func _is_me(who: int) -> bool:
	return who >= 0 and who == session.me


## Shows one piece of news, if it is of this story.
func tells(e: Dictionary) -> bool:
	var hud := session._hud
	var sounds := session.sounds
	var effects := session._effects
	match e.type:
		"course", "pour", "drift":
			if e.type == "pour":
				var from: Vector3 = Vault.LOCK if mission.act >= Breach.Act.RISE else Vault.WRECK
				sounds.play("key_jingle", _far(from, 0.15, 300.0), 0.8)
				effects.sparks(from, Vector3(0, 0, 30), VaultView.GOLD, 30, 130.0, 3.0, 1.8)
		"act": _tell_act(e.act)
		"tape":
			var line: Array = Breach.LINES[e.line]
			var who: String = line[0]
			var color := Ui.WHITE
			if who == "":
				who = mission.fighters[mission.volunteer].title if mission.volunteer >= 0 else ""
				who = who if who else "PILOT"
				color = Ui.ORANGE
			else:
				color = Breach.CREW[["COMMANDER", "PILOT", "ENGINEER", "COMMS"].find(who)]
			if tape:
				tape.say(who, line[1], 0.0, color)
		"snap":
			_show_snaps(e)
		"gnaw":
			effects.sparks(e.at, mission.fighters[e.who].flight.velocity, VaultView.GOLD, 6, 40.0, 0.8, 0.6)
			if _is_me(e.who):
				hud.hurt((e.at - session.camera.position).normalized())
				sounds.play("key_bite", 0.0, randf_range(0.9, 1.15))
				session.controls.rumble(0.4, 0.4, 0.12)
				session._shake = maxf(session._shake, 0.45)
				if tape:
					tape.glitch(0.35, 0.18)
		"clang":
			effects.sparks(e.at, Vector3.ZERO, Color(1.0, 0.85, 0.5), 3, 45.0, 0.7, 0.35)
			if e.by == session.me and not e.has("soft"):
				hud.blocked()
				if _snaps <= 0.0:
					_snaps = 0.09
					sounds.play("key_clang", _far(e.at, 0.3, 300.0), randf_range(0.9, 1.1))
		"burst_out":
			for n in 7:
				effects.blast(Vault.WRECK + Vector3(randfn(0, 60), randfn(0, 16), randfn(0, 50)), Vector3.ZERO, randf_range(14.0, 34.0))
			sounds.play("explosion", _far(Vault.WRECK, 0.15, 250.0), 0.5)
			sounds.play("key_scream", _far(Vault.WRECK, 0.1, 160.0), 0.9)
			_jolt(1.0, 0.7)
		"mood": _show_mood(e.mood, e.prey)
		"jam":
			var rock := mission.vault.boulders[e.index]
			hud.toast("IT IS STUCK. SHOOT ITS FACE", Ui.ORANGE, 3.0)
			sounds.play("key_jam", _far(rock.position, 0.2, 300.0))
			effects.sparks(rock.position, Vector3.ZERO, Color(0.8, 0.75, 0.7), 40, rock.radius * 1.2, rock.radius * 0.07, 2.0)
			_jolt(0.6, 0.4)
		"crush":
			var rock := mission.vault.boulders[e.index]
			effects.blast(rock.position, Vector3.ZERO, minf(rock.radius * 0.35, 30.0))
			for n in 3:
				effects.sparks(rock.position + Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)) * rock.radius * 0.5, Vector3.ZERO, Color(0.62, 0.52, 0.46), 14, rock.radius * 0.9, rock.radius * 0.10, 2.4)
			sounds.play("impact", _far(rock.position, 0.35, 800.0), 0.5)
		"scream":
			sounds.play("key_scream", _far(mission.giant_place(), 0.1, 200.0), 1.05)
			if tape:
				tape.glitch(0.7, 0.8)
			_jolt(0.6, 0.6)
		"key_lost":
			view.break_in_two(view.key, mission.arena.time)
			hud.shout("KEY BROKEN", Ui.ORANGE, 2.6)
			effects.blast(e.at, Vector3.ZERO, 34.0)
			effects.sparks(e.at, Vector3.ZERO, VaultView.GOLD, 90, 150.0, 2.4, 2.6)
			sounds.play("giant_break", _far(e.at, 0.15, 250.0), 1.35)
			if e.by >= 0:
				hud.feed("%s  >  THE KEY" % mission.fighters[e.by].title.to_upper(), Ui.ORANGE)
			_jolt(0.8, 0.8)
		"rises":
			sounds.play("giant_call")
			sounds.play("rumble", 60.0, 0.8)
			if tape:
				tape.glitch(1.0, 1.4)
			_jolt(0.9, 1.6)
		"tooth":
			var at := mission.tooth(e.index).flight.position
			mission.tooth(e.index).hull = 0.0
			effects.blast(at, Vector3.ZERO, 34.0)
			effects.sparks(at, Vector3.ZERO, VaultView.GOLD, 70, 150.0, 5.0, 2.6)
			sounds.play("explosion", _far(at, 0.25), 0.7)
			sounds.play("key_snap", _far(at, 0.2, 300.0), 0.55)
			if e.by == session.me:
				hud.hit_marker(true)
				session.controls.rumble(0.5, 0.4, 0.4)
			if e.by >= 0:
				hud.feed("%s  >  TOOTH" % mission.fighters[e.by].title.to_upper(), Ui.ORANGE)
			if e.left > 0:
				hud.toast("TOOTH BROKEN  -  %d LEFT" % e.left, Ui.ORANGE, 2.6)
				sounds.play("combo", 0.0, 1.0 + (5 - e.left) * 0.12)
			else:
				hud.shout("SHOOT ITS FACE", Ui.ORANGE, 2.2)
				sounds.play("key_scream", 60.0, 0.6)
		"dock":
			sounds.play("giant_call", _far(mission.giant_place(), 0.15, 260.0), 0.8)
			hud.toast("IT IS GOING FOR THE LOCK" if mission.act == Breach.Act.GIANT else "NOTHING HURTS IT NOW", Ui.RED, 3.4)
		"clunk":
			sounds.play("lock_clunk")
			_jolt(1.0, 0.9)
			if tape:
				tape.glitch(0.9, 0.7)
			hud.shout("NOTCH %d OF 3" % e.index if e.index < 3 else "THE DOOR IS OPEN", Ui.RED, 2.4)
			for n in 10:
				effects.sparks(Vault.LOCK + Vector3(cos(TAU * n / 10), sin(TAU * n / 10), 0) * Vault.PLUG, Vector3(0, 0, 60), Color(1.0, 0.8, 0.4), 10, 90.0, 6.0, 2.0)
		"thrown":
			hud.shout("THROWN OUT", Ui.ORANGE, 2.2)
			sounds.play("key_scream", 80.0, 0.6)
			sounds.play("impact", 0.0, 0.5)
			_jolt(0.7, 0.6)
		"leave": _show_leaving(e.pilot)
		"gone": _show_end_of(e.pilot)
		"broken":
			mission.hull = 0.0
			mission.vault.giant.here = false
			view.break_in_two(view.giant, mission.arena.time)
			hud.shout("GIANT KEY BROKEN", Ui.ORANGE, 4.0)
			hud.toast("MISSION COMPLETE", Ui.WHITE, 7.0)
			sounds.play("giant_break")
			sounds.play("rumble", 0.0, 0.8)
			for n in 10:
				effects.blast(mission.giant_place() + Vector3(randfn(0, 60), randfn(0, 170), randfn(0, 170)), Vector3.ZERO, randf_range(30.0, 60.0))
			effects.sparks(mission.giant_place(), Vector3.ZERO, VaultView.GOLD, 120, 420.0, 9.0, 4.0)
			for s in mission.vault.shoals:
				s.whole = 0
			_jolt(1.5, 1.6)
		_:
			return false
	return true


func _jolt(strong: float, seconds: float) -> void:
	session._shake = maxf(session._shake, strong)
	session.controls.rumble(minf(strong, 1.0), minf(strong, 1.0) * 0.7, seconds)


func _tell_act(act: int) -> void:
	var sounds := session.sounds
	match act:
		Breach.Act.SWARM:
			if tape:
				tape.glitch(1.0, 0.7)
			sounds.play("static_burst")
			_title("ACT ONE", "07:30")
		Breach.Act.KEY:
			_title("ACT TWO", "THE KEY")
			sounds.play("key_jam", 260.0, 0.6)
		Breach.Act.GIANT:
			_title("ACT THREE", "THE GIANT KEY")
			session._hud.toast("", Ui.WHITE, 0.0)
		Breach.Act.SACRIFICE:
			_title("IT WILL NOT BREAK", "ONE STAYS BEHIND")
			sounds.play("key_scream", 0.0, 0.5)
			sounds.play("alarm")


func _show_mood(mood: int, prey: int) -> void:
	var sounds := session.sounds
	var big := mission.act != Breach.Act.KEY
	match mood:
		Breach.Mood.AIM:
			if _is_me(prey):
				sounds.play("rail_charge", 40.0, 1.2)
				session.controls.rumble(0.4, 0.2, 0.6)
			elif prey >= 0:
				session._hud.feed("IT POINTS AT %s" % mission.fighters[prey].title.to_upper(), Ui.RED)
		Breach.Mood.STILL:
			if _is_me(prey):
				sounds.play("locked")
				session.controls.rumble(0.7, 0.5, 0.4)
		Breach.Mood.CHARGE, Breach.Mood.SWEEP:
			sounds.play("giant_call" if big else "key_scream", _far(mission.giant_place(), 0.15, 260.0), 1.25 if big else 1.2)
			sounds.play("whoosh", _far(mission.giant_place(), 0.1, 200.0), 0.6)
		Breach.Mood.TURN, Breach.Mood.STUCK:
			sounds.play("lock_turn")
			if mood == Breach.Mood.TURN:
				session._hud.shout("SHOOT ITS FACE", Ui.ORANGE, 1.8)
			_jolt(0.5, 1.0)


func _show_snaps(e: Dictionary) -> void:
	var s := mission.vault.shoals[e.shoal]
	var time := mission.arena.time
	var shown := 0
	for k in s.count:
		if e.keys >> k & 1 and s.course.legs and s.is_out(k, time):
			var at := s.place(k, time)
			effects_of_key(at, shown)
			shown += 1
			if shown > 10:
				break
	if not shown:
		return
	if e.by == session.me and session.me >= 0:
		session._hud.hit_marker(true)
	if _snaps <= 0.0 or e.by == session.me and _snaps < 0.04:
		_snaps = 0.07
		session.sounds.play("key_snap", _far(s.hub, 0.35, 600.0) if e.by != session.me else _far(s.hub, 0.12, 160.0), randf_range(0.9, 1.15))
	if s.whole == 0 and mission.act != Breach.Act.DONE and e.by >= 0:
		session._hud.feed("%s  >  SWARM" % mission.fighters[e.by].title.to_upper(), Ui.ORANGE)


func effects_of_key(at: Vector3, n: int) -> void:
	session._effects.sparks(at, Vector3.ZERO, VaultView.GOLD if n % 3 else Color(1.0, 0.95, 0.8), 7, 38.0, 1.3, 0.9)


func _show_leaving(who: int) -> void:
	var hud := session._hud
	_gone_at = INF
	session.sounds.play("airlock", 0.0 if _is_me(who) else 160.0)
	if who >= 0:
		var f := mission.fighters[who]
		f.hull = 0.0
		f.flight.velocity = Vector3.ZERO
		f.flight.turn_velocity = Vector3.ZERO
		f.input = ShipInput.new()
		if session._models[who]:
			session._models[who].set_cockpit_view(false)
	if _is_me(who):
		hud.reset()
		session.crash_age = -1.0
		session._wreck = null
		session._watch_next()
		_breaths = 0.0
	else:
		hud.toast("%s IS HOLDING THE LOCK" % (mission.fighters[who].title.to_upper() if who >= 0 else "THE ENGINEER"), Ui.ORANGE, 4.0)


func _show_end_of(who: int) -> void:
	_gone_at = mission.arena.time
	var at := VaultView.holder(99.0).origin
	session._effects.blast(at + Vector3(0, 2, 2), Vector3.ZERO, 20.0)
	for n in 5:
		session._effects.sparks(at + Vector3(randfn(0, 6), randfn(0, 6), randfn(0, 4) + 6.0), Vector3(0, 0, 14), VaultView.GOLD if n % 2 else Color(1.0, 0.95, 0.85), 30, 60.0, 1.2, 2.4)
	session.sounds.play("explosion", 0.0 if _is_me(who) else _far(at, 0.12, 300.0), 0.7)
	session.sounds.play("flatline")
	_jolt(1.0, 1.0)
	if tape:
		tape.glitch(1.0, 1.0)
	var called := mission.fighters[who].title.to_upper() if who >= 0 else "THE ENGINEER"
	session._hud.feed("THE KEYS  >  %s" % called, Ui.RED)
	if _is_me(who):
		session._hud.toast("YOU HELD IT. NOW IT IS UP TO THEM", Ui.ORANGE, 6.0)
	else:
		session._hud.toast("FINISH IT FOR %s" % called, Ui.ORANGE, 5.0)


func tell_loss(e: Dictionary) -> void:
	var lost := mission.fighters[e.who].title.to_upper()
	var keyed: bool = e.get("keyed") == true
	var eaten: bool = e.get("keys") == true
	if _is_me(e.who):
		session._hud.toast("THE KEY WENT THROUGH YOU" if keyed else "TAKEN APART BY THE KEYS" if eaten else "YOU CRASHED" if e.by < 0 else "SHOT DOWN", Ui.RED, Session.WRECK_WATCH)
	session._hud.feed(("THE BIG KEY  >  %s" if keyed else "THE KEYS  >  %s" if eaten else "%s CRASHED" if e.by < 0 else "KEY  >  %s") % lost, Ui.RED)
