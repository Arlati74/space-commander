class_name Chase
extends Race
## Low flying with guns. One pilot is on the run and all the others hunt them. Whoever
## takes the runner down is on the run next, and whoever was on the run for the longest in all wins.
## Anyone who is lost comes back a moment later, on the path the runner flew.
##
## As in a race, every copy flies its own ship. A shot hits if it does so in the copy of who fired
## it. The host passes that on, and the copy of who was hit takes the damage. The host alone
## says who is on the run, for how long, and who comes back where. No nodes.

const MINUTES: Array[int] = [2, 3, 5, 8, 12]
const LENGTH := 5
const HOLD := 2.0 ## seconds the hunters wait at the start
const AHEAD := 140.0 ## metres the first runner starts in front of them
const GUARD := 4.0 ## seconds a new runner cannot be hit
const AWAY := 3.0 ## seconds before someone lost comes back
const BACK := 650.0 ## metres behind the runner
const LEAST_BACK := 250.0 ## if the runner has not come far yet
const EASY := 2.0 ## seconds in which hitting something is no crash, for someone who just came back
const LOST := 2600.0 ## metres from the runner at which a hunter is brought back
const LOST_SECONDS := 4.0
const HIGH := 120.0 ## metres above the ground: higher up the runner's clock stands still
const EDGE := 0.04 ## how much faster than the runner every hunter can be, whatever they fly
const PULL := 0.24 ## and how much more so from far behind
const CREDIT := 4.0 ## seconds after a hit in which a crash is the shooter's work
const MARK := 20.0 ## metres between two marks on a trail
const MARKS := 220
const PUSHES: Array[String] = ["accel_forward", "accel_retro", "accel_strafe", "accel_up", "accel_down"]
const TOUGHER := 0.3 ## the damage a runner takes is divided by 1 and this for every hunter but one

var runner := -1 ## or -1 while there is nobody to take over
var guard := 0.0 ## seconds the runner still cannot be hit
var length := LENGTH * 60.0 ## seconds
var left := 0.0
var stint := 0.0 ## seconds of the present run
var longest: Array[float] = []
var claims: Array[Array] = [] ## guest: hits to tell the host, as [who, gun, how many, where on the ship, from where]
var trails: Array[PackedVector3Array] = [] ## the way everyone came, in whole-world metres
var _first := 0
var _last := 0 ## who was on the run last
var _wait: Array[float] = [] ## seconds until each comes back
var _easy: Array[float] = [] ## seconds in which each cannot crash
var _astray: Array[float] = [] ## seconds each hunter has been too far off
var _base: Array[Vector2] = [] ## top speeds of each ship, without and with boost
var _pushes: Array[Array] = [] ## and how hard its thrusters push
var _hit_by: Array[int] = [] ## who hit each last
var _hit_ago: Array[float] = []
var _wounds: Array[Dictionary] = [] ## hits the host told of, for the next step
var _heard: Array[Array] = [] ## host: hits the guests told of
var _free := {} ## fighter -> [when, which way, metres]: how far its shots can go
var _tally := 0.0


func _init(on: Surface, everyone: Array[Fighter], own_seat: int, flown: Array[int], hosting := true, minutes := LENGTH, first := 0) -> void:
	length = minutes * 60.0
	_first = first
	for f in everyone:
		longest.append(0.0)
		trails.append(PackedVector3Array())
		_wait.append(0.0)
		_astray.append(0.0)
		_easy.append(0.0)
		_hit_by.append(-1)
		_hit_ago.append(INF)
		_base.append(Vector2(f.stats.cruise_speed, f.stats.boost_speed))
		_pushes.append(PUSHES.map(func(key: String) -> float: return f.stats.get(key)))
	super(on, everyone, own_seat, flown, hosting, GAP, true)
	wins = 1


# The start ------------------------------------------------------------------------------

func place_fighters() -> void:
	super()
	runner = _first
	_last = _first
	guard = 0.0
	left = length
	stint = 0.0
	_tally = 0.0
	claims.clear()
	_wounds.clear()
	_heard.clear()
	_free.clear()
	fighters[runner].reset(land.spawn.translated_local(Vector3(0, STACK * 0.5, -AHEAD)))
	for i in fighters.size():
		longest[i] = 0.0
		_wait[i] = 0.0
		_astray[i] = 0.0
		_easy[i] = 0.0
		_hit_by[i] = -1
		trails[i] = PackedVector3Array()
	if fighters[runner].gone:
		fighters[runner].hull = 0.0


func _launch() -> void:
	Solid.clock = COUNTDOWN
	_push_off(runner)


func _push_off(i: int) -> void:
	var f := fighters[i]
	f.flight.velocity = f.flight.forward() * f.stats.cruise_speed * 0.6


## Whether a hunter still waits at the start.
func held(i: int) -> bool:
	return i != runner and clock < HOLD


# One step ---------------------------------------------------------------------------------

func _step_world(dt: float) -> void:
	claims.clear()
	for i in _hit_ago.size():
		_hit_ago[i] += dt
		_easy[i] = maxf(_easy[i] - dt, 0.0)
	_catch_up()
	if phase == Phase.FIGHT:
		guard = maxf(guard - dt, 0.0)
		for told in _heard:
			_strike(told[0], told[1], told[2], told[3], told[4], told[5])
	_heard.clear()
	for wound in _wounds:
		_wound(wound.who, wound.by, wound.gun, wound.n)
	_wounds.clear()
	var waiting := phase == Phase.FIGHT and clock - dt < HOLD
	super(dt)
	if waiting and clock >= HOLD:
		for i in fighters.size():
			if i != runner:
				_push_off(i)
	_leave_marks()
	if phase == Phase.FIGHT:
		left = maxf(left - dt, 0.0)
		if on_the_clock():
			points[runner] += dt
			stint += dt
			longest[runner] = maxf(longest[runner], stint)


func _step_fighter(i: int, dt: float) -> void:
	if phase == Phase.FIGHT and held(i):
		return
	super(i, dt)


func _step_stranger(i: int, dt: float) -> void:
	if phase == Phase.FIGHT and held(i):
		return
	super(i, dt)
	# Its shots are only for show: what they hit is worked out where it is flown.
	var f := fighters[i]
	f.recover(dt)
	_choose_target(i)
	_step_gimbals(i, dt)
	if f.input.fire and phase == Phase.FIGHT:
		for slot in f.guns.size():
			_try_fire(i, slot)


## Does the runner's time count? Not high above the land, where there is nothing to dodge.
func on_the_clock() -> bool:
	return runner >= 0 and fighters[runner].is_alive() and is_low(fighters[runner].flight.position)


func is_low(at: Vector3) -> bool:
	return land.in_canyon(at) or land.above_ground(at) < HIGH or land.in_tunnel(at)


## Hunters are always a little faster than the runner, and more so from far behind.
func _catch_up() -> void:
	for i in fighters.size():
		var stats := fighters[i].stats
		stats.cruise_speed = _base[i].x
		stats.boost_speed = _base[i].y
		_grip(i, 1.0)
		if i == runner or runner < 0:
			continue
		var far := fighters[i].flight.position.distance_to(fighters[runner].flight.position)
		var more := 1.0 + EDGE + PULL * smoothstep(300.0, 1500.0, far)
		stats.cruise_speed = maxf(_base[i].x, _base[runner].x * more)
		stats.boost_speed = maxf(_base[i].y, _base[runner].y * more)
		_grip(i, stats.cruise_speed / _base[i].x)


func steady(i: int) -> void:
	for n in PUSHES.size():
		if PUSHES[n] in SIDEWAYS:
			_pushes[i][n] *= SURE


## Stronger thrusters for whoever flies faster than their ship can, or they could not take the same bends.
func _grip(i: int, faster: float) -> void:
	for n in PUSHES.size():
		fighters[i].stats.set(PUSHES[n], _pushes[i][n] * faster * faster)


func _leave_marks() -> void:
	for i in fighters.size():
		if not fighters[i].is_alive():
			continue
		var here_now := fighters[i].flight.position + land.shift()
		var count := trails[i].size()
		if count == 0 or trails[i][count - 1].distance_squared_to(here_now) > MARK * MARK:
			trails[i].append(here_now)
			if count > MARKS * 2:
				trails[i] = trails[i].slice(-MARKS)


## Points are seconds on the run here, and only the host's count.
func _credit(_i: int) -> void:
	pass


func _hear_points(_i: int, _earned: float) -> void:
	pass


## Daring flying fills up the boost instead, for hunters and runner alike.
func reward(i: int, trick: Dictionary) -> void:
	var ship := fighters[i].flight
	ship.boost_level = minf(ship.boost_level + clampf(0.08 + trick.points * 0.0002, 0.1, 0.4), 1.0)


# Guns ------------------------------------------------------------------------------------------

## The runner against all the others.
func is_foe(i: int, other: int) -> bool:
	return other >= 0 and other < fighters.size() and other != i and (i == runner or other == runner) and fighters[other].is_alive()


## A runner cares about whoever is nearest, unless someone is right in front.
func pick_target(i: int, skip := -1) -> int:
	if i != runner:
		return super(i, skip)
	var me := fighters[i].flight
	var best := -1
	var least := INF
	for n in fighters.size():
		if n == skip or not is_foe(i, n):
			continue
		var to := fighters[n].flight.position - me.position
		var cost := to.length() * (0.2 if rad_to_deg(to.angle_to(me.forward())) < 25.0 else 1.0)
		if cost < least:
			least = cost
			best = n
	return best


func _choose_target(i: int) -> void:
	var f := fighters[i]
	if i == runner and not is_foe(i, f.input.target) and Engine.get_physics_frames() % 30 == 0:
		f.target = -1
	super(i)


func _may_hit(shot: Shot, target: Fighter) -> bool:
	var who := fighters.find(target)
	return is_foe(shot.owner, who) and phase == Phase.FIGHT and not (who == runner and guard > 0.0)


## The land stops shots. Looking for it takes a while, so shots fired one after another share the answer.
func _free_way(i: int, from: Vector3, way: Vector3, reach: float) -> float:
	var known: Array = _free.get(i, [])
	if known and clock - known[0] < 0.12 and way.dot(known[1]) > 0.9997 and known[3] >= reach:
		return minf(known[2], reach)
	var free := land.ray(from, way, reach)
	_free[i] = [clock, way, free if free < reach else INF, reach]
	return free


func _land(shot: Shot, who: int) -> void:
	if not here[shot.owner]:
		return
	var at := shot.position - fighters[who].flight.position
	var from := shot.velocity.normalized()
	if judge:
		_strike(shot.owner, who, shot.gun, 1, at, from)
		return
	for claim in claims: # pellets of one burst go together
		if claim[0] == who and claim[1] == shot.gun:
			claim[2] += 1
			return
	claims.append([who, shot.gun, 1, at, from])


## Host: a guest's shots hit someone, in their copy.
func hear_claims(by: int, all: Variant) -> void:
	if not all is Array or all.size() > 16:
		return
	for c: Variant in all:
		if c is Array and c.size() == 5 and c[0] is int and c[0] >= 0 and c[0] < fighters.size() and c[1] is String and c[1] in fighters[by].guns \
				and c[2] is int and c[2] in range(1, 60) and _good(c[3]) and _good(c[4]):
			_heard.append([by, c[0], c[1], c[2], c[3], c[4]])


static func _good(v: Variant) -> bool:
	return v is Vector3 and v.is_finite() and v.length() < 200.0


## Host: a hit counts, and everyone hears of it.
func _strike(by: int, who: int, gun: String, n: int, at: Vector3, from: Vector3) -> void:
	if not is_foe(by, who) or who == runner and guard > 0.0:
		return
	_hit_by[who] = by
	_hit_ago[who] = 0.0
	fighters[by].hits += n
	fighters[by].damage_dealt += Blaster.ALL[gun].damage * n
	events.append({"type": "struck", "who": who, "by": by, "gun": gun, "n": n, "shielded": fighters[who].shield > 0.0, "off": at, "from": from})
	_wound(who, by, gun, n)


## Only the copy where a ship is flown knows its shield and hull for certain.
func _wound(who: int, by: int, gun: String, n: int) -> void:
	var f := fighters[who]
	if not here[who] or not f.is_alive() or phase != Phase.FIGHT:
		return
	var hunters := fighters.filter(func(o: Fighter) -> bool: return not o.gone).size() - 1
	f.take_damage(Blaster.ALL[gun].damage * n / (1.0 + TOUGHER * maxi(hunters - 1, 0) if who == runner else 1.0))
	if not f.is_alive():
		killer[who] = by
		_lose(who, "shot")


func _crash(who: int, speed: float) -> void:
	if _easy[who] > 0.0:
		runs[who].bumped()
	else:
		super(who, speed)


func _lose(who: int, why: String) -> void:
	if fate[who] != "":
		return
	if judge and killer[who] < 0 and why != "left" and _hit_ago[who] < CREDIT:
		killer[who] = _hit_by[who] # a crash under fire
	if killer[who] >= 0:
		fighters[killer[who]].kills += 1
	_wait[who] = AWAY
	super(who, why)


# Judging, on the host ------------------------------------------------------------------------

func behind(who: int) -> float:
	return points.max() - points[who]


func place_of(who: int) -> int:
	return standings().find(who) + 1


## Everyone, whoever was on the run for longest first.
func standings() -> Array:
	var all := range(fighters.size())
	all.sort_custom(func(a: int, b: int) -> bool: return a < b if points[a] == points[b] else points[a] > points[b])
	return all


func _rank() -> void:
	pass


func report(who: int, round_number: int, why: String, _earned: float, by := -1) -> void:
	if round_number == round_index and why in ["crash", "shot"]:
		_reports.append([who, why, by if by >= 0 and by < fighters.size() and by != who else -1])


func _check_round() -> void:
	for r in _reports:
		if fate[r[0]] == "":
			killer[r[0]] = r[2]
			_lose(r[0], r[1])
	_reports.clear()
	if runner >= 0 and not fighters[runner].is_alive():
		_hand_over()
	for i in fighters.size():
		if fighters[i].gone:
			continue
		if not fighters[i].is_alive():
			_wait[i] -= 1.0 / 60.0
			if _wait[i] <= 0.0:
				_bring_back(i)
		else:
			_look_after(i)
	_tally -= 1.0 / 60.0
	if _tally <= 0.0:
		_tally = 1.0
		events.append({"type": "tally", "points": points.duplicate(), "longest": longest.duplicate(), "kills": fighters.map(func(f: Fighter) -> int: return f.kills), "left": left})
	if left <= 0.0 or _decided():
		_finish()


## Nobody can catch up with the leader in the time that is left.
func _decided() -> bool:
	var order := standings()
	return points[order[0]] - points[order[1]] > left


func _finish() -> void:
	phase = Phase.ROUND_OVER
	phase_left = ROUND_PAUSE
	var winner: int = standings()[0]
	if fighters[winner].gone:
		winner = standings().filter(func(i: int) -> bool: return not fighters[i].gone)[0]
	score[winner] = wins
	events.append({"type": "round_over", "winner": winner, "points": points.duplicate(), "score": score.duplicate(), "longest": longest.duplicate(), "early": left > 0.0})
	_bank()


## Whoever brought the runner down takes over, or else the hunter who was closest.
func _hand_over() -> void:
	_last = runner
	var next := killer[runner]
	if next < 0 or not fighters[next].is_alive():
		next = -1
		var least := INF
		for i in fighters.size():
			var far := fighters[i].flight.position.distance_to(fighters[runner].flight.position)
			if i != runner and fighters[i].is_alive() and far < least:
				least = far
				next = i
	if next >= 0:
		_start_run(next)
	else:
		runner = -1
		events.append({"type": "loose"})


func _start_run(who: int) -> void:
	_set_runner(who)
	events.append({"type": "runner", "who": who, "from": _last})


func _set_runner(who: int) -> void:
	runner = who
	_last = who
	guard = GUARD
	_easy[who] = GUARD # it takes a moment to look ahead instead of at the runner
	stint = 0.0
	_astray.fill(0.0)
	var f := fighters[who]
	f.hull = f.stats.hull
	f.shield = f.stats.shield
	f.flight.boost_level = 1.0
	f.flight.boost_locked = false
	for other in fighters:
		other.target = -1
		other.locked.fill(false)


func _bring_back(i: int) -> void:
	var first := runner < 0 # nobody is on the run, so this one is
	var place := _place_behind(_last)
	var speed := maxf(fighters[_last].flight.velocity.length() if fighters[_last].is_alive() else 0.0, _base[i].x * 0.6)
	_put_back(i, place, speed)
	events.append({"type": "respawn", "who": i, "place": place, "speed": speed})
	if first:
		_start_run(i)


## `place` is in whole-world metres.
func _put_back(i: int, place: Transform3D, speed: float) -> void:
	var f := fighters[i]
	f.reset(Transform3D(place.basis, place.origin - land.shift()))
	f.flight.velocity = f.flight.forward() * speed
	fate[i] = ""
	killer[i] = -1
	_astray[i] = 0.0
	_easy[i] = EASY
	_hit_ago[i] = INF
	trails[i] = PackedVector3Array()
	runs[i].crash()
	guards[i].reset()


## Can one fly straight on from a place while looking around?
func _free_ahead(at: Vector3, way: Vector3) -> bool:
	for far: float in [30.0, 60.0, 90.0]:
		var there := at + way * far
		if land.room_around(there, 40.0) < 12.0 or land.wall_gap(there) < 10.0 or land.above_ground(there) < 12.0 and not land.in_tunnel(there):
			return false
	return true


## Where the runner came through a moment ago, the way is free.
func _place_behind(who: int) -> Transform3D:
	var trail := trails[who]
	var moved := land.shift()
	var come := 0.0
	var good := Transform3D.IDENTITY
	var found := false
	for n in range(trail.size() - 1, 1, -1):
		come += trail[n].distance_to(trail[n - 1])
		if come < LEAST_BACK:
			continue
		var at := trail[n - 1]
		var way := trail[mini(n + 1, trail.size() - 1)] - at
		if way.length() < 1.0 or absf(way.normalized().y) > 0.95 or land.above_ground(at - moved) < 16.0 and not land.in_tunnel(at - moved) \
				or land.room_around(at - moved, 40.0) < 14.0 or land.wall_gap(at - moved) < 12.0 \
				or not _free_ahead(at - moved, way.normalized()):
			continue
		good = Transform3D(Basis.looking_at(way.normalized()), at)
		found = true
		if come >= BACK:
			break
	if not found:
		good = land.start_near(fighters[who].flight.position)
		good.origin += moved
	return good


## A hunter who has lost touch is brought back, too.
func _look_after(i: int) -> void:
	if runner < 0 or i == runner:
		return
	var far := fighters[i].flight.position.distance_to(fighters[runner].flight.position)
	_astray[i] = _astray[i] + 1.0 / 60.0 if far > LOST else 0.0
	if _astray[i] > LOST_SECONDS:
		_bring_back(i)


func remove(i: int) -> void:
	_wait[i] = INF
	super(i)
	if phase == Phase.FIGHT and i == runner:
		_hand_over()


func _bank() -> void:
	for i in points.size():
		total[i] = points[i]
		best[i] = longest[i]
		runs[i].crash()


# What a guest hears -----------------------------------------------------------------------------

func hear(e: Dictionary) -> bool:
	match e.type:
		"struck":
			if not e.get("who") is int or not e.get("by") is int or e.by < 0 or not e.get("gun") in Blaster.IDS or not e.get("n") is int or e.n < 1 or not e.get("shielded") is bool or not _good(e.get("off")) or not _good(e.get("from")):
				return false
			_wounds.append(e)
		"runner":
			if not e.get("who") is int:
				return false
			_set_runner(e.who)
		"loose":
			runner = -1
		"respawn":
			if not e.get("who") is int or not good_start(e.get("place")) or not e.get("speed") is float or not is_finite(e.speed):
				return false
			_put_back(e.who, e.place, clampf(e.speed, 0.0, 1500.0))
		"tally":
			if not _numbers(e.get("points"), points.size()) or not _numbers(e.get("longest"), points.size()) or not _numbers(e.get("kills"), points.size()) or not e.get("left") is float or not is_finite(e.left):
				return false
			points.assign(e.points)
			longest.assign(e.longest)
			left = e.left
			for i in fighters.size():
				fighters[i].kills = int(e.kills[i])
		"round_over":
			if not _numbers(e.get("longest"), points.size()):
				return false
			longest.assign(e.longest)
			return super(e)
		"destroyed":
			if e.get("who") is int and fate[e.who] == "" and e.get("by") is int:
				killer[e.who] = e.by
			return super(e)
		_:
			return super(e)
	return true
