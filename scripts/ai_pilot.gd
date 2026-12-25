class_name AiPilot
extends RefCounted
## A simple opponent. It flies through ShipInput like a person does, with the
## same ship, guns and limits. Skill only changes how well it aims and reacts.

const SKILLS := { ## easiest first. `pace` is the share of cruise speed it uses, `rest` the seconds between its bursts
	"cadet": {"name": "CADET", "blurb": "Slow, and misses a lot. For your very first fights.",
		"wobble": 10.0, "lag": 0.9, "turning": 0.52, "react": 0.7, "dodge": 0.25, "pace": 0.85, "rest": 0.9},
	"rookie": {"name": "ROOKIE", "blurb": "Shoots wide and turns late. Good for finding your feet.",
		"wobble": 8.0, "lag": 0.7, "turning": 0.62, "react": 0.55, "dodge": 0.3, "pace": 1.0, "rest": 0.0},
	"pilot": {"name": "PILOT", "blurb": "Flies well and punishes straight lines.",
		"wobble": 4.6, "lag": 0.35, "turning": 0.85, "react": 0.25, "dodge": 0.7, "pace": 1.0, "rest": 0.0},
	"ace": {"name": "ACE", "blurb": "Dodges, leads its shots and rarely lets go.",
		"wobble": 2.0, "lag": 0.15, "turning": 1.0, "react": 0.08, "dodge": 1.0, "pace": 1.0, "rest": 0.0},
}
const THINK_EVERY := 4 ## ticks between the slower decisions
const BURST := 0.6 ## seconds of fire before a pilot that rests lets go of the trigger

var skill: Dictionary
var rng := RandomNumberGenerator.new()

var _time := 0.0
var _tick := 0
var _want := -1
var _phase := Vector2.ZERO
var _seen_velocity := Vector3.ZERO
var _dodge := Vector3.ZERO
var _dodge_left := 0.0
var _extend_left := 0.0
var _avoid := Vector3.ZERO
var _clear := true
var _blocked_for := 0.0 ## seconds without a clear line to the target
var _detour := Vector3.INF ## a place to fly to that gets around what is in the way
var _detour_left := 0.0
var _saving := false
var _locked_for := 0.0
var _fired_for := 0.0
var _rest_left := 0.0


func _init(skill_id := "pilot", seed_value := 1) -> void:
	skill = SKILLS[skill_id]
	rng.seed = seed_value
	_phase = Vector2(rng.randf(), rng.randf()) * TAU


func think(duel: Duel, who: int, dt: float) -> ShipInput:
	var me := duel.fighters[who]
	var ship := me.flight
	var input := ShipInput.new()
	input.limiter = skill.pace
	if _tick % 90 == 0: # now and then, turn on whoever is easiest to reach
		_want = duel.pick_target(who)
	input.target = _want
	var foe := duel.foe_of(who)
	_time += dt
	_tick += 1
	if foe == null:
		return input
	_seen_velocity = _seen_velocity.lerp(foe.flight.velocity, 1.0 - exp(-dt / skill.lag))
	var to := foe.flight.position - ship.position
	var distance := to.length()
	if _tick % THINK_EVERY == 0:
		_avoid = _find_danger(duel.arena, ship)
		_clear = duel.arena.ray(ship.position, to / distance, distance) >= distance - 1.0
		if not _clear and _blocked_for > 0.6 and _detour == Vector3.INF:
			_find_detour(duel.arena, ship, foe.flight.position)
	_blocked_for = 0.0 if _clear else _blocked_for + dt
	_detour_left -= dt
	if _clear or _detour_left <= 0.0 or ship.position.distance_to(_detour) < 25.0:
		_detour = Vector3.INF

	# Aim ahead of the target by the flight time of the main gun, a little off.
	var shot_speed: float = Blaster.ALL[me.guns[0]].speed
	var travel := distance / shot_speed
	var aim := to + (_seen_velocity - ship.velocity) * travel
	var local := ship.rotation.inverse() * aim.normalized()
	var wobble := deg_to_rad(skill.wobble)
	var error := Vector2(sin(_time * 1.3 + _phase.x) + 0.5 * sin(_time * 2.9 + _phase.y),
		cos(_time * 1.1 + _phase.y) + 0.5 * sin(_time * 3.3 + _phase.x)) * wobble * 0.65

	if distance < 110.0 and _extend_left <= 0.0:
		_extend_left = rng.randf_range(0.8, 1.6) # too close: slide past, then come round
	_extend_left -= dt

	# How fast the target is sliding across the view, so the nose can keep pace.
	var sliding := to.cross(_seen_velocity - ship.velocity) / (distance * distance)
	_steer(input, ship, local, error, ship.rotation.inverse() * sliding)

	# Keep a fighting distance, and slide around the target while doing so.
	_dodge_left -= dt
	if _dodge_left <= 0.0:
		_dodge_left = rng.randf_range(0.6, 1.7)
		_dodge = Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), 0).normalized()
	var threatened := foe.flight.forward().dot(-to / distance) > 0.97 or me.since_hit < 1.0
	var best := _best_range(me, foe)
	input.thrust = Vector3(0, 0, clampf((distance - best) / 120.0, -0.7, 1.0))
	input.thrust += _dodge * (1.0 if threatened else 0.45) * float(skill.dodge)
	if _extend_left > 0.0:
		input.thrust = Vector3(_dodge.x, _dodge.y, 0.4)
	input.boost = distance > 900.0 and ship.boost_level > 0.3 or (me.since_hit < 0.5 and skill.dodge > 0.9)
	if _detour != Vector3.INF:
		var there := ship.rotation.inverse() * (_detour - ship.position).normalized()
		_steer(input, ship, there, error * 0.3, Vector3.ZERO)
		input.thrust = Vector3(there.x, there.y, -there.z) * 0.75
		input.boost = false
	elif _avoid != Vector3.ZERO:
		var away := ship.rotation.inverse() * _avoid
		input.thrust = Vector3(away.x, away.y, -away.z)
		input.boost = ship.pull.length() > ship.stats.accel_down * 0.7 # out of a black hole's reach

	# Fire in bursts, and save energy for shots that can land.
	if me.energy < 0.08:
		_saving = true
	elif me.energy > 0.55:
		_saving = false
	_locked_for = _locked_for + dt if me.has_lock() else 0.0
	input.fire = _clear and not _saving and _locked_for > float(skill.react) and distance < 900.0
	_rest_left -= dt
	if skill.rest > 0.0 and input.fire:
		input.fire = _rest_left <= 0.0
		_fired_for += dt if input.fire else 0.0
		if _fired_for >= BURST:
			_fired_for = 0.0
			_rest_left = skill.rest
	return input


## Metres from which it likes to shoot.
func _best_range(me: Fighter, _foe: Fighter) -> float:
	return 220.0 if me.guns[0] == "scatter" else 380.0


## Looks for a place that can be reached in a straight line and sees the target. It tries
## a few each time, so it may take a moment. Sometimes any open way will do.
func _find_detour(arena: Arena, ship: FlightModel, goal: Vector3) -> void:
	var margin := ship.stats.collision_radius + 6.0
	for n in 3:
		var way := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
		var far := rng.randf_range(90.0, 380.0)
		if arena.ray(ship.position, way, far, margin) < far:
			continue
		var there := ship.position + way * far
		var to := goal - there
		if arena.ray(there, to.normalized(), to.length()) >= to.length() - 1.0 or (_blocked_for > 2.5 and far > 200.0):
			_detour = there
			_detour_left = far / 50.0 + 1.0
			return


## Turns so that `local` (a direction in ship space) ends up on the nose.
func _steer(input: ShipInput, ship: FlightModel, local: Vector3, error: Vector2, sliding: Vector3) -> void:
	var yaw := atan2(local.x, -local.z) + error.x
	var pitch := atan2(local.y, Vector2(local.x, local.z).length()) + error.y
	var limit: float = skill.turning
	var rate := ship.turn_rate()
	var accel := ship.turn_accel()
	input.turn.x = _ease(pitch, rate.x, accel.x) * limit + rad_to_deg(sliding.x) / rate.x
	input.turn.y = _ease(yaw, rate.y, accel.y) * limit - rad_to_deg(sliding.y) / rate.y
	input.turn = input.turn.clamp(Vector3.ONE * -limit, Vector3.ONE * limit)
	# Roll the target toward the top of the canopy, because pitch is the fastest turn.
	if absf(yaw) > 0.35:
		input.turn.z = clampf(atan2(local.x, maxf(local.y, 0.0) + 0.2) * 0.8, -1.0, 1.0) * limit


## The fastest turn that can still stop on the mark, as -1..1.
static func _ease(angle: float, rate: float, accel: float) -> float:
	var degrees := rad_to_deg(absf(angle))
	return signf(angle) * minf(minf(sqrt(2.0 * accel * degrees) * 0.75, degrees * 6.0) / rate, 1.0)


## A push away from the nearest thing this course would hit, or zero.
static func _find_danger(arena: Arena, ship: FlightModel) -> Vector3:
	if ship.position.length() > Arena.RADIUS - 150.0:
		return -ship.position.normalized()
	var out := _shun_holes(arena, ship)
	if out != Vector3.ZERO:
		return out
	var speed := ship.velocity.length()
	if speed < 5.0:
		return _dodge_movers(arena, ship)
	var way := ship.velocity / speed
	var margin := ship.stats.collision_radius + 14.0
	var look := speed * 1.2 + speed * speed / (2.0 * ship.stats.accel_retro)
	var worst := INF
	var push := Vector3.ZERO
	for rock in arena.rocks:
		var to := rock.position - ship.position
		var along := to.dot(way)
		var reach := rock.radius + margin
		if along < -reach or along - reach > look:
			continue
		var side := to - way * along
		if side.length() < reach and along < worst:
			worst = along
			push = (-side.normalized() if side.length() > 1.0 else way.cross(Vector3.UP).normalized()) - way * 0.35
	var hit := arena.solids.ray(ship.position, way, look, margin) if worst == INF else INF
	if hit < look:
		push = -way + way.cross(Vector3.UP) * 0.5
	return push.normalized() if push != Vector3.ZERO else _dodge_movers(arena, ship)


## Away from a black hole that is too close, or that this course leads into.
static func _shun_holes(arena: Arena, ship: FlightModel) -> Vector3:
	for well in arena.wells:
		var to := well.position - ship.position
		var far := to.length()
		var strong := sqrt(well.strength / ship.stats.accel_down) # where the weakest thrusters just hold
		if far < strong * 1.15:
			return -to / far
		# With this much speed towards it, how much room is needed to pass by?
		var closing := maxf(ship.velocity.dot(to) / far, 0.0)
		var aside := (ship.velocity - to / far * closing)
		if far - closing * closing / (1.2 * ship.stats.accel_down) < strong * 1.15 and to.cross(ship.velocity.normalized()).length() < strong * 1.3:
			return (aside.normalized() - to / far * 0.7).normalized() if aside.length() > 2.0 else -to / far
	return Vector3.ZERO


## The same for the moving parts of a map, which may also come at a ship that stands still.
static func _dodge_movers(arena: Arena, ship: FlightModel) -> Vector3:
	const AHEAD := 1.6 # seconds
	var margin := ship.stats.collision_radius + 14.0
	var first := AHEAD
	var push := Vector3.ZERO
	for mover in arena.movers:
		if not mover.is_near(ship.position, ship.velocity.length() * AHEAD + 120.0, arena.time) or not mover.settle(arena.time, Arena.STEP):
			continue
		var closing := ship.velocity - mover.drift(ship.position, Arena.STEP)
		var speed := closing.length()
		if speed < 3.0:
			continue
		var way := closing / speed
		var hit := mover.ray(ship.position, way, speed * first, margin, arena.time)
		if hit < speed * first:
			first = hit / speed
			push = -way + way.cross(Vector3.UP if absf(way.y) < 0.9 else Vector3.RIGHT) * 0.8
	return push.normalized()
