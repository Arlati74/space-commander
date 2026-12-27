class_name AiHunter
extends AiPilot
## A wingman in the hunt for the Leviathan. It keeps out of the beast's way, shoots sores from
## the side they are on, flies into the open mouth for the heart, and gets out in time.

const STAND_OFF := 175.0 ## metres from a sore
const INSIDE := 420.0 ## metres behind the neck: here it stops and shoots at the heart
const LEAVE := 8.5 ## seconds before the jaws shut

var _part := -1
var _entering := false ## the mouth is straight ahead


func think(duel: Duel, who: int, dt: float) -> ShipInput:
	var hunt := duel as Hunt
	var me := duel.fighters[who]
	var ship := me.flight
	var mouth := hunt.beast.frame(Leviathan.NECK, hunt.arena.time)
	var local := mouth.affine_inverse() * ship.position
	var inside := hunt.is_inside(who)
	if not inside:
		var away := _out_of_its_way(hunt, who, mouth, local)
		if away != Vector3.ZERO:
			return _go(ship, ship.position + away * 500.0, away * 280.0, true)
	var foe := duel.foe_of(who)
	var bothered := me.since_hit < 2.0 or me.shield < me.stats.shield * 0.35
	var busy := foe != null and foe.kind == Fighter.ALIEN and foe.flight.position.distance_to(ship.position) < (600.0 if bothered else 230.0)
	if hunt.sores_left() == 0:
		return _go_for_the_heart(hunt, who, mouth, local, inside, dt)
	if busy:
		return super(duel, who, dt)
	_find_part(hunt, who)
	if _part < 0:
		return super(duel, who, dt)
	return _attack(hunt, who, hunt.part(_part), dt)


## Like any other pilot.
func fight(duel: Duel, who: int, dt: float) -> ShipInput:
	return super.think(duel, who, dt)


## To the side, if its mouth is coming this way.
func _out_of_its_way(hunt: Hunt, who: int, mouth: Transform3D, local: Vector3) -> Vector3:
	var hungry := hunt.mood == Hunt.Mood.STALK or hunt.mood == Hunt.Mood.LUNGE
	if hunt.is_open() or hunt.mood == Hunt.Mood.STALK and hunt.mood_left > hunt.level.stalk - skill.react * 2.0 - 0.4:
		return Vector3.ZERO
	var ahead := -local.z
	if ahead < 60.0 or ahead > (1100.0 if hungry else 620.0):
		return Vector3.ZERO
	var aside := Vector2(local.x, local.y)
	if aside.length() > (300.0 if hungry else 210.0) and not (hunt.prey == who and aside.length() < ahead * 0.5):
		return Vector3.ZERO
	var velocity := mouth.basis.inverse() * hunt.fighters[who].flight.velocity
	var way := aside.normalized() + Vector2(velocity.x, velocity.y) / 90.0 # on the way it is already going
	return mouth.basis * Vector3(way.x, way.y, 0.15).normalized() if way.length() > 0.05 else mouth.basis.x


func _find_part(hunt: Hunt, who: int) -> void:
	_tick += 1
	if _part >= 0 and hunt.fighters[_part].is_alive() and _tick % 120 != 0:
		return
	_part = -1
	var least := INF
	for i in range(hunt.first_part(), hunt.fighters.size() - 1):
		if hunt.fighters[i].is_alive():
			var far := hunt.fighters[i].flight.position.distance_to(hunt.fighters[who].flight.position)
			for k in hunt.pilots:
				if k != who and hunt.fighters[k].target == i:
					far += 350.0
			if far < least:
				least = far
				_part = i


func _attack(hunt: Hunt, who: int, sore: Part, dt: float) -> ShipInput:
	var ship := hunt.fighters[who].flight
	var at := Leviathan.SORES[sore.index]
	var here := hunt.beast.frame(at.x, hunt.arena.time)
	var out := (here.basis * Leviathan.on_skin(at.x, at.y)).normalized()
	var spot := sore.flight.position + out * STAND_OFF
	var to := ship.position - here.origin
	var side := to.slide(here.basis.z)
	var clear := out.dot(side.normalized()) > 0.45
	if not clear: # round its body first
		var round_way := (side.normalized() + out * 0.9).normalized()
		spot = here.origin + round_way * (Leviathan.girth(at.x) + 230.0)
	var pace := (spot - ship.position) * 0.9
	return _fly_and_shoot(hunt, who, sore, spot, sore.flight.velocity + pace.limit_length(230.0), clear, dt)


## Holds a speed in the world, points at a part of the beast, and shoots once it can.
func _fly_and_shoot(hunt: Mission, who: int, goal: Part, spot: Vector3, velocity: Vector3, clear: bool, dt: float) -> ShipInput:
	var me := hunt.fighters[who]
	var ship := me.flight
	var far := spot.distance_to(ship.position)
	var input := _go(ship, spot, velocity, far > 600.0)
	input.target = hunt.fighters.find(goal) if clear else -1
	var to := goal.flight.position - ship.position
	if to.length() > 700.0 or not clear:
		return input
	_time += dt
	var wobble := deg_to_rad(skill.wobble) * 0.6
	var error := Vector2(sin(_time * 1.3 + _phase.x), cos(_time * 1.1 + _phase.y)) * wobble
	var speed: float = Blaster.ALL[me.guns[0]].speed
	var aim := to + (goal.flight.velocity - ship.velocity) * to.length() / speed
	input.turn = Vector3.ZERO
	_steer(input, ship, ship.rotation.inverse() * aim.normalized(), error, Vector3.ZERO)
	_saving = me.energy < 0.08 or _saving and me.energy < 0.55
	_locked_for = _locked_for + dt if me.has_lock() else 0.0
	input.fire = not _saving and _locked_for > float(skill.react) and to.length() < 520.0
	return input


## Flies towards a place at this velocity, around rocks and the beast.
func _go(ship: FlightModel, spot: Vector3, velocity: Vector3, hurry: bool) -> ShipInput:
	var input := ShipInput.new()
	input.limiter = 1.0
	var limit := ship.stats.boost_speed if hurry and ship.boost_level > 0.2 and not ship.boost_locked else ship.stats.cruise_speed
	input.boost = limit > ship.stats.cruise_speed
	input.thrust = ship.rotation.inverse() * velocity / limit
	input.thrust.z = -input.thrust.z
	input.thrust = input.thrust.limit_length(1.0)
	_steer(input, ship, ship.rotation.inverse() * (spot - ship.position).normalized(), Vector2.ZERO, Vector3.ZERO)
	return input


func _go_for_the_heart(hunt: Hunt, who: int, mouth: Transform3D, local: Vector3, inside: bool, dt: float) -> ShipInput:
	var ship := hunt.fighters[who].flight
	var drift := mouth.basis.z * -hunt.beast.speed(hunt.arena.time)
	var late := hunt.mood != Hunt.Mood.GAPE or hunt.mood_left < LEAVE
	var aside := Vector2(local.x, local.y + 10.0).length()
	var room := 40.0 + 0.35 * maxf(-local.z - 120.0, 0.0)
	_entering = local.z < -100.0 and local.z > -900.0 and aside < room * (1.7 if _entering else 1.0)
	if inside or _entering:
		if late and hunt.mood != Hunt.Mood.DEAD: # out, straight ahead
			var out := mouth * Vector3(local.x * 0.3, -14.0, minf(local.z, -60.0) - 330.0) if local.z < 60.0 else hunt.beast.frame(Leviathan.NECK + local.z - 100.0, hunt.arena.time).origin
			return _go(ship, out, (out - ship.position).normalized() * 280.0, true)
		var d := minf(Leviathan.NECK + local.z + 130.0, Leviathan.NECK + 250.0)
		var next := hunt.beast.frame(d, hunt.arena.time).origin if d > Leviathan.NECK else mouth * Vector3(0, -8, local.z + 130.0)
		var pace := (next - ship.position).normalized() * clampf((250.0 - local.z) * 0.8, -30.0, 90.0)
		if not inside:
			pace *= clampf(1.5 - 1.5 * aside / room, 0.0, 1.0)
		var side := mouth.basis * Vector3(local.x, local.y + 10.0, 0) if local.z < 0.0 else Vector3.ZERO
		return _fly_and_shoot(hunt, who, hunt.heart(), next, drift + pace - side * 0.55, local.z > 40.0, dt)
	if late:
		var wait := mouth * (Vector3(local.x, local.y, 0).normalized() * 420.0 + Vector3(0, 0, -300))
		var foe := hunt.foe_of(who)
		if foe and foe.kind == Fighter.ALIEN and foe.flight.position.distance_to(ship.position) < 700.0:
			return super.think(hunt, who, dt)
		return _go(ship, wait, (wait - ship.position) * 0.6, false)
	# Round to the front of it, and then in
	var spot := mouth * Vector3(0, -10, -460)
	if local.z > -300.0:
		spot = mouth * (Vector3(local.x, local.y, 0).normalized() * 430.0 + Vector3(0, 0, -480))
	return _go(ship, spot, drift + (spot - ship.position) * 0.5, spot.distance_to(ship.position) > 700.0)
