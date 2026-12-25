class_name AiWing
extends AiPilot
## A wingman in the mission. Between dogfights it flies into the bubble and goes for the
## generators, later for the weak spots, and it tries to be elsewhere when the railgun fires.

const STAND_OFF := 150.0 ## metres above a generator from which to shoot at it
const WARY := 45.0 ## metres from the line of fire that are too close

var _goal := -1 ## the part of the carrier it is after
var _nerve := 0.0 ## seconds until it sees that the gun has it


func think(duel: Duel, who: int, dt: float) -> ShipInput:
	var mission := duel as Mission
	var ship := duel.fighters[who].flight
	var away := _off_line(mission, ship)
	_nerve = float(skill.react) + 0.1 if away == Vector3.ZERO else _nerve - dt
	if away != Vector3.ZERO and _nerve <= 0.0:
		var out := ship.rotation.inverse() * away
		var input := ShipInput.new()
		input.thrust = Vector3(out.x, out.y, -out.z)
		input.boost = true
		input.target = duel.fighters[who].target
		return input
	var goal := _find_goal(mission, who)
	var foe := duel.foe_of(who)
	# Fighters are left alone unless they are a nuisance: the carrier only sends more of them.
	var bothered: bool = duel.fighters[who].since_hit < 2.0 or duel.fighters[who].shield < duel.fighters[who].stats.shield * 0.35
	var busy := foe != null and foe.kind == Fighter.ALIEN and foe.flight.position.distance_to(ship.position) < (650.0 if bothered else 260.0)
	if goal < 0 or duel.is_foe(who, goal) or busy:
		if goal >= 0 and not busy:
			_want = goal
		return super(duel, who, dt)
	return _approach(mission, ship, mission.part(goal), dt)


## The way out of the railgun's line of fire, or zero if it is not in it.
func _off_line(mission: Mission, ship: FlightModel) -> Vector3:
	if mission.rail != Mission.Rail.LOCKED:
		return Vector3.ZERO
	var line := mission.rail_line()
	var then := ship.position + ship.velocity * mission.rail_left
	var near := Geometry3D.get_closest_point_to_segment(then, line[0], line[1])
	if near.distance_to(then) > WARY:
		return Vector3.ZERO
	var off := (then - near).slide(mission.rail_aim)
	return off.normalized() if off.length() > 1.0 else mission.rail_aim.cross(Vector3.UP).normalized()


## The closest generator, or later the closest weak spot.
func _find_goal(mission: Mission, who: int) -> int:
	if _tick % 60 != 0 and _goal >= 0 and mission.fighters[_goal].is_alive():
		return _goal
	_goal = -1
	var least := INF
	for i in range(mission.pilots + mission.slots, mission.fighters.size()):
		if mission.fighters[i].is_alive():
			var far := mission.fighters[i].flight.position.distance_to(mission.fighters[who].flight.position)
			for k in mission.pilots: # they share the work
				if k != who and mission.fighters[k].target == i:
					far += 250.0
			if far < least:
				least = far
				_goal = i
	return _goal


func _approach(mission: Mission, ship: FlightModel, part: Part, dt: float) -> ShipInput:
	var input := ShipInput.new()
	input.limiter = skill.pace
	input.target = -1
	_time += dt
	_tick += 1
	var up := (Carrier.GENERATORS[part.index] - Carrier.FEET[part.index]).normalized() if part.generator else (part.place() - Vector3(part.place().x, 0, part.place().z)).normalized()
	var spot := part.flight.position + part.flight.rotation * up * STAND_OFF
	if _tick % THINK_EVERY == 0:
		_avoid = _find_danger(mission.arena, ship)
	var to := spot - ship.position
	var local := ship.rotation.inverse() * to.normalized()
	_steer(input, ship, local, Vector2.ZERO, Vector3.ZERO)
	input.thrust = Vector3(local.x, local.y, -local.z)
	input.boost = to.length() > 700.0 and ship.boost_level > 0.3
	if _avoid != Vector3.ZERO:
		var away := ship.rotation.inverse() * _avoid
		input.thrust = Vector3(away.x, away.y, -away.z)
		input.boost = false
	return input


func _best_range(me: Fighter, foe: Fighter) -> float:
	return 190.0 if foe.kind == Fighter.PART else super(me, foe)
