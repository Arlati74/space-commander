class_name Brawl
extends Duel
## A fight of everyone for themselves. Whoever is shot down comes back a moment later, away
## from the others, and the first to shoot down `wins` ships wins. `score` has the kills of
## each fighter, who is a team of their own. As in a duel, the host's copy decides. No nodes.

const GOALS: Array[int] = [3, 5, 10, 15, 20, 30]
const GOAL := 10
const AWAY := 2.6 ## seconds before someone lost comes back
const GUARD := 2.5 ## seconds they can't be hurt then, unless they open fire
const CREDIT := 5.0 ## seconds after a hit in which a crash is the shooter's kill
const REPAIR := 0.35 ## share of the hull mended by a kill, so the winner of a fight can take the next one
const SPOTS := 40 ## places to start from
const NEAR := 600.0 ## metres from the middle of the map to the closest of them
const FAR := 1500.0
const APART := 1100.0 ## metres to the next pilot that are enough
const ROOM := 70.0 ## metres around a place without anything solid
const PULL := 5.0 ## m/s^2 of a black hole that is too much there

var spots: Array[Vector3] = [] ## the same in every copy
var _wait: Array[float] = [] ## seconds until each comes back
var _hit_by: Array[int] = [] ## who hit each last
var _hit_ago: Array[float] = []
var _luck := RandomNumberGenerator.new()


func _init(world: Arena, everyone: Array[Fighter], seed_value := 1) -> void:
	solo = true
	wins = GOAL
	_luck.seed = seed_value
	score.resize(everyone.size())
	score.fill(0)
	for f in everyone:
		_wait.append(0.0)
		_hit_by.append(-1)
		_hit_ago.append(INF)
	arena = world
	_find_spots()
	super(world, everyone, seed_value)


# Where to start -------------------------------------------------------------------------

func _find_spots() -> void:
	var tries := 0
	while spots.size() < SPOTS and tries < 1500:
		tries += 1
		var way := Vector3(_luck.randfn(), _luck.randfn() * 0.45, _luck.randfn()).normalized()
		var at := way * _luck.randf_range(NEAR, FAR)
		if is_free(at, -COUNTDOWN) and is_free(at, 0.0):
			spots.append(at)
	for side in 2: # these are good on every map
		spots.append(arena.duel_spawns[side].origin)


## Is there room for a ship at a place, whatever moves on the map?
func is_free(at: Vector3, time: float) -> bool:
	if arena.pull(at).length() > PULL:
		return false
	for x: float in [-1.0, 0.0, 1.0]:
		for y: float in [-1.0, 0.0, 1.0]:
			for z: float in [-1.0, 0.0, 1.0]:
				var way := Vector3(x, y, z)
				if way == Vector3.ZERO:
					continue
				way = way.normalized()
				if arena.solids.ray(at, way, ROOM, 15.0) < ROOM:
					return false
				for mover in arena.movers:
					if mover.ray(at, way, ROOM, 15.0, time) < ROOM:
						return false
	return true


## Everyone about as far from the next one, looking at the middle of them all.
func place_fighters() -> void:
	_luck.seed = hash([dice_seed, round_index])
	var taken: Array[Vector3] = [spots[_luck.randi() % spots.size()]]
	while taken.size() < fighters.size():
		var best := spots[0]
		var most := -INF
		for spot in spots:
			var next := INF
			var sum := 0.0
			for other in taken:
				next = minf(next, spot.distance_to(other))
				sum += spot.distance_to(other)
			var good := minf(next, APART) - 0.1 * sum / taken.size()
			if good > most:
				most = good
				best = spot
		taken.append(best)
	var middle := Vector3.ZERO
	for spot in taken:
		middle += spot / taken.size()
	for n in range(taken.size() - 1, 0, -1): # nobody gets the same place because of their seat
		var k := _luck.randi() % (n + 1)
		var kept := taken[n]
		taken[n] = taken[k]
		taken[k] = kept
	for i in fighters.size():
		var f := fighters[i]
		f.reset(Transform3D(_facing(taken[i], middle), taken[i]))
		_wait[i] = 0.0
		_hit_by[i] = -1
		_hit_ago[i] = INF
		if f.gone:
			f.hull = 0.0


static func _facing(from: Vector3, to: Vector3) -> Basis:
	var way := to - from
	if way.length() < 1.0:
		return Basis.IDENTITY
	return Basis.looking_at(way, Vector3.UP if absf(way.normalized().y) < 0.95 else Vector3.BACK)


## Host: a place to come back to, not too close to anyone and better out of their sight.
func _way_back(who: int) -> Transform3D:
	var best := spots[-1]
	var most := -INF
	var towards := Vector3.ZERO
	for spot in spots:
		var next := INF
		var closest := Vector3.ZERO
		var seen := 0
		for i in fighters.size():
			if i == who or not fighters[i].is_alive():
				continue
			var to := fighters[i].flight.position - spot
			var far := to.length()
			if far < next:
				next = far
				closest = fighters[i].flight.position
			if far < APART and arena.solids.ray(spot, to / maxf(far, 0.01), far) >= far:
				seen += 1
		if next == INF:
			next = APART
		var good := minf(next, APART) - 0.15 * next - 120.0 * seen + _luck.randf() * 250.0
		if good > most and is_free(spot, arena.time):
			most = good
			best = spot
			towards = closest
	return Transform3D(_facing(best, towards), best)


## Puts a fighter back into the fight. A copy of the match does it when the host says so.
func bring_back(who: int, at: Vector3, turn: Quaternion, life: int) -> void:
	var f := fighters[who]
	f.reset(Transform3D(Basis(turn), at))
	f.born = Transform3D(Basis(turn), at)
	f.life = life
	f.guard = GUARD
	_hit_by[who] = -1
	_hit_ago[who] = INF


# One step ---------------------------------------------------------------------------------

func _step_world(dt: float) -> void:
	for i in fighters.size():
		_hit_ago[i] += dt
	super(dt)
	if predicting >= 0 or phase != Phase.FIGHT:
		return
	for i in fighters.size():
		var f := fighters[i]
		if f.is_alive() or f.gone:
			continue
		_wait[i] -= dt
		if _wait[i] <= 0.0:
			var at := _way_back(i)
			bring_back(i, at.origin, at.basis.get_rotation_quaternion(), (f.life + 1) % 256)
			events.append({"type": "respawn", "who": i, "at": f.born.origin, "turn": f.flight.rotation, "life": f.life})


func _step_fighter(i: int, dt: float) -> void:
	var f := fighters[i]
	f.guard = 0.0 if f.input.fire else maxf(f.guard - dt, 0.0)
	super(i, dt)


## Hits after the last kill no longer count.
func _land(shot: Shot, who: int) -> void:
	if phase != Phase.FIGHT:
		return
	if fighters[who].guard > 0.0:
		events.append({"type": "hit", "who": who, "at": shot.position, "shielded": true, "by": shot.owner, "from": shot.velocity.normalized(), "gun": shot.gun})
		return
	_hit_by[who] = shot.owner
	_hit_ago[who] = 0.0
	super(shot, who)


func _crash(who: int, speed: float) -> void:
	if fighters[who].guard <= 0.0:
		super(who, speed)


func _destroyed(who: int, by: int, swallowed := false) -> void:
	var accident := by < 0
	if accident and _hit_ago[who] < CREDIT:
		by = _hit_by[who]
	if phase != Phase.FIGHT:
		by = -1
	_wait[who] = AWAY
	super(who, by, swallowed)
	events[-1].accident = accident
	if by < 0:
		return
	score[by] += 1
	var f := fighters[by]
	if f.is_alive():
		f.hull = minf(f.hull + f.stats.hull * REPAIR, f.stats.hull)
	if score[by] >= wins:
		phase = Phase.ROUND_OVER
		phase_left = ROUND_PAUSE
		events.append({"type": "round_over", "winner": by})


## Only the kills end it.
func _check_round() -> void:
	pass


# How it stands ------------------------------------------------------------------------------

## Everyone, the best first. Those who left come last.
func standings() -> Array:
	var order := range(fighters.size())
	order.sort_custom(func(a: int, b: int) -> bool:
		var f := fighters[a]
		var g := fighters[b]
		if f.gone != g.gone:
			return g.gone
		if score[a] != score[b]:
			return score[a] > score[b]
		return f.deaths < g.deaths if f.deaths != g.deaths else a < b)
	return order


## Whoever has the most kills, or -1 if several do.
func leader() -> int:
	var most: int = score.max()
	return score.find(most) if most > 0 and score.count(most) == 1 else -1
