class_name Perils
extends RefCounted
## What the mined moon does to the ship flown here. The maw: whoever comes near it, however high
## above, is seized and pulled down, and that is the end. Only shooting it dead or the other side of the canyon helps. And walls that are blown open as a ship
## comes near. No nodes; what happened is listed for the picture and sound to use.

const REACH := 70.0 ## metres to the side that its arms get to, at any height above it
## Bursts it takes from each kind of gun, about a second of steady fire. Guns that fire together count as one.
const BURSTS := {"cannon": 2, "pulse": 5, "repeater": 10, "scatter": 2}
const DOWN_POINTS := 1000
const BODY := Vector2(48.0, 260.0) ## what a shot has to pass through to hit it: metres to the side and up
const SECONDS := 1.5 ## from being seized to being eaten
const WARNING := 3.2 ## seconds before the ship is there
const NEAR := 62.0 ## metres beyond its reach that count as daring
const MAW_POINTS := 500
const SIREN := 2.1 ## seconds before the ship is at a wall that the siren starts
const BREACH_POINTS := 600
const AGAIN := 14.0 ## seconds before the same thing can happen again

var gripped := false
var grip := 0.0 ## seconds it has had the ship
var lair := Vector3.ZERO ## the mouth of the last maw that stirred, in whole-world metres
var warned := 0.0 ## seconds left of showing where it is
var health := 1.0 ## what is left of the maw that was hit last or stirred last
var _wounded: Solid.Alarm
var _hits := {} ## gun -> when a burst of it last counted
var _felled: Array[Solid.Alarm] = []
var _near := {} ## Alarm -> closest the ship came to being within reach, in metres, until it has passed
var _charges := {} ## Alarm -> [where in whole-world metres, whether it has gone off]
var _from := Vector3.ZERO ## where the ship was seized, in whole-world metres
var _pull := Vector3.ZERO ## where its speed would have taken it
var _clock := -INF


func reset(land: Mine) -> void:
	_near.clear()
	_charges.clear()
	for alarm in _felled: # alive again for the next run
		alarm.fell = INF
	_felled.clear()
	_wounded = null
	_hits.clear()
	health = 1.0
	warned = 0.0
	gripped = false
	grip = 0.0
	land.held = false


## Metres outside the reach of a maw, less than 0 within it. `off` counts from its mouth.
static func beyond(off: Vector3) -> float:
	return Vector2(off.x, off.z).length() - REACH


## One step, after the ship has moved. Points are added to `run`. Of the `shots`, those of `owner` count.
func step(ship: Fighter, land: Mine, run: LowRun, dt: float, shots: Array[Duel.Shot] = [], owner := 0) -> Array[Dictionary]:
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
		for ahead: float in [1.3, 2.6]:
			for o in land.near(flight.position + flight.velocity * ahead):
				if o not in things:
					things.append(o)
	_shoot(things, flight, land, run, shots, owner, out)
	for o in things:
		if o.alarm == null:
			continue
		if o.kind == "maw" and o.alarm.fell == INF:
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
	var flat := Vector2(to.x, to.z)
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
			if speed > LowRun.FAST and _near[o.alarm] < NEAR and to.y > -BODY.y:
				out.append(run.award("maw", MAW_POINTS))
			_near.erase(o.alarm)
		return
	var since := Solid.clock - o.alarm.at
	if since >= 0.0 and since < AGAIN or flat.dot(Vector2(flight.velocity.x, flight.velocity.z)) < 0.0 or flat.length() > maxf(speed, 80.0) * WARNING:
		return
	o.alarm.at = Solid.clock
	_near[o.alarm] = gap
	lair = mouth
	if _wounded != o.alarm:
		_wounded = o.alarm
		health = 1.0
	warned = WARNING
	out.append({"type": "stirred", "at": flight.position - whole + mouth})


## The player's shots against a maw. It can be hit from as far as a gun carries.
func _shoot(things: Array[Surface.Obstacle], flight: FlightModel, land: Mine, run: LowRun, shots: Array[Duel.Shot], owner: int, out: Array[Dictionary]) -> void:
	for shot in shots:
		if shot.owner != owner or shot.life <= 0.0:
			continue
		for o in things:
			if o.kind != "maw" or o.alarm.fell < INF:
				continue
			if not _meets(shot, o.at + o.alarm.middle - land.shift()):
				continue
			shot.life = 0.0
			shot.solid = false
			if _wounded != o.alarm:
				_wounded = o.alarm
				health = 1.0
				_hits.clear()
			var every: float = 1.0 / Blaster.ALL[shot.gun].rate
			if Solid.clock - _hits.get(shot.gun, -INF) > every * 0.6: # others of the same burst add nothing
				_hits[shot.gun] = Solid.clock
				health -= 1.0 / BURSTS.get(shot.gun, 5)
			if health > 0.001:
				out.append({"type": "stung", "at": shot.position})
				break
			health = 0.0
			warned = 0.0
			o.alarm.fell = Solid.clock
			_felled.append(o.alarm)
			_near.erase(o.alarm)
			out.append({"type": "felled", "at": shot.position})
			out.append(run.award("maw_down", DOWN_POINTS))
			break


## Does it pass through the arms in this step or the one before?
static func _meets(shot: Duel.Shot, mouth: Vector3) -> bool:
	for time: float in [-1.0 / 60.0, -0.5 / 60.0, 0.0, 0.5 / 60.0, 1.0 / 60.0]:
		var off := shot.position + shot.velocity * minf(time, shot.life) - mouth
		if Vector2(off.x, off.z).length() < BODY.x and off.y > -12.0 and off.y < BODY.y:
			return true
	return false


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
