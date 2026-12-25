class_name Wilds
extends RefCounted
## What the Cretaceous does to the ship flown here: animals that wake as it comes near, geysers
## that throw it up, and the asteroid. No nodes; what happened is listed for the picture and sound to use.

const REX_WARNING := 1.75 ## seconds before the ship is there
const FLOCK_WARNING := 1.0
const AGAIN := 14.0 ## seconds before the same animals can wake again
const REX_POINTS := 500
const REX_DOWN := 1000 ## points for shooting it, at normal speed; any one hit is enough, as it goes by fast
const AIM_HELP := 14.0 ## metres a shot may miss it by: it goes by fast
const REX_NEAR := 120.0 ## metres from its jaws that count as daring
const FLOCK_POINTS := 300
const FLOCK_NEAR := 75.0
const RIDE_POINTS := 300
const THROW := 170.0 ## m/s^2 inside a jet of water
const THROWN := 150.0 ## m/s upward at most

var warned := 0.0 ## seconds left of showing where a predator is
var hunter := Vector3.ZERO ## where, in whole-world metres
var riding := false ## a geyser, right now
var _felled: Array[Solid.Alarm] = []
var _near := {} ## Alarm -> closest the ship came, in metres, until it has passed
var _clock := -INF
var _ride_wait := 0.0


## A new run: the animals are alive again, the sky is clear and the asteroid starts over.
func reset(land: Cretaceous) -> void:
	_near.clear()
	for alarm in _felled: # alive again for the next run
		alarm.fell = INF
	_felled.clear()
	warned = 0.0
	riding = false
	land.impact = Impact.new()


## One step, after the ship has moved. Points are added to `run`. Of the `shots`, those of `owner` count.
func step(ship: Fighter, land: Cretaceous, run: LowRun, dt: float, shots: Array[Duel.Shot] = [], owner := 0) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if Solid.clock < _clock: # a new round
		reset(land)
	_clock = Solid.clock
	var flight := ship.flight
	var alive := ship.is_alive()
	var whole := flight.position + land.shift()
	for what in land.impact.step(whole, flight.velocity, ship.stats.cruise_speed, alive, dt):
		var said := {"type": "asteroid", "what": what}
		if what == "outrun":
			said.merge(run.award("outrun", Impact.POINTS))
		elif what == "caught":
			run.bumped()
			run.combo = 0
		out.append(said)
	warned = maxf(warned - dt, 0.0)
	if not alive:
		riding = false
		return out
	if land.impact.shelter > 0.0: # lifted clear of the ground, and pushed along
		flight.velocity += (Vector3.UP * (30.0 if land.above_ground(flight.position) < 110.0 else 0.0) + land.impact.ahead * 25.0) * dt
	_hunt(flight, land, run, shots, owner, out)
	_animals(flight, whole, land, run, out)
	_geysers(flight, land, run, dt, out)
	return out


func _animals(flight: FlightModel, whole: Vector3, land: Cretaceous, run: LowRun, out: Array[Dictionary]) -> void:
	var speed := flight.velocity.length()
	var things := land.near(flight.position)
	if speed > 200.0:
		for o in land.near(flight.position + flight.velocity * 1.3):
			if o not in things:
				things.append(o)
	for o in things:
		if o.alarm == null or o.alarm.fell < INF:
			continue
		var alarm := o.alarm
		var to := o.at + alarm.middle - whole
		var away := to.length()
		if _near.has(alarm):
			if away < _near[alarm]:
				_near[alarm] = away
			elif away > _near[alarm] + 20.0: # past it
				var close: float = _near[alarm]
				_near.erase(alarm)
				if speed > LowRun.FAST and close < (REX_NEAR if alarm.kind == "rex" else FLOCK_NEAR):
					out.append(run.award(alarm.kind, REX_POINTS if alarm.kind == "rex" else FLOCK_POINTS))
			continue
		var since := Solid.clock - alarm.at
		if since >= 0.0 and since < AGAIN:
			continue
		var warning := REX_WARNING if alarm.kind == "rex" else FLOCK_WARNING
		if away > maxf(speed, 80.0) * warning or to.dot(flight.velocity) < 0.0 or absf(to.y) > 260.0:
			continue
		alarm.at = Solid.clock
		_near[alarm] = away
		if alarm.kind == "rex":
			warned = warning
			hunter = o.at + alarm.middle
		out.append({"type": "woken", "kind": alarm.kind, "at": o.at + alarm.middle - land.shift()})
	if _near.size() > 12:
		_near.clear()


## The player's shots against a T. rex. What is around the shots counts, not around the ship: they reach
## animals that are still far ahead of it.
func _hunt(flight: FlightModel, land: Cretaceous, run: LowRun, shots: Array[Duel.Shot], owner: int, out: Array[Dictionary]) -> void:
	if shots.is_empty():
		return
	var prey := {}
	var looked := {}
	for shot in shots:
		var chunk := land.chunk_at(shot.position)
		if shot.owner != owner or looked.has(chunk):
			continue
		looked[chunk] = true
		for o in land.near(shot.position):
			if o.alarm and o.alarm.kind == "rex" and o.alarm.fell == INF:
				prey[o] = true
	for o: Surface.Obstacle in prey:
		var foot := o.at - land.shift()
		for shot in shots:
			if shot.owner != owner or shot.life <= 0.0 or shot.position.distance_to(foot) > o.reach + 20.0:
				continue
			if not _meets(shot, o, foot):
				continue
			shot.life = 0.0
			shot.solid = false
			o.alarm.fell = Solid.clock
			_felled.append(o.alarm)
			_near.erase(o.alarm)
			warned = 0.0
			out.append({"type": "felled", "at": shot.position})
			var paid := run.prize("rex_down", REX_DOWN, flight.velocity.length())
			paid.merge({"type": "trick", "who": owner})
			out.append(paid)
			break


## Does it come close to the animal in this step or the next, before it ends? Its trees don't stop shots.
func _meets(shot: Duel.Shot, o: Surface.Obstacle, foot: Vector3) -> bool:
	for part in o.parts:
		if part.hard and part.motion:
			for time: float in [-1.0 / 60.0, -0.5 / 60.0, 0.0, 0.5 / 60.0, 1.0 / 60.0]:
				if part.gap(shot.position + shot.velocity * minf(time, shot.life) - foot).w < AIM_HELP:
					return true
	return false


func _geysers(flight: FlightModel, land: Cretaceous, run: LowRun, dt: float, out: Array[Dictionary]) -> void:
	var before := riding
	riding = land.geyser_under(flight.position)
	_ride_wait -= dt
	if not riding:
		return
	flight.velocity.y = maxf(flight.velocity.y, minf(flight.velocity.y + THROW * dt, THROWN))
	if not before and _ride_wait <= 0.0:
		_ride_wait = 3.0
		out.append(run.award("geyser", RIDE_POINTS))
