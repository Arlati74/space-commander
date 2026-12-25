class_name AiChaser
extends AiRacer
## An AI for a Chase. On the run it flies like a racer, and boosts when a hunter is close.
## Hunting, it does too, close behind, and shoots when it has a clear line. Only where the
## runner left the canyons does it keep to the way they came.

const AIM := { ## `wobble` in degrees, `near` how close it likes to follow in metres, `rest` seconds between bursts, `most` its share of top speed
	"cadet": {"wobble": 3.6, "near": 440.0, "rest": 1.6, "most": 0.94, "burst": 0.4},
	"rookie": {"wobble": 2.9, "near": 390.0, "rest": 1.1, "most": 0.97, "burst": 0.6},
	"pilot": {"wobble": 2.0, "near": 340.0, "rest": 0.6, "most": 1.0, "burst": 0.9},
	"ace": {"wobble": 1.0, "near": 270.0, "rest": 0.3, "most": 1.0, "burst": 1.4},
}
const SHOOT := 850.0 ## metres
const OFF_TRAIL := 170.0 ## metres from the runner's way at which it finds its own

var _aim: Dictionary
var _clear_for := 0.0 ## seconds the runner has been in plain sight
var _clear := false
var _tick := randi() % 60 # so that they don't all look around in the same step
var _at := -1 ## the mark on the runner's trail beside it
var _room_that_way := false
var _leaves := false ## the trail leads out of the canyon
var _cycle := 0.0
var _phase := randf() * TAU
var _was := Vector3.INF ## in whole-world metres
var doing := "" ## what it steers by right now, for tests


func _init(skill_id: String, on: Surface) -> void:
	super(skill_id, on)
	_aim = AIM[skill_id]


func think(race: Race, who: int) -> ShipInput:
	var chase := race as Chase
	var me := chase.fighters[who]
	var here := me.flight.position + chase.land.shift()
	if _was.distance_to(here) > 120.0: # brought back somewhere else
		_forget()
	_was = here
	_tick += 1
	if not me.is_alive() or chase.runner < 0 or chase.runner == who or not chase.fighters[chase.runner].is_alive():
		return super(race, who)
	_get_ready(race, who)
	_plan_ahead(race, me.flight)
	if _plan == null:
		return ShipInput.new()
	return _hunt(chase, me, here, chase.trails[chase.runner])


## The mark on the trail nearest to a place, or -1.
func _place_on(trail: PackedVector3Array, here: Vector3) -> int:
	if trail.size() < 3:
		return -1
	var best := -1
	var least := INF
	for n in trail.size():
		var far := trail[n].distance_squared_to(here)
		if far < least:
			least = far
			best = n
	return best


func _hunt(chase: Chase, me: Fighter, here: Vector3, trail: PackedVector3Array) -> ShipInput:
	const DT := 1.0 / 60.0
	var ship := me.flight
	var foe := chase.fighters[chase.runner]
	var to := foe.flight.position - ship.position
	var far := to.length()
	var speed := ship.velocity.length()
	if _tick % 12 == 0:
		_clear = far < SHOOT * 1.3 and chase.land.ray(ship.position, to / far, far) >= far - 12.0
	_clear_for = _clear_for + DT if _clear else 0.0
	if _tick % 6 == 0:
		_at = _place_on(trail, here)
		if _at >= 0 and trail[_at].distance_to(here) > OFF_TRAIL:
			_at = -1
		_leaves = _at >= 0 and _outside(trail[_ahead(trail, _at, here, maxf(speed * 0.9, 150.0))])
	doing = "own way"
	var input: ShipInput
	if _leaves and _at < trail.size():
		doing = "trail"
		input = _follow(ship, here, trail, _at)
	else:
		input = CanyonPilot.steer(chase.land, ship, _plan, skill.boost and far > 480.0 and ship.boost_level > 0.3, true)
	# Closing in, but not past
	var pace := foe.flight.velocity.length() + (far - float(_aim.near)) * 0.45
	if to.dot(ship.velocity) < 0.0: # flown past already
		pace = 0.0
	input.limiter = minf(input.limiter, clampf(pace / me.stats.cruise_speed, 0.4, _aim.most))
	if _blind():
		input.limiter = 0.45
		input.boost = false
	var aiming := false
	var astray := lerpf(0.1, 0.24, smoothstep(20.0, 40.0, _plan.tight)) # radians it dares to turn away from its way
	if _clear_for > 0.25 and far < SHOOT and not input.boost and (_plan.tight > 18.0 or _leaves):
		var lead: Variant = Duel.lead_point(me, foe, Blaster.ALL[me.guns[0]].speed)
		if lead != null:
			var way: Vector3 = (lead - ship.position).normalized()
			var time := chase.clock + _phase
			var off := deg_to_rad(_aim.wobble)
			way = (way + ship.rotation * Vector3(sin(time * 1.3) + 0.5 * sin(time * 2.9), cos(time * 1.1) + 0.5 * sin(time * 3.3), 0) * off).normalized()
			# Only where the way stays clear, also of what is beside it
			if way.angle_to(_plan.way if not _leaves else ship.forward()) < astray:
				if _tick % 4 == 0:
					_room_that_way = _open(chase.land, ship, way)
				if _room_that_way:
					aiming = true
					doing = "aiming"
					var local := ship.rotation.inverse() * way
					input.turn.y = clampf(atan2(local.x, -local.z) * 5.0, -1, 1)
					input.turn.x = clampf(atan2(local.y, -local.z) * 5.0, -1, 1)
	_cycle += DT
	if _cycle > _aim.burst + _aim.rest:
		_cycle = 0.0
	input.fire = (aiming or _clear_for > 0.25 and far < SHOOT) and me.has_lock() and _cycle < _aim.burst and me.energy > 0.08
	return input


## Is a place on the trail far from the canyon that the plan leads through?
func _outside(at: Vector3) -> bool:
	var least := INF
	var height := 0.0
	for middle in _plan.middles:
		var aside := Vector2(at.x - middle.x, at.z - middle.z).length()
		if aside < least:
			least = aside
			height = at.y - middle.y
	return least > 150.0 or height > 260.0


## Along the way the runner flew.
func _follow(ship: FlightModel, here: Vector3, trail: PackedVector3Array, at: int) -> ShipInput:
	var speed := ship.velocity.length()
	var next := _ahead(trail, at, here, maxf(speed * 0.42, 85.0))
	var want := (trail[next] - here).normalized()
	want = (want + (want - ship.velocity / maxf(speed, 1.0)) * 0.7).normalized()
	var local := ship.rotation.inverse() * want
	var input := ShipInput.new()
	input.thrust.z = 1.0
	input.turn.y = clampf(atan2(local.x, -local.z) * 3.5, -1, 1)
	input.turn.x = clampf(atan2(local.y, -local.z) * 3.5, -1, 1)
	input.turn.z = clampf((ship.rotation * Vector3.RIGHT).y * 2.0, -1, 1)
	return input


## The first mark from number `at` on that is so far from a place, or the last.
static func _ahead(trail: PackedVector3Array, at: int, from: Vector3, far: float) -> int:
	for n in range(at, trail.size()):
		if trail[n].distance_squared_to(from) >= far * far:
			return n
	return trail.size() - 1


## Is there room for the next second when turning that way?
static func _open(land: Surface, ship: FlightModel, way: Vector3) -> bool:
	for time: float in [0.35, 0.65, 0.95]:
		var there := ship.position + (ship.velocity.normalized() * 0.5 + way * 0.5) * ship.velocity.length() * time
		if land.above_ground(there) < 18.0 or land.wall_gap(there) < 16.0 or land.room_around(there, 40.0) < 20.0:
			return false
	return true


func _dares(race: Race, who: int) -> bool:
	var chase := race as Chase
	var me := race.fighters[who]
	if chase.runner != who:
		return false
	for i in race.fighters.size():
		if i != who and race.fighters[i].is_alive() and race.fighters[i].flight.position.distance_to(me.flight.position) < 420.0:
			return true
	return me.since_hit < 1.5
