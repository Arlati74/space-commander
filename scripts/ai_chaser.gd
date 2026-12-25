class_name AiChaser
extends AiRacer
## An AI for a Chase. On the run it flies like a racer, and boosts when a hunter is close.
## Hunting, it keeps to the way the runner came, and shoots when it has a clear line.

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
var _tick := 0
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
		_finish()
		_plan = null
		_next = null
	_was = here
	_tick += 1
	if not me.is_alive() or chase.runner < 0 or chase.runner == who or not chase.fighters[chase.runner].is_alive():
		return super(race, who)
	var trail := chase.trails[chase.runner]
	var at := _place_on(trail, here)
	if at < 0 or trail[at].distance_to(here) > OFF_TRAIL:
		doing = "own way"
		var own := super(race, who)
		own.limiter = 1.0
		return own
	return _hunt(chase, me, here, trail, at)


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


func _hunt(chase: Chase, me: Fighter, here: Vector3, trail: PackedVector3Array, at: int) -> ShipInput:
	const DT := 1.0 / 60.0
	var ship := me.flight
	var foe := chase.fighters[chase.runner]
	var to := foe.flight.position - ship.position
	var far := to.length()
	var speed := ship.velocity.length()
	if _tick % 5 == 0:
		_clear = far < SHOOT * 1.3 and chase.land.ray(ship.position, to / far, far) >= far - 12.0
	_clear_for = _clear_for + DT if _clear else 0.0
	# Along the way the runner flew
	var next := _ahead(trail, at, here, maxf(speed * 0.42, 85.0))
	var goal := trail[next]
	var bend := 0.0
	var from := next
	for n in 3: # the sharpest one in the next two seconds
		var later := _ahead(trail, from, trail[from], maxf(speed * 0.4, 80.0))
		if trail[later].distance_to(trail[from]) > 30.0:
			bend = maxf(bend, (trail[from] - (here if n == 0 else goal)).angle_to(trail[later] - trail[from]))
		goal = trail[from]
		from = later
	goal = trail[next]
	var want := (goal - here).normalized()
	var aiming := false
	if _clear_for > 0.25 and far < SHOOT and trail[at].distance_to(here) < 45.0:
		var lead: Variant = Duel.lead_point(me, foe, Blaster.ALL[me.guns[0]].speed)
		if lead != null:
			var way: Vector3 = (lead - ship.position).normalized()
			var time := chase.clock + _phase
			var off := deg_to_rad(_aim.wobble)
			way = (way + ship.rotation * Vector3(sin(time * 1.3) + 0.5 * sin(time * 2.9), cos(time * 1.1) + 0.5 * sin(time * 3.3), 0) * off).normalized()
			# Only where the way stays clear, also of what is beside it
			if way.dot(want) > 0.9 and _open(chase.land, ship, way):
				aiming = true
				want = way
	doing = "aiming" if aiming else "trail"
	if not aiming:
		want = (want + (want - ship.velocity / maxf(speed, 1.0)) * 0.7).normalized()
	var local := ship.rotation.inverse() * want
	var input := ShipInput.new()
	var pull := 5.0 if aiming else 3.5
	input.turn.y = clampf(atan2(local.x, -local.z) * pull, -1, 1)
	input.turn.x = clampf(atan2(local.y, -local.z) * pull, -1, 1)
	input.turn.z = clampf((ship.rotation * Vector3.RIGHT).y * 2.0, -1, 1)
	# Closing in, but not past
	var pace := foe.flight.velocity.length() + (far - float(_aim.near)) * 0.45
	input.thrust.z = 1.0
	input.limiter = clampf(pace / me.stats.cruise_speed, 0.25, _aim.most)
	if bend > 0.15: # before a bend, no faster than the runner is
		var same := minf(foe.flight.velocity.length() / me.stats.cruise_speed, 1.0)
		input.limiter = minf(input.limiter, lerpf(1.0, clampf(same, 0.55, 0.95), smoothstep(0.15, 0.55, bend)))
	input.boost = bend < 0.2 and skill.boost and far > 480.0 and ship.boost_level > 0.3 and local.z < -0.97
	_cycle += DT
	if _cycle > _aim.burst + _aim.rest:
		_cycle = 0.0
	input.fire = aiming and me.has_lock() and _cycle < _aim.burst and me.energy > 0.08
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
