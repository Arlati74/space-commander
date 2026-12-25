class_name Yule
extends RefCounted
## What happens at the North Pole to the ship flown here: bears that rear up and walruses that burst
## out of the ice as it comes near, and Santa, who overtakes it now and then and loses presents in
## its way. They come down by parachute: fly round them, or shoot them open for points.
## No nodes; what happened is listed for the picture and sound to use.

const WAKES := { ## seconds of warning, metres that count as daring, and points
	"bear": [1.8, 95.0, 500],
	"walrus": [2.2, 90.0, 400],
}
const AGAIN := 14.0 ## seconds before the same animals can wake again
const FIRST := 14.0 ## seconds of flying before Santa comes
const PAUSE := 42.0 ## and between two visits
const SLOW := 150.0 ## m/s; he doesn't wait for anyone slower
const AHEAD := 950.0 ## metres he flies ahead of the ship, or
const AHEAD_SECONDS := 3.3 ## seconds of its flight, so that there is as much time at boost
const HIGH := 212.0 ## metres above the canyon floor: clear of the workshop's roof
const GIFTS := 6 ## on each visit
const GIFT_EVERY := 1.15 ## seconds: far enough apart to go round one after the other
const CLEAR := 190.0 ## metres from anything else there is to dodge
const VISIT := 18.0 ## seconds before he gives up on dropping the rest
const GIFT_POINTS := 750 ## for shooting one open; any one hit is enough
const AIM_HELP := 7.0 ## metres a shot may miss it by
const GIFT_NEAR := 42.0 ## metres from one that count as daring
const GIFT_NEAR_POINTS := 150

class Gift:
	var at: Vector3 ## its middle, in whole-world metres
	var half := 15.0
	var paper := 0
	var turned := Basis.IDENTITY
	var opens_at := 0.0 ## height at which its parachute opens
	var chute := 0.0 ## how far that is open, 0 to 1
	var closest := INF ## metres the ship came to it
	var landed := false
	var passed := false ## the ship did; that pays once

	## Metres from its surface to a place.
	func gap(whole: Vector3) -> float:
		return Solid.block(Vector3.ZERO, Vector3.ONE * half, turned).gap(whole - at).w

var warned := 0.0 ## seconds left of showing where an animal is
var beast := Vector3.ZERO ## where, in whole-world metres
var gifts: Array[Gift] = []
var visiting := false
var sleigh := Transform3D.IDENTITY ## in whole-world metres
var _near := {} ## Alarm -> [closest the ship came, in metres, kind], until it has passed
var _clock := -INF
var _wait := FIRST
var _since := 0.0 ## seconds he has been here
var _way := Vector3.FORWARD
var _canyon: NorthPole ## the land for which the canyon he flies along is the main one
var _next_gift := 0.0
var _dropped := 0
var _leaving := 0.0
var _rng := RandomNumberGenerator.new()


func reset() -> void:
	_near.clear()
	gifts.clear()
	_canyon = null
	warned = 0.0
	visiting = false
	_wait = FIRST


## One step, after the ship has moved. Points are added to `run`. Of the `shots`, those of `owner` count.
func step(ship: Fighter, land: NorthPole, run: LowRun, dt: float, shots: Array[Duel.Shot] = [], owner := 0) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if Solid.clock < _clock: # a new round
		reset()
	_clock = Solid.clock
	warned = maxf(warned - dt, 0.0)
	var flight := ship.flight
	var whole := flight.position + land.shift()
	_santa(flight, whole, land, ship.is_alive(), dt, out)
	_fall(land, whole, dt)
	if not ship.is_alive():
		return out
	_animals(flight, whole, land, run, out)
	_shoot(flight, land, run, shots, owner, out)
	_meet(ship, whole, land, run, dt, out)
	return out


func _animals(flight: FlightModel, whole: Vector3, land: NorthPole, run: LowRun, out: Array[Dictionary]) -> void:
	var speed := flight.velocity.length()
	var things := land.near(flight.position)
	if speed > 150.0:
		for o in land.near(flight.position + flight.velocity * 1.3):
			if o not in things:
				things.append(o)
	for o in things:
		if o.alarm == null:
			continue
		var alarm := o.alarm
		var rule: Array = WAKES[alarm.kind]
		var to := o.at + alarm.middle - whole
		var away := to.length()
		if _near.has(alarm):
			if away < _near[alarm]:
				_near[alarm] = away
			elif away > _near[alarm] + 25.0: # past it
				if speed > LowRun.FAST and _near[alarm] < rule[1]:
					out.append(run.award(alarm.kind, rule[2]))
				_near.erase(alarm)
			continue
		var since := Solid.clock - alarm.at
		if since >= 0.0 and since < AGAIN or away > maxf(speed, 80.0) * rule[0] or to.dot(flight.velocity) < 0.0 or absf(to.y) > 230.0:
			continue
		alarm.at = Solid.clock
		_near[alarm] = away
		warned = rule[0]
		beast = o.at + alarm.middle
		out.append({"type": "woken", "kind": alarm.kind, "at": flight.position + to})
	if _near.size() > 12:
		_near.clear()


# Santa --------------------------------------------------------------------------------------------

func _santa(flight: FlightModel, whole: Vector3, land: NorthPole, alive: bool, dt: float, out: Array[Dictionary]) -> void:
	var speed := flight.velocity.length()
	if not visiting:
		if not alive or speed < SLOW or whole.y > 420.0:
			return
		_wait -= dt
		if _wait > 0.0:
			return
		visiting = true
		_canyon = land.along_here(flight.position)
		_since = 0.0
		_dropped = 0
		_leaving = 0.0
		_next_gift = 0.0
		_way = Vector3(flight.velocity.x, 0, flight.velocity.z).normalized()
		_rng.seed = hash(whole.snapped(Vector3.ONE))
		var start := _canyon.canyon_ahead(flight.position, -_way, 260.0) + land.shift()
		sleigh = Transform3D(Basis.looking_at(_way), start + Vector3(0, HIGH + 60.0, 0))
		out.append({"type": "santa", "at": start - land.shift()})
		return
	_since += dt
	if land.along_here(flight.position) != _canyon and _leaving == 0.0 and _since > 1.0: # the ship has turned off
		_leaving = dt
	_canyon.origin = land.origin
	var gap := sleigh.origin - whole
	var ahead := maxf(AHEAD, minf(speed * AHEAD_SECONDS, 2300.0))
	var lead := Vector2(gap.x, gap.z).length() * (1.0 if gap.dot(_way) > 0.0 else -1.0)
	if not alive or speed < SLOW * 0.6 or _dropped >= GIFTS or _since > VISIT:
		_leaving += dt
	var pace := clampf(speed + (ahead - lead) * 0.85, 60.0, speed + 1100.0) + _leaving * 260.0
	var at := _canyon.canyon_ahead(sleigh.origin - land.shift(), _way, maxf(pace * dt, 0.5)) + land.shift()
	var flat := Vector3(at.x - sleigh.origin.x, 0, at.z - sleigh.origin.z)
	if flat.length() > 0.01:
		_way = flat.normalized()
	var high := at.y + HIGH + 6.0 * sin(_since * 1.7) + _leaving * _leaving * 60.0
	at.y = lerpf(sleigh.origin.y, high, 1.0 - exp(-2.5 * dt))
	var level := Vector3(_way.x, clampf((at.y - sleigh.origin.y) / maxf(pace * dt, 0.5), -0.5, 0.8), _way.z).normalized()
	var turn := sleigh.basis.get_rotation_quaternion().slerp(Basis.looking_at(level).get_rotation_quaternion(), 1.0 - exp(-4.0 * dt))
	sleigh = Transform3D(Basis(turn), at)
	if _leaving > 3.0:
		visiting = false
		_wait = PAUSE
		return
	_next_gift -= dt
	if _leaving > 0.0 or lead < ahead * 0.72 or _next_gift > 0.0:
		return
	_drop(land, out)


## Only where there is room to go round it: not in the workshop, nor beside something else.
func _drop(land: NorthPole, out: Array[Dictionary]) -> void:
	var spot := Vector2(sleigh.origin.x, sleigh.origin.z)
	var slope := _canyon._slope(spot).normalized()
	if land._indoors_around(spot, 260.0) > 0 or _canyon._caves.close_by(_canyon, spot, 260.0):
		return
	var room := land.floor_at(spot.x, spot.y)
	var aside := (1.0 if _dropped % 2 else -1.0) * _rng.randf_range(0.0, 0.62) * room
	var foot := Vector3(spot.x + slope.x * aside, 0, spot.y + slope.y * aside)
	foot.y = land.height(foot.x, foot.z)
	for up: float in [35.0, 85.0, 135.0]:
		if land.room_around(foot + Vector3(0, up, 0) - land.shift(), 70.0) < 45.0:
			return
	for o in land.near(foot - land.shift()): # one thing to dodge at a time
		if o.kind in NorthPoleWorks.KINDS and Vector2(o.at.x, o.at.z).distance_to(spot) < CLEAR:
			return
	var gift := Gift.new()
	gift.half = _rng.randf_range(13.0, 17.0)
	gift.at = Vector3(foot.x, sleigh.origin.y - 24.0, foot.z)
	gift.paper = _rng.randi() % NorthPoleWorks.TOYS.size()
	gift.turned = Basis(Vector3.UP, _rng.randf() * TAU)
	gift.opens_at = foot.y + _rng.randf_range(62.0, 104.0)
	gifts.append(gift)
	_dropped += 1
	_next_gift = GIFT_EVERY
	out.append({"type": "dropped", "at": gift.at - land.shift()})


func _fall(land: NorthPole, whole: Vector3, dt: float) -> void:
	for gift: Gift in gifts.duplicate():
		if gift.landed:
			gift.chute = maxf(gift.chute - dt * 1.5, 0.0)
		else:
			gift.chute = move_toward(gift.chute, 1.0 if gift.at.y < gift.opens_at else 0.0, dt * 3.0)
			gift.at.y -= lerpf(125.0, 9.0, gift.chute) * dt
			gift.turned = gift.turned.rotated(Vector3.UP, 0.5 * dt)
			var ground := land.height(gift.at.x, gift.at.z) + gift.half * 0.9
			if gift.at.y < ground:
				gift.at.y = ground
				gift.landed = true
		if gift.at.distance_to(whole) > 3000.0:
			gifts.erase(gift)


func _shoot(flight: FlightModel, land: NorthPole, run: LowRun, shots: Array[Duel.Shot], owner: int, out: Array[Dictionary]) -> void:
	if gifts.is_empty():
		return
	var shift := land.shift()
	for shot in shots:
		if shot.owner != owner or shot.life <= 0.0:
			continue
		for gift in gifts:
			var hit := false
			for time: float in [-1.0 / 60.0, -0.5 / 60.0, 0.0, 0.5 / 60.0]:
				hit = hit or gift.gap(shot.position + shot.velocity * minf(time, shot.life) + shift) < AIM_HELP
			if not hit:
				continue
			shot.life = 0.0
			shot.solid = false
			gifts.erase(gift)
			out.append({"type": "unwrapped", "at": gift.at - shift, "paper": gift.paper})
			var paid := run.prize("gift", GIFT_POINTS, flight.velocity.length())
			paid.merge({"type": "trick", "who": owner})
			out.append(paid)
			break


## They are as hard as they are large.
func _meet(ship: Fighter, whole: Vector3, land: NorthPole, run: LowRun, dt: float, out: Array[Dictionary]) -> void:
	var speed := ship.flight.velocity.length()
	for gift: Gift in gifts.duplicate():
		if gift.at.distance_to(whole) > 140.0 and gift.closest == INF:
			continue
		var away: float = minf(gift.gap(whole), gift.gap(whole - ship.flight.velocity * dt * 0.5))
		if away < ship.stats.collision_radius * 0.6:
			gifts.erase(gift)
			ship.hull = 0.0
			ship.deaths += 1
			run.bumped()
			out.append({"type": "unwrapped", "at": gift.at - land.shift(), "paper": gift.paper})
			out.append({"type": "destroyed", "by": -1, "why": "crash"})
			return
		if gift.passed:
			continue
		if away < gift.closest:
			gift.closest = away
		elif gift.closest < INF and away > gift.closest + 15.0:
			if gift.closest < GIFT_NEAR and speed > LowRun.FAST:
				var paid := run.prize("gift_by", GIFT_NEAR_POINTS, speed)
				paid.merge({"type": "trick", "who": 0})
				out.append(paid)
			gift.passed = true
