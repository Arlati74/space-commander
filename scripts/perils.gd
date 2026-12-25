class_name Perils
extends RefCounted
## What the mined moon does to the ship flown here. The maw: whoever comes within reach of its
## arms is seized and pulled down, and that is the end. And walls that are blown open as a ship
## comes near. No nodes; what happened is listed for the picture and sound to use.

const REACH := Vector2(76.0, 110.0) ## metres from the maw that its arms get to: to the side and up
const SECONDS := 1.5 ## from being seized to being eaten
const WARNING := 2.4 ## seconds before the ship is there
const NEAR := 62.0 ## metres beyond its reach that count as daring
const MAW_POINTS := 500
const SIREN := 2.1 ## seconds before the ship is at a wall that the siren starts
const BREACH_POINTS := 600
const AGAIN := 14.0 ## seconds before the same thing can happen again

var gripped := false
var grip := 0.0 ## seconds it has had the ship
var lair := Vector3.ZERO ## the mouth of the last maw that stirred, in whole-world metres
var warned := 0.0 ## seconds left of showing where it is
var _near := {} ## Alarm -> closest the ship came to being within reach, in metres, until it has passed
var _charges := {} ## Alarm -> [where in whole-world metres, whether it has gone off]
var _from := Vector3.ZERO ## where the ship was seized, in whole-world metres
var _pull := Vector3.ZERO ## where its speed would have taken it
var _clock := -INF


func reset(land: Mine) -> void:
	_near.clear()
	_charges.clear()
	warned = 0.0
	gripped = false
	grip = 0.0
	land.held = false


## Metres outside the reach of a maw, less than 0 within it. `off` counts from its mouth.
static func beyond(off: Vector3) -> float:
	var share := Vector2(Vector2(off.x, off.z).length() / REACH.x, maxf(off.y, 0.0) / REACH.y).length()
	return off.length() * (1.0 - 1.0 / maxf(share, 0.01))


## One step, after the ship has moved. Points are added to `run`.
func step(ship: Fighter, land: Mine, run: LowRun, dt: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if Solid.clock < _clock: # a new round
		reset(land)
	_clock = Solid.clock
	warned = maxf(warned - dt, 0.0)
	if not ship.is_alive():
		gripped = false
		land.held = false
		return out
	if gripped:
		_drag(ship, land, run, dt, out)
		return out
	var flight := ship.flight
	var whole := flight.position + land.shift()
	var speed := flight.velocity.length()
	var things := land.near(flight.position)
	if speed > 150.0:
		for o in land.near(flight.position + flight.velocity * 1.3):
			if o not in things:
				things.append(o)
	for o in things:
		if o.alarm == null:
			continue
		if o.kind == "maw":
			_maw(o, flight, whole, run, out)
			if gripped:
				land.held = true
				run.bumped()
				break
		elif o.kind == "blast":
			_blast(o, flight, whole, out)
	_go_off(whole, land, run, out)
	return out


func _maw(o: Surface.Obstacle, flight: FlightModel, whole: Vector3, run: LowRun, out: Array[Dictionary]) -> void:
	var mouth := o.at + o.alarm.middle
	var to := mouth - whole
	var speed := flight.velocity.length()
	var gap := beyond(-to)
	if gap < 0.0:
		gripped = true
		grip = 0.0
		lair = mouth
		_from = whole
		_pull = whole + (flight.velocity * 0.35).limit_length(130.0)
		_near.clear()
		out.append({"type": "seized", "at": flight.position})
		return
	if _near.has(o.alarm):
		if gap < _near[o.alarm]:
			_near[o.alarm] = gap
		elif gap > _near[o.alarm] + 30.0: # past it
			if speed > LowRun.FAST and _near[o.alarm] < NEAR:
				out.append(run.award("maw", MAW_POINTS))
			_near.erase(o.alarm)
		return
	var since := Solid.clock - o.alarm.at
	if since >= 0.0 and since < AGAIN or to.dot(flight.velocity) < 0.0 or to.length() > maxf(speed, 80.0) * WARNING or to.y < -330.0:
		return
	o.alarm.at = Solid.clock
	_near[o.alarm] = gap
	lair = mouth
	warned = WARNING
	out.append({"type": "stirred", "at": flight.position - whole + mouth})


## Down it goes, whatever the pilot does: a jerk, then ever faster toward the mouth.
func _drag(ship: Fighter, land: Mine, run: LowRun, dt: float, out: Array[Dictionary]) -> void:
	grip += dt
	var t := minf(grip / SECONDS, 1.0)
	var u := lerpf(t * (2.0 - t), t * t, smoothstep(0.0, 0.7, t)) # as fast as it came at first, then held back, then down
	var place := _from.lerp(_pull, u).lerp(_pull.lerp(lair, u), u)
	var flight := ship.flight
	var before := flight.position
	flight.position = place - land.shift()
	flight.position.y = maxf(flight.position.y, land.ground(flight.position.x, flight.position.z).w + 2.0)
	flight.velocity = (flight.position - before) / dt
	var toward := lair - place
	if toward.length() > 5.0:
		var facing := Basis.looking_at(toward.normalized(), Vector3.UP if absf(toward.normalized().y) < 0.98 else Vector3.RIGHT).get_rotation_quaternion()
		flight.rotation = flight.rotation.slerp(facing * Quaternion(Vector3.BACK, sin(grip * 9.0) * 0.35), 1.0 - exp(-4.5 * dt)).normalized()
	flight.turn_velocity = Vector3.ZERO
	run.bumped()
	if t >= 1.0:
		gripped = false
		land.held = false
		ship.hull = 0.0
		ship.deaths += 1
		out.append({"type": "destroyed", "by": -1, "eaten": true})


func _blast(o: Surface.Obstacle, flight: FlightModel, whole: Vector3, out: Array[Dictionary]) -> void:
	if _charges.has(o.alarm):
		return
	var to := o.at + o.alarm.middle - whole
	var since := Solid.clock - o.alarm.at
	if since >= 0.0 and since < AGAIN or to.dot(flight.velocity) < 0.0 or to.length() > maxf(flight.velocity.length(), 80.0) * SIREN:
		return
	o.alarm.at = Solid.clock
	_charges[o.alarm] = [o.at + o.alarm.middle, false]
	out.append({"type": "siren", "at": flight.position + to})


## Is what a ship would hit here about to be blown out of its way?
func opens(at: Vector3, land: Mine) -> bool:
	for charge: Array in _charges.values():
		if at.distance_to(charge[0] - land.shift()) < MineWorks.BREACH + 6.0:
			return true
	return false


## Charges that were set off, and who flies through the hole they make.
func _go_off(whole: Vector3, land: Mine, run: LowRun, out: Array[Dictionary]) -> void:
	for alarm: Solid.Alarm in _charges.keys():
		var charge: Array = _charges[alarm]
		var passed := Solid.clock - alarm.at
		if not charge[1] and passed >= MineWorks.BLOW_AFTER:
			charge[1] = true
			var across := land._slope(Vector2(charge[0].x, charge[0].z)).normalized()
			out.append({"type": "blown", "at": charge[0] - land.shift(), "across": Vector3(across.x, 0, across.y)})
		if charge[1] and whole.distance_to(charge[0]) < MineWorks.BREACH - 4.0:
			out.append(run.award("breach", BREACH_POINTS))
			_charges.erase(alarm)
		elif passed > 6.0:
			_charges.erase(alarm)
