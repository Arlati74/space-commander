extends SceneTree
## Rules of combat, checked without a display.
## godot --headless --path . -s tests/test_duel.gd

const DT := 1.0 / 60.0
var failures := 0
var checks := 0


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL: ", what)


func loadout(gun: String) -> Array[String]:
	return [gun]


func duel(a := "skua", b := "skua", gun := "pulse") -> Duel:
	return Duel.new(Arena.new(), [Fighter.new(a, loadout(gun)), Fighter.new(b, loadout(gun), 1)] as Array[Fighter])


func start(d: Duel) -> void:
	while d.phase == Duel.Phase.COUNTDOWN:
		d.step(DT)


func face_off(d: Duel, distance: float) -> void:
	start(d)
	var at := Vector3(0, 900, 0) # tests clear the rocks, so any place will do
	d.arena.rocks.clear()
	d.arena.blocks.clear()
	d.fighters[0].reset(Transform3D(Basis.IDENTITY, at))
	d.fighters[1].reset(Transform3D(Basis.IDENTITY, at + Vector3(0, 0, -distance)))


func _initialize() -> void:
	_slots(); _hits(); _tunnel(); _lead(); _energy(); _shield(); _match(); _ray(); _walls(); _ram(); _ai_input(); _gimbals(); _lag(); _skills(); _teams()
	print("%d checks, %d failed" % [checks, failures])
	quit(1 if failures else 0)


func _slots() -> void:
	var last := 1000.0
	for i in 3:
		var s := ShipStats.by_id(ShipStats.IDS[i])
		check(s.gun_slots.size() == i + 2, "%s has %d slots" % [s.id, i + 2])
		check(s.turn_rate.x < last, "%s turns slower than the ship before it" % s.id)
		last = s.turn_rate.x


func _hits() -> void:
	for gun in Blaster.IDS:
		var d := duel("skua", "skua", gun)
		face_off(d, 200.0)
		d.fighters[0].input.fire = true
		for t in 240:
			d.step(DT)
			if d.phase != Duel.Phase.FIGHT:
				break
		check(d.fighters[0].hits > 0, "%s hits a still target" % gun)
		check(not d.fighters[1].is_alive() or d.fighters[1].shield < d.fighters[1].stats.shield, "%s does damage" % gun)


func _tunnel() -> void:
	# A ship seen edge-on and crossing fast must still be struck.
	var d := duel()
	face_off(d, 300.0)
	var struck := 0
	for n in 200:
		d.shots.clear()
		var shot := Duel.Shot.new()
		shot.owner = 0
		shot.gun = "pulse"
		shot.life = 2.0
		shot.velocity = Vector3(0, 0, -950.0 - n)
		d.fighters[1].hull = 100
		var target := d.fighters[1].flight
		target.velocity = Vector3(320, 0, 0)
		target.position = Vector3(-320 * 0.3, 0, 0)
		shot.position = Vector3(0, 0, (950.0 + n) * 0.3)
		d.shots.append(shot)
		d.phase = Duel.Phase.ROUND_OVER # fly on without ending the round
		d.phase_left = 9.0
		var before := d.fighters[0].hits
		var hold := ShipInput.new()
		hold.coupled = false
		d.fighters[1].input = hold
		for t in 30:
			d.step(DT)
		struck += int(d.fighters[0].hits > before)
	check(struck == 200, "fast crossing shots never skip through: %d/200" % struck)


func _lead() -> void:
	var d := duel()
	face_off(d, 500.0)
	var a := d.fighters[0]
	var b := d.fighters[1]
	b.flight.velocity = Vector3(110, 40, 0)
	a.flight.velocity = Vector3(-30, 0, -60)
	var lead: Vector3 = Duel.lead_point(a, b, Blaster.ALL.pulse.speed)
	var way := (lead - a.flight.position).normalized() * Blaster.ALL.pulse.speed + a.flight.velocity
	var closest := 1e9
	for t in 200:
		var time := t * 0.005
		closest = minf(closest, (a.flight.position + way * time).distance_to(b.flight.position + b.flight.velocity * time))
	check(closest < 5.0, "the lead marker is where shots meet the target: %.2f m" % closest)


func _energy() -> void:
	for ship in ShipStats.IDS:
		var d := duel(ship, "skua", "pulse")
		face_off(d, 1400.0)
		d.fighters[1].flight.position.y = -900
		d.fighters[0].input.fire = true
		var t := 0.0
		while d.fighters[0].energy > 0.03 and t < 20:
			d.step(DT)
			t += DT
		check(absf(t - 7.0) < 0.9, "%s fires for about 7 s: %.1f" % [ship, t])


func _shield() -> void:
	var f := Fighter.new("skua", loadout("pulse"))
	f.reset(Transform3D.IDENTITY)
	f.take_damage(f.stats.shield + 10)
	var hurt := f.stats.hull - 10
	check(f.shield == 0 and f.hull == hurt, "damage passes through a spent shield")
	for t in 60 * 4:
		f.recover(DT)
	check(f.shield == 0, "the shield waits after a hit")
	for t in 60 * 8:
		f.recover(DT)
	check(f.shield == f.stats.shield and f.hull == hurt, "the shield refills and the hull does not")


func _match() -> void:
	var d := duel()
	var rounds := 0
	var finished := false
	for t in 60 * 120:
		if d.phase == Duel.Phase.FIGHT:
			d.fighters[1].hull = 0.0
		d.step(DT)
		for e in d.events:
			rounds += int(e.type == "round_over")
			finished = finished or e.type == "finished"
	check(finished and rounds == 3 and d.score[0] == 3, "three rounds win the match: %s" % [d.score])
	d = duel()
	start(d)
	d.fighters[0].hull = 0.0
	d.fighters[1].hull = 0.0
	d.step(DT)
	check(d.score == [0, 0], "a double kill scores nobody")


func _ray() -> void:
	var a := Arena.new()
	var clear := a.ray(a.duel_spawns[0].origin, -a.duel_spawns[0].basis.z, 1250.0, 10.0)
	check(clear >= 1250.0, "duelists start with a clear line: %.0f" % clear)
	var rock := a.rocks[4]
	var from := rock.position + Vector3(0, rock.radius + 12.0, 0)
	check(absf(a.ray(from, Vector3.DOWN, 500.0) - 12.0) < 0.1, "a ray stops at a rock")


func _walls() -> void:
	var d := duel()
	face_off(d, 200.0)
	var block := Arena.Block.new()
	block.transform = Transform3D(Basis.IDENTITY, Vector3(0, 900, -100))
	block.inverse = block.transform.affine_inverse()
	block.half = Vector3(40, 40, 2)
	d.arena.blocks.append(block)
	d.fighters[0].input.fire = true
	for t in 180:
		d.step(DT)
	check(d.fighters[0].hits == 0 and d.fighters[0].shots > 10, "walls stop shots")


func _ram() -> void:
	var d := duel()
	face_off(d, 60.0)
	d.fighters[0].flight.velocity = Vector3(0, 0, -150)
	d.fighters[0].input.coupled = false
	for t in 60:
		d.step(DT)
	check(d.fighters[0].since_hit < 5 and d.fighters[1].since_hit < 5, "ramming hurts both")
	check(d.fighters[0].flight.position.distance_to(d.fighters[1].flight.position) > 8.0, "ships do not overlap")


func _ai_input() -> void:
	var d := duel()
	var ai := AiPilot.new("ace", 3)
	var fired := 0
	for t in 60 * 40:
		var i := ai.think(d, 0, DT)
		check_quiet(absf(i.turn.x) <= 1.0 and absf(i.turn.y) <= 1.0 and absf(i.turn.z) <= 1.0)
		d.fighters[0].input = i
		fired += int(i.fire)
		d.step(DT)
	check(fired > 0, "the AI finds and shoots a still target")
	check(d.score[0] >= 1, "an ace beats a parked ship: %s" % [d.score])


## Turns the shooter so that the lead point sits this many degrees off the nose.
func off_nose(d: Duel, degrees: float) -> void:
	var a := d.fighters[0].flight
	a.rotation = Quaternion.IDENTITY
	var lead: Vector3 = Duel.lead_point(d.fighters[0], d.fighters[1], Blaster.ALL.pulse.speed)
	a.rotation = Basis.looking_at(lead - a.position).get_rotation_quaternion() * Quaternion(Vector3.UP, deg_to_rad(degrees))


func _gimbals() -> void:
	var d := duel()
	face_off(d, 400.0)
	var f := d.fighters[0]
	off_nose(d, 7.0)
	d.step(DT)
	check(not f.has_lock(), "no lock 7 degrees off")
	off_nose(d, 5.0)
	d.step(DT)
	check(not f.has_lock(), "no new lock at 5 degrees")
	off_nose(d, 3.0)
	d.step(DT)
	check(f.has_lock(), "a lock at 3 degrees")
	check(d.events.any(func(e: Dictionary) -> bool: return e.type == "lock" and e.on), "the lock is announced")
	for t in 20:
		d.step(DT)
	check(absf(rad_to_deg(f.gimbals[0].angle_to(Vector3.FORWARD)) - 3.0) < 0.1, "the guns swing onto the target")
	off_nose(d, 5.0)
	d.step(DT)
	check(f.has_lock(), "a held lock survives to 5 degrees")
	off_nose(d, 6.0)
	d.step(DT)
	check(not f.has_lock(), "and slips after that")
	for t in 20:
		d.step(DT)
	check(f.gimbals[0].is_equal_approx(Vector3.FORWARD), "free guns return to the nose")
	d.fighters[1].flight.position.z -= 5000
	off_nose(d, 0.0)
	d.step(DT)
	check(not f.has_lock(), "no lock out of range")
	# A mouse gets half the area
	d = duel()
	face_off(d, 400.0)
	f = d.fighters[0]
	f.input.gimbal = Pilot.MOUSE_GIMBAL
	check(absf(pow(f.input.gimbal, 2.0) - 0.5) < 0.01, "the mouse gimbal covers half the area")
	off_nose(d, 3.1)
	d.step(DT)
	check(not f.has_lock(), "a mouse gets no lock at 3.1 degrees")
	off_nose(d, 2.6)
	d.step(DT)
	check(f.has_lock(), "but does at 2.6")
	off_nose(d, 3.7)
	d.step(DT)
	check(f.has_lock(), "holds it to 3.7")
	off_nose(d, 4.1)
	d.step(DT)
	check(not f.has_lock(), "and loses it by 4.1")


func _lag() -> void:
	# The lag mark touches the target exactly when the nose is on the lead point.
	var d := duel()
	face_off(d, 500.0)
	d.fighters[1].flight.velocity = Vector3(90, 30, 20)
	d.fighters[0].flight.velocity = Vector3(-40, 0, -50)
	off_nose(d, 0.0)
	var lag: Vector3 = Duel.lag_point(d.fighters[0], d.fighters[1], Blaster.ALL.pulse.speed)
	check(lag.distance_to(d.fighters[1].flight.position) < 0.5, "lag mark on target means a hit: %.2f m off" % lag.distance_to(d.fighters[1].flight.position))
	off_nose(d, 3.0)
	lag = Duel.lag_point(d.fighters[0], d.fighters[1], Blaster.ALL.pulse.speed)
	check(lag.distance_to(d.fighters[1].flight.position) > 15.0, "and off target means a miss")
	# It trails the crosshair: it swings along with the nose, wherever the target is
	d.fighters[0].flight.velocity = Vector3.ZERO
	d.fighters[1].flight.velocity = Vector3.ZERO
	for turn: float in [0.0, 20.0, 80.0]:
		off_nose(d, turn)
		var way: Vector3 = Duel.lag_point(d.fighters[0], d.fighters[1], Blaster.ALL.pulse.speed) - d.fighters[0].flight.position
		check(way.angle_to(d.fighters[0].flight.forward()) < 0.001, "with nothing moving it sits on the crosshair, %d degrees off the target" % turn)
	d.fighters[1].flight.velocity = Vector3(90, 0, 0)
	var behind: Vector3 = d.fighters[0].flight.rotation.inverse() * (Duel.lag_point(d.fighters[0], d.fighters[1], Blaster.ALL.pulse.speed) - d.fighters[0].flight.position)
	var moving: Vector3 = d.fighters[0].flight.rotation.inverse() * Vector3(90, 0, 0)
	check(Vector2(behind.x, behind.y).dot(Vector2(moving.x, moving.y)) < 0.0, "and trails on the side away from the target's motion")


## Each level hits a target that hardly defends itself more often than the one before.
func _skills() -> void:
	var last := -1
	for skill: String in AiPilot.SKILLS:
		var hits := 0
		for seed_value in 4:
			var d := duel()
			d.arena.rocks.clear()
			d.arena.blocks.clear()
			face_off(d, 500.0)
			d.fighters[1].stats.hull = 1.0e6
			d.fighters[1].hull = 1.0e6
			var ai := AiPilot.new(skill, seed_value + 1)
			for t in 60 * 20:
				d.fighters[0].input = ai.think(d, 0, DT)
				d.fighters[1].input.thrust = Vector3(sin(t * DT * 0.7), 0, 0.4)
				d.step(DT)
			hits += d.fighters[0].hits
		check(hits > last, "%s hits more than the level below: %d" % [skill, hits])
		last = hits


func _teams() -> void:
	var everyone: Array[Fighter] = []
	for i in 8:
		everyone.append(Fighter.new("skua", loadout("pulse"), i % 2))
	var d := Duel.new(Arena.new(), everyone)
	for i in 8:
		for k in i:
			check(everyone[i].flight.position.distance_to(everyone[k].flight.position) > 40.0, "ships %d and %d start apart" % [k, i])
	start(d)
	d.step(DT)
	for i in 8:
		check(d.fighters[i].target >= 0 and d.fighters[d.fighters[i].target].team != i % 2, "fighter %d aims at the other team" % i)
	# Shots pass through friends
	d.arena.rocks.clear()
	d.arena.blocks.clear()
	for i in 8:
		everyone[i].flight.position = Vector3(0, 900 + i * 100, 500)
	everyone[0].reset(Transform3D(Basis.IDENTITY, Vector3(0, 0, 0)))
	everyone[2].reset(Transform3D(Basis.IDENTITY, Vector3(0, 0, -60)))
	everyone[1].reset(Transform3D(Basis.IDENTITY, Vector3(0, 0, -250)))
	everyone[0].input.fire = true
	everyone[0].input.target = 1
	for t in 40:
		d.step(DT)
	check(everyone[2].since_hit > 50.0 and everyone[1].since_hit < 5.0, "shots hit enemies and spare friends")
	everyone[0].input.fire = false
	# A chosen target holds until it dies
	everyone[0].input.target = 5
	d.step(DT)
	check(everyone[0].target == 5, "a chosen target is kept")
	everyone[5].hull = 0.0
	d.step(DT)
	check(everyone[0].target != 5 and everyone[0].target % 2 == 1, "and replaced once it is gone")
	# The round lasts until a whole team is down
	for i: int in [1, 3]:
		everyone[i].hull = 0.0
	d.step(DT)
	check(d.phase == Duel.Phase.FIGHT, "the round goes on while one is left")
	everyone[7].hull = 0.0
	d.step(DT)
	check(d.phase == Duel.Phase.ROUND_OVER and d.score == ([1, 0] as Array[int]), "and ends with the last one")
	for i: int in [1, 3, 5]:
		d.remove(i)
	check(d.phase != Duel.Phase.FINISHED, "a team plays on with one member")
	d.remove(7)
	check(d.phase == Duel.Phase.FINISHED, "a team that leaves forfeits")


var _quiet_bad := false
func check_quiet(ok: bool) -> void:
	if not ok and not _quiet_bad:
		_quiet_bad = true
		check(false, "AI commands stay in range")
