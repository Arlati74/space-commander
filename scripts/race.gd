class_name Race
extends Duel
## A race in low flying between two teams. Everyone starts side by side and earns points
## as in LowRun. Whoever crashes is out, and so is whoever falls more than `gap` points
## behind the best pilot of the other team. The last team in the air wins the round.
## In a `solo` race everyone is a team of their own, held to the racer right ahead of them.
##
## Every player's own copy flies their ship and counts their points, so that no delay on
## the line can cause a crash. The host's copy also flies the AIs, and it alone judges
## who is out and who has won. No nodes.

const GAPS: Array[int] = [2500, 5000, 10000, 20000, 40000, 80000]
const GAP := 10000
const ASIDE := 27.5 ## metres from the middle of the canyon to a starting place
const STACK := 45.0 ## and between two of the same team, one above the other
const SIDEWAYS: Array[String] = ["accel_strafe", "accel_up", "accel_down", "accel_retro"]
const SURE := 1.8 ## how much stronger those are for AIs
const LATE := 0.65 ## share of the gap from which it gets dangerous
const OWN_ENDS := ["crash", "shot", "eaten"] ## what a pilot's own game may say ended their flight

var land: Surface
var gap := GAP
var ahead: Array[int] = [] ## solo: the racer right ahead of each, or -1
var limit: Array[float] = [] ## solo: how far behind that one each may fall. More than `gap` for a while after someone in between is gone
var judge := true ## this copy decides
var seat := 0 ## the fighter flown by the player here, or -1 for someone who only watches
var here: Array[bool] = [] ## fighters whose flying is worked out in this copy
var points: Array[float] = [] ## this round
var fate: Array[String] = [] ## how each went out: crash, shot, gap or left; empty while flying
var total: Array[float] = [] ## points of all rounds
var best: Array[float] = [] ## and of the best one
var crashes: Array[int] = []
var dropped: Array[int] = [] ## times out by falling behind
var runs: Array[LowRun] = []
var guards: Array[Turrets] = []
var perils := Perils.new() ## for the player here too
var yule := Yule.new() ## and here
var wilds := Wilds.new() ## for the player here: AIs know no way to outrun a blast
var killer: Array[int] = [] ## who shot each down, or -1. Only in a Chase can that happen
var _late: Array[Vector3] = [] ## AIs: where they were a step ago, if that is still to be judged
var _reports: Array[Array] = [] ## host: what guests said of their own end


## `flown` lists the fighters this copy works out. The land already has its start.
func _init(on: Surface, everyone: Array[Fighter], own_seat: int, flown: Array[int], hosting := true, points_gap := GAP, alone := false) -> void:
	land = on
	seat = own_seat
	judge = hosting
	gap = points_gap
	solo = alone
	if solo:
		score.resize(everyone.size())
	for i in everyone.size():
		here.append(i in flown)
		points.append(0.0)
		ahead.append(-1)
		limit.append(gap)
		fate.append("")
		killer.append(-1)
		_late.append(Vector3.INF)
		total.append(0.0)
		best.append(0.0)
		crashes.append(0)
		dropped.append(0)
		runs.append(LowRun.new())
		guards.append(Turrets.new())
	super(on, everyone)


# The start ------------------------------------------------------------------------------

## A place near `at` with room for everyone side by side, in whole-world metres.
static func find_start(on: Surface, at: Vector3) -> Transform3D:
	var place := Transform3D.IDENTITY
	for n in 8:
		place = on.start_near(at + Vector3.RIGHT.rotated(Vector3.UP, n * 2.4) * n * 260.0)
		var free := true
		for lane in 8:
			for ahead: float in [0.0, -70.0, -140.0]:
				var spot := place * (_lane(lane % 2, lane / 2) + Vector3(0, 0, ahead))
				free = free and on.above_ground(spot) > 20.0 and on.wall_gap(spot) > 16.0 and on.room_around(spot, 60.0) > 16.0
		if free and _stays_free(on, place):
			break
	place.origin += on.shift()
	return place


## Does nothing swing through the starting places while everyone waits there, or right after?
static func _stays_free(on: Surface, place: Transform3D) -> bool:
	if not on is Station: # only there do such big things move
		return true
	var clock := Solid.clock
	var free := true
	for n in 9:
		Solid.clock = n * 0.6
		for lane in 8:
			var spot := place * (_lane(lane % 2, lane / 2) + Vector3(0, 0, minf((COUNTDOWN - Solid.clock) * 60.0, 0.0)))
			free = free and on.room_around(spot, 30.0) > 14.0
		if not free:
			break
	Solid.clock = clock
	return free


static func _lane(side: int, slot: int) -> Vector3:
	return Vector3(ASIDE if side else -ASIDE, slot * STACK, 0)


func place_fighters() -> void:
	var filled := [0, 0]
	for i in fighters.size():
		var f := fighters[i]
		if solo: # everyone starts in another place each round
			var slot := (i + round_index) % fighters.size()
			f.reset(land.spawn.translated_local(_lane(slot % 2, slot / 2)))
		else:
			f.reset(land.spawn.translated_local(_lane((f.team + round_index) % 2, filled[f.team])))
			filled[f.team] += 1
		points[i] = 0.0
		ahead[i] = -1
		limit[i] = gap
		fate[i] = ""
		killer[i] = -1
		runs[i].reset()
		guards[i].reset()
		if f.gone:
			f.hull = 0.0
			fate[i] = "left"
	if land is Station:
		land.broken.clear()
	if land is Cretaceous:
		wilds.reset(land)
	if land is Mine:
		perils.reset(land)
	if land is NorthPole:
		yule.reset()
	if land is Megacity:
		land.keep_free(land.spawn.origin, 0.0)


func _start_round() -> void:
	phase = Phase.COUNTDOWN
	phase_left = COUNTDOWN
	shots.clear()
	_reports.clear()
	var start := Transform3D(land.spawn.basis, land.spawn.origin + land.shift())
	if round_index > 0:
		start = find_start(land, _near_whom())
		land.start_at(start)
	place_fighters()
	events.append({"type": "round", "index": round_index, "start": start})
	_tell_count(3)


## The next round starts near someone who is still flying: there the land is drawn already.
func _near_whom() -> Vector3:
	for f in fighters:
		if f.is_alive():
			return f.flight.position
	return fighters[maxi(seat, 0)].flight.position


## Moving machines go by the start of the round, so they stand alike for everyone.
func _tell_count(left: int) -> void:
	events.append({"type": "count", "left": left})
	Solid.clock = COUNTDOWN - left


func _launch() -> void:
	Solid.clock = COUNTDOWN
	for f in fighters:
		f.flight.velocity = f.flight.forward() * f.stats.cruise_speed * 0.6


# One step ---------------------------------------------------------------------------------

## The host's copy.
func step(dt: float) -> void:
	super(dt)
	for e in events:
		match e.type:
			"count": Solid.clock = COUNTDOWN - e.left
			"go": _launch()


## A guest's copy: rounds start and end when the host says so, see `hear`.
func follow(dt: float) -> void:
	events.clear()
	phase_left -= dt
	if phase == Phase.FIGHT:
		clock += dt
	if phase == Phase.FIGHT or phase == Phase.ROUND_OVER:
		_step_world(dt)
	if phase == Phase.FIGHT:
		_rank()


func _step_world(dt: float) -> void:
	for i in fighters.size():
		var f := fighters[i]
		if not f.is_alive():
			continue
		if not here[i]:
			_step_stranger(i, dt)
			continue
		var from := f.flight.position
		_step_fighter(i, dt)
		if phase != Phase.FIGHT or not f.is_alive():
			_late[i] = Vector3.INF
		elif i == seat:
			_earn(i, from, dt)
		elif not _late[i].is_finite(): # an AI: every other step will do, as looking for tricks takes time
			_late[i] = from
			_credit(i)
		else:
			_earn(i, _late[i], dt * 2.0)
			_late[i] = Vector3.INF
	if seat >= 0 and land is Cretaceous and phase == Phase.FIGHT:
		for e in wilds.step(fighters[seat], land as Cretaceous, runs[seat], dt, shots, seat):
			e.who = seat
			if e.type == "trick":
				reward(seat, e)
			events.append(e)
		if fighters[seat].is_alive():
			_credit(seat)
	if seat >= 0 and land is Mine and phase == Phase.FIGHT:
		for e in perils.step(fighters[seat], land as Mine, runs[seat], dt, shots, seat):
			if e.type == "destroyed":
				_lose(seat, "eaten")
				continue
			e.who = seat
			if e.type == "trick":
				reward(seat, e)
			events.append(e)
		if fighters[seat].is_alive():
			_credit(seat)
	if seat >= 0 and land is NorthPole and phase == Phase.FIGHT:
		for e in yule.step(fighters[seat], land as NorthPole, runs[seat], dt, shots, seat):
			if e.type == "destroyed":
				_lose(seat, "crash")
				continue
			e.who = seat
			if e.type == "trick":
				reward(seat, e)
			events.append(e)
		if fighters[seat].is_alive():
			_credit(seat)
	_step_shots(dt)


## A ship flown elsewhere goes on as it was, until there is word of it.
func _step_stranger(i: int, dt: float) -> void:
	fighters[i].flight.step(fighters[i].input, dt)


## AIs hold their line with stronger side thrusters than a person has. They are no
## faster for it, but nobody has fun with rivals who keep flying into walls.
func steady(i: int) -> void:
	for push in SIDEWAYS:
		fighters[i].stats.set(push, fighters[i].stats.get(push) * SURE)


## What daring flying is worth here.
func _credit(i: int) -> void:
	points[i] = runs[i].score


## Someone flown here did a trick.
func reward(_i: int, _trick: Dictionary) -> void:
	pass


func _earn(i: int, from: Vector3, dt: float) -> void:
	var f := fighters[i]
	for trick in runs[i].step(from, f.flight.position, land, f.stats.shape, dt, f.stats.cruise_speed, f.stats.boost_speed, Basis(f.flight.rotation)):
		trick.merge({"type": "trick", "who": i})
		events.append(trick)
		reward(i, trick)
	_credit(i)
	if not land is Station or here[i] and i != seat: # the AIs know no way to dodge turrets
		return
	for e in guards[i].step(self, i, land as Station, dt):
		if e.type == "destroyed":
			_lose(i, "shot")
		elif i == seat:
			events.append(e)


## Racers pass through each other and cannot shoot each other: a stranger's
## bump, seen a moment late, would be the unfairest way to lose.
func is_foe(_i: int, _other: int) -> bool:
	return false


func _strikes(shot: Shot, target: Fighter, span: float, dt: float) -> bool:
	return _may_hit(shot, target) and super(shot, target, span, dt)


func _may_hit(_shot: Shot, _target: Fighter) -> bool:
	return false


func _crash(who: int, speed: float) -> void:
	runs[who].bumped()
	if who == seat and land is Cretaceous and (land as Cretaceous).impact.forgives():
		return
	if speed >= Surface.CRASH and phase == Phase.FIGHT: # once it is won, nothing can go wrong
		_lose(who, "crash")


func _lose(who: int, why: String) -> void:
	if fate[who] != "":
		return
	fate[who] = why
	fighters[who].hull = 0.0
	runs[who].crash()
	if why == "gap":
		dropped[who] += 1
	elif why != "left":
		crashes[who] += 1
	events.append({"type": "destroyed", "who": who, "by": killer[who], "why": why})


# Judging, on the host ------------------------------------------------------------------------

## How many points a pilot is behind the best of the other team who still flies, or in a
## solo race behind the racer right ahead. Less than 0 is ahead.
func behind(who: int) -> float:
	if solo and ahead[who] >= 0:
		return points[ahead[who]] - points[who]
	var top := -INF
	for i in fighters.size():
		if fighters[i].team != fighters[who].team and fighters[i].is_alive():
			top = maxf(top, points[i])
	return top - points[who] if top > -INF else 0.0


## A racer's place among those still flying, from 1. Equal points share a place.
func place_of(who: int) -> int:
	var place := 1
	for i in fighters.size():
		place += int(fighters[i].is_alive() and points[i] > points[who])
	return place


func flying() -> int:
	return fighters.filter(func(f: Fighter) -> bool: return f.is_alive()).size()


## Solo: finds who is right ahead of whom. Nobody is out at once because that changed:
## when the one ahead is gone and the next is far away, there is room to fall half a gap
## further back, and catching up takes that room away again.
func _rank() -> void:
	if not solo:
		return
	var before := ahead.duplicate()
	var allowed := limit.duplicate()
	for i in fighters.size():
		ahead[i] = -1
		if not fighters[i].is_alive():
			continue
		for other in fighters.size():
			if fighters[other].is_alive() and points[other] > points[i] and (ahead[i] < 0 or points[other] < points[ahead[i]]):
				ahead[i] = other
	for i in fighters.size():
		var next := ahead[i]
		if next < 0:
			limit[i] = gap
			continue
		var room := behind(i) + gap * 0.5
		if next != before[i]:
			var passed := before.find(next) # whose place this is now, along with the room they had
			if before[i] >= 0 and not fighters[before[i]].is_alive():
				limit[i] = room
			elif passed >= 0:
				limit[i] = allowed[passed]
			else:
				limit[i] = float(gap) if behind(i) <= gap else room
		limit[i] = clampf(limit[i], gap, maxf(gap, room))


## A guest's word that their own ship is gone.
func report(who: int, round_number: int, why: String, earned: float, _by := -1) -> void:
	if round_number == round_index and why in OWN_ENDS:
		_reports.append([who, why, earned])


func _check_round() -> void:
	for r in _reports:
		points[r[0]] = r[2]
		_lose(r[0], r[1])
	_reports.clear()
	_rank()
	var late := range(fighters.size()).filter(func(i: int) -> bool: return fighters[i].is_alive() and behind(i) > (limit[i] if solo else float(gap)))
	for i: int in late:
		_lose(i, "gap")
	super()
	if phase == Phase.ROUND_OVER:
		events[-1].points = points.duplicate()
		events[-1].score = score.duplicate()
		_bank()


func remove(i: int) -> void:
	if fate[i] == "":
		fate[i] = "left"
	var under_way := phase == Phase.FIGHT
	super(i)
	for e in events:
		if e.type == "destroyed" and e.who == i and not e.has("why"):
			e.why = "left"
	if phase == Phase.FINISHED and under_way: # this round still counts for the totals
		events[-1].points = points.duplicate()
		_bank()


func _bank() -> void:
	for i in points.size():
		total[i] += points[i]
		best[i] = maxf(best[i], points[i])
		runs[i].crash()


# What a guest hears -----------------------------------------------------------------------------

## Takes in what the host decided. Returns false if there is nothing new in it.
func hear(e: Dictionary) -> bool:
	match e.type:
		"round":
			if not e.get("index") is int or not good_start(e.get("start")):
				return false
			round_index = e.index
			phase = Phase.COUNTDOWN
			phase_left = COUNTDOWN
			shots.clear()
			land.start_at(e.start)
			place_fighters()
		"count":
			if not e.get("left") is int:
				return false
			phase_left = clampi(e.left, 0, 3)
			Solid.clock = COUNTDOWN - phase_left
		"go":
			phase = Phase.FIGHT
			_launch()
		"destroyed":
			if not e.get("who") is int or fate[e.who] != "":
				return false
			var before := events.size()
			_lose(e.who, e.why if e.get("why") in OWN_ENDS + ["gap", "left"] else "crash")
			events.resize(before)
		"break":
			phase = Phase.BREAK
		"round_over":
			if not e.get("winner") in range(-1, score.size()) or not _numbers(e.get("points"), points.size()) or not _numbers(e.get("score"), score.size()):
				return false
			phase = Phase.ROUND_OVER
			phase_left = ROUND_PAUSE
			points.assign(e.points)
			score.assign(e.score)
			_bank()
		"finished":
			if not e.get("winner") in range(-1, score.size()):
				return false
			phase = Phase.FINISHED
			if _numbers(e.get("points"), points.size()):
				points.assign(e.points)
				_bank()
		_:
			return false
	return true


static func _numbers(list: Variant, count: int) -> bool:
	return list is Array and list.size() == count and list.all(func(n: Variant) -> bool: return n is int or n is float and is_finite(n))


static func good_start(start: Variant) -> bool:
	return start is Transform3D and start.is_finite() and absf(start.basis.determinant() - 1.0) < 0.01


func mine_flies() -> bool:
	return seat >= 0 and fighters[seat].is_alive() and (phase == Phase.FIGHT or phase == Phase.ROUND_OVER)


# The packets: how one ship flies, sent many times a second -------------------------------------------

func put_flight(b: StreamPeerBuffer, i: int) -> void:
	var f := fighters[i]
	var s := f.flight
	b.put_u8(i)
	b.put_u8(round_index % 256)
	b.put_8(int(f.is_alive()) | int(s.boosting) << 1)
	b.put_32(land.origin.x)
	b.put_32(land.origin.y)
	for v: Vector3 in [s.position, s.velocity, s.turn_velocity]:
		for axis in 3:
			b.put_float(v[axis])
	for part: float in [s.rotation.x, s.rotation.y, s.rotation.z, s.rotation.w, s.boost_level, f.hull, f.shield, points[i]]:
		b.put_float(part)
	Wire.put_input(b, f.input)


const FLIGHT_BYTES := 11 + 17 * 4 + Wire.INPUT_BYTES


## Reads one ship. Returns its number, or -1 if there was nothing to use. `allowed` says
## whose word this is good for.
func get_flight(b: StreamPeerBuffer, allowed: Callable) -> int:
	var i := b.get_u8()
	var round_number := b.get_u8()
	var flags := b.get_u8()
	var from := Vector2i(b.get_32(), b.get_32())
	var place := Wire._vector(b)
	var velocity := Wire._vector(b)
	var turning := Wire._vector(b)
	var turned := Quaternion(b.get_float(), b.get_float(), b.get_float(), b.get_float())
	var boost := b.get_float()
	var hull := b.get_float()
	var shield := b.get_float()
	var earned := b.get_float()
	var input := Wire.get_input(b)
	if i >= fighters.size() or here[i] or round_number != round_index % 256 or not flags & 1 or not fighters[i].is_alive() or phase != Phase.FIGHT and phase != Phase.ROUND_OVER:
		return -1
	if not (place.is_finite() and velocity.is_finite() and turning.is_finite() and turned.is_finite() and is_finite(boost + hull + shield + earned)) or turned.length_squared() < 0.5 or not allowed.call(i):
		return -1
	var f := fighters[i]
	var s := f.flight
	s.position = place + Vector3(from.x - land.origin.x, 0, from.y - land.origin.y) * Surface.CELL
	s.velocity = velocity.limit_length(3000.0)
	s.turn_velocity = turning.limit_length(20.0)
	s.rotation = turned.normalized()
	s.boost_level = clampf(boost, 0.0, 1.0)
	s.boosting = flags & 2
	f.hull = clampf(hull, 1.0, f.stats.hull)
	f.shield = clampf(shield, 0.0, f.stats.shield)
	f.input = input
	if phase == Phase.FIGHT:
		_hear_points(i, clampf(earned, 0.0, 1e9))
	return i


func _hear_points(i: int, earned: float) -> void:
	points[i] = earned


## Everything goes along when the world is moved under the ships.
func shift(by: Vector3) -> void:
	for f in fighters:
		f.flight.position += by
	for shot in shots:
		shot.position += by
	for i in _late.size():
		if _late[i].is_finite():
			_late[i] += by
	for guard in guards:
		guard.shift(by)
