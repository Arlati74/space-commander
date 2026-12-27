class_name Duel
extends RefCounted
## The rules of a match between two teams of one to four. No nodes, so it can run
## on a server or thousands of times in a test. What happened each step is listed
## in `events` for the picture and sound to use.
##
## In a free for all (see Brawl) and in some races everyone is a team of their own.
##
## A player who joined someone else's match runs a copy that only predicts: it
## moves ships and draws shots, while the host decides who was hit.

enum Phase { COUNTDOWN, FIGHT, ROUND_OVER, FINISHED, BREAK }

const NOBODY := 255 ## for `predicting`, in the copy of someone who only watches
const COUNTDOWN := 3.0
const ROUND_PAUSE := 3.5
const GIMBAL_LOCK := 4.0 ## degrees off the nose at which guns take hold of a target
const GIMBAL_HOLD := 5.5 ## and at which they let go
const GIMBAL_SPEED := 45.0 ## degrees per second
const GUN_SPREAD := 0.6 ## degrees of scatter on every gun, so range and target size matter
const GRAZE := 0.5 ## metres a bolt may pass beside a hull and still count
const SAFE_IMPACT := 25.0 ## m/s of collision that does no harm
const IMPACT_DAMAGE := 0.55 ## per m/s above that

class Shot:
	var owner: int
	var gun: String
	var position: Vector3
	var velocity: Vector3
	var life: float ## seconds left before it fades or meets something solid
	var solid: bool ## ends on a rock instead of fading
	var movers: Array[MapMover] = [] ## moving parts of the map that may get in its way
	var met: MapMover ## the one it ends on, if any

var arena: Arena
var fighters: Array[Fighter] = []
var shots: Array[Shot] = []
var events: Array[Dictionary] = []
var phase := Phase.COUNTDOWN
var phase_left := COUNTDOWN
var round_index := 0
var wins := 3 ## rounds that win the match
var score: Array[int] = [0, 0] ## per team, of which a race can have more than two
var dice_seed := 1
var clock := 0.0 ## seconds fought this match
var breaks := false ## after a round everything waits in Phase.BREAK until `resume`, so that pilots may change ships
var solo := false ## everyone for themselves: each fighter is their own team, with the same number
var practice := false ## alone in the arena: no opponent, rounds or damage
var wreck_speed := 0.0 ## in practice: hitting something this fast ends the flight; 0 for never
var predicting := -1 ## in a copy of a hosted match: the fighter flown here
var _resumed := false
var _silent := false ## replaying the past, so nothing may be shown twice
var _dice := RandomNumberGenerator.new()


func _init(world: Arena, everyone: Array[Fighter], seed_value := 1, alone := false) -> void:
	arena = world
	practice = alone
	fighters = everyone
	dice_seed = seed_value
	_start_round()


func step(dt: float) -> void:
	events.clear()
	phase_left -= dt
	match phase:
		Phase.COUNTDOWN:
			if phase_left <= 0.0:
				phase = Phase.FIGHT
				events.append({"type": "go"})
			elif phase_left <= COUNTDOWN and ceili(phase_left) != ceili(phase_left + dt):
				events.append({"type": "count", "left": ceili(phase_left)})
		Phase.ROUND_OVER:
			if phase_left <= 0.0:
				if score.max() >= wins:
					phase = Phase.FINISHED
					events.append({"type": "finished", "winner": score.find(score.max())})
				elif breaks:
					phase = Phase.BREAK
					_resumed = false
					events.append({"type": "break"})
				else:
					_next_round()
		Phase.BREAK:
			if _resumed:
				_next_round()
	_step_time(dt)
	if phase == Phase.COUNTDOWN or phase == Phase.FINISHED or phase == Phase.BREAK:
		return
	if phase == Phase.FIGHT:
		clock += dt
	_step_world(dt)
	if phase == Phase.FIGHT and not practice:
		_check_round()


## One step of a copy of a hosted match. `again` replays a step that was already
## shown, after the host's word on how things stood before it.
func predict(dt: float, again := false) -> void:
	events.clear()
	_silent = again
	phase_left -= dt
	if phase == Phase.COUNTDOWN and phase_left <= 0.0:
		phase = Phase.FIGHT
	_step_time(dt)
	if phase == Phase.FIGHT or phase == Phase.ROUND_OVER:
		_step_world(dt)
	_silent = false


## Moving parts of the map start every round from the same place.
func _step_time(dt: float) -> void:
	arena.time = -clampf(phase_left, 0.0, COUNTDOWN) if phase == Phase.COUNTDOWN else arena.time + dt


func _step_world(dt: float) -> void:
	for i in fighters.size():
		_step_fighter(i, dt)
	_step_ship_contact(dt)
	if not _silent:
		_step_shots(dt)


func is_foe(i: int, other: int) -> bool:
	return other >= 0 and other < fighters.size() and fighters[other].team != fighters[i].team and fighters[other].is_alive()


## The fighter whose guns, markers and AI should care about, or null.
func foe_of(i: int) -> Fighter:
	return fighters[fighters[i].target] if is_foe(i, fighters[i].target) else null


## The enemy nearest the nose, with closer ones preferred. -1 if there is none.
func pick_target(i: int, skip := -1) -> int:
	var me := fighters[i].flight
	var best := -1
	var least := INF
	for n in fighters.size():
		if n == skip or not is_foe(i, n):
			continue
		var to := fighters[n].flight.position - me.position
		var cost := rad_to_deg(to.angle_to(me.forward())) + to.length() / 25.0 + (60.0 if fighters[n].guard > 0.0 else 0.0)
		if cost < least:
			least = cost
			best = n
	return best


## Takes a fighter out of the match when its player leaves.
func remove(i: int) -> void:
	var f := fighters[i]
	f.gone = true
	if f.is_alive() and not practice:
		f.hull = 0.0
		events.append({"type": "destroyed", "who": i, "by": -1})
	var staying := _teams(func(other: Fighter) -> bool: return not other.gone)
	if phase != Phase.FINISHED and staying.size() == 1:
		phase = Phase.FINISHED
		events.append({"type": "finished", "winner": staying[0]})


## The teams that have a fighter like that.
func _teams(like: Callable) -> Array[int]:
	var out: Array[int] = []
	for f in fighters:
		if not f.team in out and like.call(f):
			out.append(f.team)
	return out


## Seconds until a shot fired now could reach the target, or -1 if it never can.
static func flight_time(shooter: Fighter, target: Fighter, shot_speed: float) -> float:
	var to := target.flight.position - shooter.flight.position
	var drift := target.flight.velocity - shooter.flight.velocity
	var a := drift.length_squared() - shot_speed * shot_speed
	var b := 2.0 * to.dot(drift)
	var root := b * b - 4.0 * a * to.length_squared()
	if absf(a) < 0.001 or root < 0.0:
		return -1.0
	var t := (-b - sqrt(root)) / (2.0 * a)
	return t if t >= 0.0 else (-b + sqrt(root)) / (2.0 * a)


## Where to point so that a shot fired now meets the target, or null if it can't.
static func lead_point(shooter: Fighter, target: Fighter, shot_speed: float) -> Variant:
	var t := flight_time(shooter, target, shot_speed)
	if t < 0.0:
		return null
	return target.flight.position + (target.flight.velocity - shooter.flight.velocity) * t


## Where a shot along the nose is going, as seen against the target. It belongs to
## the shooter's aim: it swings with the nose, and trails it by how far the target
## moves across while the shot flies. Put this on the ship and shots land.
static func lag_point(shooter: Fighter, target: Fighter, shot_speed: float) -> Variant:
	var t := flight_time(shooter, target, shot_speed)
	if t < 0.0:
		return null
	var drift := target.flight.velocity - shooter.flight.velocity
	return shooter.flight.position + (shooter.flight.forward() * shot_speed - drift) * t


## The next round begins with the next step.
func resume() -> void:
	_resumed = true


func _next_round() -> void:
	round_index += 1
	_start_round()


## A copy of a hosted match goes on to the round the host has begun.
func follow_round(index: int) -> void:
	round_index = index
	phase = Phase.COUNTDOWN
	phase_left = COUNTDOWN
	arena.time = -COUNTDOWN
	shots.clear()
	place_fighters()


func restart_round() -> void:
	events.clear()
	_start_round()


func _start_round() -> void:
	phase = Phase.COUNTDOWN
	phase_left = COUNTDOWN
	arena.time = 0.0 if practice else -COUNTDOWN
	shots.clear()
	place_fighters()
	events.append({"type": "round", "index": round_index})
	if practice:
		fighters[0].reset(arena.spawn)
		phase = Phase.FIGHT
	else:
		events.append({"type": "count", "left": 3})


## Lines the teams up; they swap sides every round.
func place_fighters() -> void:
	var filled := [0, 0]
	for f in fighters:
		f.reset(arena.team_spawn((f.team + round_index) % 2, filled[f.team]))
		filled[f.team] += 1
		if f.gone:
			f.hull = 0.0


func _choose_target(i: int) -> void:
	var f := fighters[i]
	var chosen := f.target
	if is_foe(i, f.input.target):
		chosen = f.input.target
	elif not is_foe(i, f.target):
		chosen = pick_target(i)
	if chosen != f.target:
		f.target = chosen
		f.locked.fill(false)


func _step_fighter(i: int, dt: float) -> void:
	var f := fighters[i]
	if not f.is_alive():
		return
	f.recover(dt)
	f.flight.pull = arena.pull(f.flight.position)
	f.flight.step(f.input, dt)
	arena.contain(f.flight, dt)
	if arena.swallows(f.flight.position):
		_swallow(i)
		return
	# While replaying, only the pilot here can feel the difference.
	var impact := arena.collide(f.flight) if not _silent or i == predicting else 0.0
	if impact > 3.0 and not _silent:
		events.append({"type": "impact", "who": i, "speed": impact})
		_crash(i, impact)
	_choose_target(i)
	_step_gimbals(i, dt)
	if predicting >= 0 and i != predicting:
		return # the host tells of other ships' shots
	if f.input.fire and phase == Phase.FIGHT and f.is_alive():
		for slot in f.guns.size():
			_try_fire(i, slot)


func _try_fire(i: int, slot: int) -> void:
	var f := fighters[i]
	var gun: Dictionary = Blaster.ALL[f.guns[slot]]
	var cost: float = 1.0 / (gun.drain * gun.rate * f.guns.size())
	if f.cooldowns[slot] > 0.0 or f.energy < cost:
		return
	f.cooldowns[slot] = 1.0 / gun.rate
	f.energy -= cost
	f.since_shot = 0.0
	f.shots += 1
	var from := f.flight.position + f.flight.rotation * f.stats.gun_slots[slot]
	if _silent:
		return
	var aim := _aim(f, foe_of(i), slot, from)
	add_shots(i, slot, f.shots, from, aim, f.flight.velocity)
	events.append({"type": "shot", "who": i, "slot": slot, "gun": f.guns[slot], "count": f.shots, "from": from, "aim": aim, "drift": f.flight.velocity})


## Puts the pellets of one shot in the air. The scatter comes from the shot's
## number, so every copy of the match sees the same one. `late` moves them on by
## the time it took for the news to arrive.
func add_shots(i: int, slot: int, count: int, from: Vector3, aim: Vector3, drift: Vector3, late := 0.0) -> void:
	var gun: Dictionary = Blaster.ALL[fighters[i].guns[slot]]
	_dice.seed = hash([dice_seed, i, count])
	for pellet in int(gun.pellets):
		var side := aim.cross(Vector3.UP if absf(aim.y) < 0.9 else Vector3.RIGHT).normalized()
		side = side.rotated(aim, _dice.randf() * TAU)
		var way := aim.rotated(side, deg_to_rad(gun.spread + GUN_SPREAD) * sqrt(_dice.randf()))
		var shot := Shot.new()
		shot.owner = i
		shot.gun = fighters[i].guns[slot]
		shot.position = from
		shot.velocity = way * gun.speed + drift
		var speed := shot.velocity.length()
		shot.life = gun.range / gun.speed
		# Most scenery never moves, so where the shot would hit it is worked out once.
		var wall := _free_way(i, from, shot.velocity / speed, speed * shot.life)
		shot.solid = wall < speed * shot.life
		var swallowed := arena.well_ray(from, shot.velocity / speed, wall)
		if swallowed < wall: # it vanishes without a spark
			wall = swallowed
			shot.solid = false
		shot.life = wall / speed
		if late > 0.0:
			shot.position += shot.velocity * late
			shot.life -= late
		if shot.life > 0.0:
			shot.movers = arena.movers_along(shot.position, shot.velocity, shot.life)
			shots.append(shot)


## Metres a shot of this fighter can go before it meets something that never moves.
func _free_way(_i: int, from: Vector3, way: Vector3, reach: float) -> float:
	return arena.solids.ray(from, way, reach)


## A gun looks along its gimbal, and crosses the nose line at the target's distance.
func _aim(f: Fighter, target: Fighter, slot: int, muzzle: Vector3) -> Vector3:
	var distance := 600.0
	if target:
		distance = clampf(f.flight.position.distance_to(target.flight.position), 80.0, 1500.0)
	return (f.flight.position + f.flight.rotation * f.gimbals[slot] * distance - muzzle).normalized()


## Each gun swings onto the lead point once it is close to the nose and in range,
## and holds it until it slips too far away.
func _step_gimbals(i: int, dt: float) -> void:
	var f := fighters[i]
	var target := foe_of(i)
	var inverse := f.flight.rotation.inverse()
	var distance := f.flight.position.distance_to(target.flight.position) if target else INF
	var had := f.has_lock()
	for slot in f.guns.size():
		var gun: Dictionary = Blaster.ALL[f.guns[slot]]
		var wanted := Vector3.FORWARD
		var lead: Variant = lead_point(f, target, gun.speed) if target and distance < gun.range else null
		var caught := false
		if lead != null:
			var way: Vector3 = inverse * (lead - f.flight.position).normalized()
			caught = rad_to_deg(way.angle_to(Vector3.FORWARD)) < (GIMBAL_HOLD if f.locked[slot] else GIMBAL_LOCK) * f.input.gimbal
			if caught:
				wanted = way
		f.locked[slot] = caught
		var off := f.gimbals[slot].angle_to(wanted)
		if off > 0.00001:
			f.gimbals[slot] = f.gimbals[slot].slerp(wanted, minf(deg_to_rad(GIMBAL_SPEED) * dt / off, 1.0)).normalized()
	if f.has_lock() != had and not _silent:
		events.append({"type": "lock", "who": i, "on": not had})


func _step_shots(dt: float) -> void:
	var kept: Array[Shot] = []
	# Most shots are nowhere near a ship, so rule those out with little work.
	var fast := dt * 1900.0 # further than any shot and ship can close in a step
	var foes: Array[Array] = [] # per shooting team
	for side in score.size():
		foes.append(range(fighters.size()).filter(func(i: int) -> bool: return fighters[i].team != side and fighters[i].is_alive()))
	for shot in shots:
		var span := minf(dt, shot.life)
		for mover in shot.movers:
			var free := mover.sweep(shot.position, shot.position + shot.velocity * span, arena.time, dt)
			if free < 1.0: # it ends here, unless it meets a ship first
				span *= free
				shot.life = span
				shot.solid = true
				shot.met = mover
		var struck := -1
		for i: int in foes[fighters[shot.owner].team]:
			var reach := fast + maxf(fighters[i].stats.shape.reach, 25.0)
			if shot.position.distance_squared_to(fighters[i].flight.position) < reach * reach and fighters[i].is_alive() \
					and _strikes(shot, fighters[i], span, dt):
				struck = i
				break
		if struck >= 0:
			if predicting < 0:
				_land(shot, struck)
			continue
		shot.position += shot.velocity * span
		shot.life -= dt
		if shot.life > 0.0:
			kept.append(shot)
		elif shot.solid:
			_hit_solid(shot)
	shots = kept


## A shot has ended on something that is no ship.
func _hit_solid(shot: Shot) -> void:
	events.append({"type": "spark", "at": shot.position})


func _strikes(shot: Shot, target: Fighter, span: float, dt: float) -> bool:
	return strikes(shot, target, span, dt, Blaster.ALL[shot.gun].size.x * 0.5 + GRAZE)


## Sweeps the shot across the step in the target's own moving frame, so fast
## shots cannot skip through a ship. A hit moves the shot to where it struck.
static func strikes(shot: Shot, target: Fighter, span: float, dt: float, padding: float) -> bool:
	var before := target.flight.position - target.flight.velocity * dt
	var relative := shot.velocity - target.flight.velocity
	var length := relative.length() * span
	var to := before - shot.position
	var shape := target.stats.shape
	var reach := shape.reach + padding + length
	if length < 0.0001 or to.length_squared() > reach * reach:
		return false
	var inverse := target.flight.rotation.inverse()
	var from := inverse * -to
	var way := inverse * relative.normalized()
	var hit := shape.strike(from, way, length, padding, target.guns, target.stats.gun_slots)
	if hit < 0.0:
		return false
	shot.position = target.flight.position + target.flight.rotation * (from + way * hit)
	return true


func _land(shot: Shot, who: int) -> void:
	var target := fighters[who]
	var damage: float = Blaster.ALL[shot.gun].damage
	var shielded := target.shield > 0.0
	target.take_damage(damage)
	fighters[shot.owner].hits += 1
	fighters[shot.owner].damage_dealt += damage
	events.append({"type": "hit", "who": who, "at": shot.position, "shielded": shielded, "by": shot.owner, "from": shot.velocity.normalized(), "gun": shot.gun})
	if not target.is_alive():
		_destroyed(who, shot.owner)


func _destroyed(who: int, by: int, swallowed := false) -> void:
	fighters[who].deaths += 1
	if by >= 0:
		fighters[by].kills += 1
	events.append({"type": "destroyed", "who": who, "by": by, "swallowed": swallowed})


## Nothing comes back out of a black hole. In a copy of a match the host has the say.
func _swallow(who: int) -> void:
	if predicting >= 0:
		return
	fighters[who].hull = 0.0
	_destroyed(who, -1, true)


func _crash(who: int, speed: float) -> void:
	if practice and wreck_speed > 0.0 and speed >= wreck_speed:
		fighters[who].hull = 0.0
		_destroyed(who, -1)
		return
	if practice or predicting >= 0 or phase != Phase.FIGHT or speed < SAFE_IMPACT:
		return
	fighters[who].take_damage((speed - SAFE_IMPACT) * IMPACT_DAMAGE)
	if not fighters[who].is_alive():
		_destroyed(who, -1)


func _step_ship_contact(dt: float) -> void:
	for i in fighters.size():
		for k in range(i + 1, fighters.size()):
			if fighters[i].is_alive() and fighters[k].is_alive():
				_touch(i, k, dt)


func _touch(i: int, k: int, dt: float) -> void:
	var a := fighters[i].flight
	var b := fighters[k].flight
	var gap := b.position - a.position
	var move := (b.velocity - a.velocity) * dt # of b as seen from a
	var reach := a.stats.shape.reach + b.stats.shape.reach + move.length()
	if gap.length_squared() >= reach * reach:
		return
	# Every ball that fills one ship against those of the other: which met first?
	var others: Array[Vector4] = []
	for ball in b.stats.shape.fill:
		var at := gap - move + b.rotation * Vector3(ball.x, ball.y, ball.z)
		var near := a.stats.shape.reach + ball.w + move.length()
		if at.length_squared() < near * near:
			others.append(Vector4(at.x, at.y, at.z, ball.w))
	var first := INF
	var normal := Vector3.UP
	var overlap := 0.0
	var moved := move.length_squared()
	for ball in a.stats.shape.fill:
		var at := a.rotation * Vector3(ball.x, ball.y, ball.z)
		for other in others:
			var off := Vector3(other.x, other.y, other.z) - at
			var both := ball.w + other.w
			var t := clampf(-off.dot(move) / moved, 0.0, 1.0) if moved > 0.000001 else 0.0
			if (off + move * t).length_squared() >= both * both:
				continue
			var over := off.length_squared() - both * both
			if over > 0.0: # apart at first
				var half := off.dot(move)
				t = (-half - sqrt(maxf(half * half - moved * over, 0.0))) / moved
			else:
				t = 0.0
			var there := off + move * t
			var out := there.normalized() if there.length_squared() > 0.001 else Vector3.UP
			var deep := both - (there + move * (1.0 - t)).dot(out)
			if deep > 0.0 and (t < first or t == first and deep > overlap):
				first = t
				normal = out
				overlap = deep
	if first == INF:
		return
	a.position -= normal * overlap * 0.5
	b.position += normal * overlap * 0.5
	var closing := (a.velocity - b.velocity).dot(normal)
	if closing <= 0.0:
		return
	a.velocity -= normal * closing * 0.7
	b.velocity += normal * closing * 0.7
	for who: int in [i, k]:
		if not _silent:
			events.append({"type": "impact", "who": who, "speed": closing})
		_crash(who, closing * 0.7)


## What else a kind of match has to tell those who joined it, many times a second.
func put_extra(_b: StreamPeerBuffer) -> void:
	pass


func get_extra(_b: StreamPeerBuffer) -> void:
	pass


func _check_round() -> void:
	var up := _teams(func(f: Fighter) -> bool: return f.is_alive())
	if up.size() > 1:
		return
	phase = Phase.ROUND_OVER
	phase_left = ROUND_PAUSE
	var winner := -1
	if up.size() == 1:
		winner = up[0]
		score[winner] += 1
	events.append({"type": "round_over", "winner": winner})
