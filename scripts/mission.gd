class_name Mission
extends Duel
## The first mission: one to four pilots, launched from their own small carrier, against a giant
## alien one. A bubble stops every shot from outside, but ships can fly in. Six generators inside
## feed it. Once they are gone the hull can be hurt, and the ship breaks apart in stages. Its
## railgun needs one hit, but it aims by turning the whole ship. Fighters come in waves until it
## is gone. As in a duel, the host's copy decides. No nodes.
##
## `fighters` has the pilots first, then the places for alien fighters, which come back as
## others of their kind, and then the parts of the carrier that can be shot.

const LEVELS := {
	"easy": {"name": "EASY", "blurb": "Few fighters, and a slow gun. More ships to spare.",
		"lives": 5, "swarm": 2.0, "grow": 0.35, "skills": ["cadet"], "late": ["cadet", "rookie"], "turn": 5.0, "cool": 11.0, "charge": 4.6, "lock": 1.6, "hull": 5000.0, "generator": 220.0, "rest": 13.0},
	"normal": {"name": "NORMAL", "blurb": "A steady stream of fighters. Watch the bow.",
		"lives": 4, "swarm": 3.0, "grow": 0.5, "skills": ["cadet", "rookie"], "late": ["rookie", "pilot"], "turn": 6.5, "cool": 8.0, "charge": 3.8, "lock": 1.25, "hull": 7500.0, "generator": 290.0, "rest": 9.0},
	"hard": {"name": "HARD", "blurb": "A swarm that can fly, and a gun that hardly rests.",
		"lives": 3, "swarm": 4.0, "grow": 0.7, "skills": ["rookie", "pilot"], "late": ["pilot", "ace"], "turn": 8.0, "cool": 6.0, "charge": 3.2, "lock": 1.0, "hull": 9500.0, "generator": 340.0, "rest": 7.0},
}
const LEVEL := "normal"
const EXTRA_LIVES := 2 ## for every player after the first
const SEATS := 4
const AWAY := 4.0 ## seconds before a lost pilot launches again
const AWAY_AI := 16.0 ## a wingman takes longer, but costs none of the spare ships
const GUARD := 3.0
const ALIEN_GUARD := 1.0
const LAUNCH_SPEED := 120.0
const ALIEN_SPEED := 100.0
const STAGGER := 0.45 ## seconds between two fighters of a wave
const PATIENCE := 32.0 ## and until the next wave comes anyway
const WEAK := 2.5 ## times the damage on a weak spot
const CONE := 20.0 ## degrees off the bow within which the gun can be aimed
const BEAM := 12.0 ## metres around the beam that nothing survives
const RANGE := 4200.0
const FIRST_SHOT := 3.0 ## seconds before it is ready the first time: on the way in, everyone should meet it
const TILT := 32.0 ## degrees the carrier can look up or down
const STAGES: Array[float] = [0.66, 0.33] ## shares of the hull at which something comes off
const DRIFT := 14.0 ## seconds a lost section burns before it is gone
const FINALE := 9.0

const WINGMEN: Array[String] = ["MAVERIK", "NOVA", "ROOK"]
const WING_GUNS: Array[String] = ["pulse", "repeater"]
const WING_SKILL := "pilot"

enum Rail { COOLING, CHARGING, LOCKED }

var carrier: Carrier
var level: Dictionary
var pilots := 0 ## how many of the fighters are on the players' side
var slots := 0 ## and how many places there are for aliens after them
var humans: Array[int] = []
var lives := 0 ## spare ships left for all players together
var wave := 0
var hull := 0.0
var hull_full := 0.0
var shield_up := true
var rail := Rail.COOLING
var rail_left := 0.0 ## seconds until it is ready, takes hold, or fires
var rail_target := -1
var rail_aim := Vector3.BACK ## where it points, in the world
var _wait: Array[float] = [] ## seconds until each comes back, or INF
var _queue := 0 ## aliens still to launch
var _next_launch := 0.0
var _wave_left := 0.0
var _bay := 0
var _prey := -1 ## whom the carrier turns to
var _prey_left := 0.0
var _side_damage := [0.0, 0.0]
var _doom := 0.0
var _luck := RandomNumberGenerator.new()


## `everyone` are the pilots, and `players` which of them are flown by people.
func _init(world: Arena, everyone: Array[Fighter], players: Array[int], level_id: String, seed_value := 1) -> void:
	carrier = world.carrier
	level = LEVELS[level_id]
	humans = players.duplicate()
	pilots = everyone.size()
	slots = clampi(6 + pilots * 2, 8, 12)
	_luck.seed = seed_value
	var all := everyone.duplicate()
	for i in pilots:
		all[i].kind = Fighter.PILOT
		all[i].slim = not i in humans
	for n in slots:
		var alien := Fighter.new("stinger", ["sting"] as Array[String], 1, "ALIEN")
		alien.kind = Fighter.ALIEN
		alien.slim = true
		alien.skin = "hive"
		all.append(alien)
	for n in Carrier.GENERATORS.size():
		all.append(Part.new(true, n, level.generator * (0.6 + 0.4 * strength())))
	for n in Carrier.CORES.size():
		all.append(Part.new(false, n, 1000.0))
	_wait.resize(all.size())
	super(world, all, seed_value)
	wins = 1


## How many pilots the players' side is worth; a wingman counts for half.
func strength() -> float:
	return maxf(humans.size() + 0.5 * (pilots - humans.size()), 1.0)


func place_fighters() -> void:
	carrier.reset()
	lives = level.lives + EXTRA_LIVES * maxi(humans.size() - 1, 0)
	hull_full = level.hull * (0.2 + 0.8 * strength())
	hull = hull_full
	shield_up = true
	wave = 0
	rail = Rail.COOLING
	rail_left = FIRST_SHOT
	rail_target = -1
	_queue = 0
	_wave_left = 3.0
	_prey = -1
	_prey_left = 0.0
	_side_damage = [0.0, 0.0]
	_wait.fill(INF)
	for i in fighters.size():
		var f := fighters[i]
		if f.kind == Fighter.PILOT:
			f.reset(Carrier.launch(i))
			if f.gone:
				f.hull = 0.0
		else:
			f.reset(Transform3D(Basis.IDENTITY, Carrier.PLACE))
			if f.kind == Fighter.ALIEN or not (f as Part).generator:
				f.hull = 0.0
			if f is Part:
				f.ride(carrier, arena.time, Arena.STEP)


func part(i: int) -> Part:
	return fighters[i] as Part


func generators_left() -> int:
	var count := 0
	for n in Carrier.GENERATORS.size():
		count += int(fighters[pilots + slots + n].is_alive())
	return count


func aliens_alive() -> int:
	var count := 0
	for i in range(pilots, pilots + slots):
		count += int(fighters[i].is_alive())
	return count


func is_inside(i: int) -> bool:
	return carrier.surrounds(fighters[i].flight.position, arena.time)


## How much of the carrier is broken, 0 to 3.
func stage() -> int:
	return 0 if shield_up else 3 if not (carrier.is_whole(Carrier.PORT) or carrier.is_whole(Carrier.STARBOARD)) else 1 if carrier.is_whole(Carrier.PORT) and carrier.is_whole(Carrier.STARBOARD) else 2


# Who is after whom ------------------------------------------------------------------------

## The parts of the carrier only count for pilots who can hurt them.
func is_foe(i: int, other: int) -> bool:
	if not super(i, other):
		return false
	var f := fighters[other]
	if f.kind != Fighter.PART:
		return true
	if fighters[i].kind != Fighter.PILOT:
		return false
	return is_inside(i) if (f as Part).generator else not shield_up


## Aliens spread out over the pilots.
func pick_target(i: int, skip := -1) -> int:
	if fighters[i].kind != Fighter.ALIEN:
		return super(i, skip)
	var me := fighters[i].flight
	var best := -1
	var least := INF
	for n in pilots:
		if n == skip or not is_foe(i, n):
			continue
		var to := fighters[n].flight.position - me.position
		var cost := to.length() / 12.0 + (80.0 if fighters[n].guard > 0.0 else 0.0)
		for k in range(pilots, pilots + slots):
			if k != i and fighters[k].target == n and fighters[k].is_alive():
				cost += 30.0
		if cost < least:
			least = cost
			best = n
	return best


## There is so much to shoot at here that the guns go over to whatever a pilot points at,
## once the last target is far off the nose.
func _choose_target(i: int) -> void:
	super(i)
	var f := fighters[i]
	if f.kind != Fighter.PILOT or not i in humans or not is_foe(i, f.target) or is_foe(i, f.input.target):
		return
	if _off_nose(f, f.target) < 38.0:
		return
	var other := pick_target(i, f.target)
	if other >= 0 and _off_nose(f, other) < 14.0:
		f.target = other
		f.locked.fill(false)


func _off_nose(f: Fighter, other: int) -> float:
	return rad_to_deg((fighters[other].flight.position - f.flight.position).angle_to(f.flight.forward()))


# One step ---------------------------------------------------------------------------------

func step(dt: float) -> void:
	var before := phase
	super(dt)
	_catapult(before)


func predict(dt: float, again := false) -> void:
	var before := phase
	super(dt, again)
	_catapult(before)


## Thrown out of the launch bays as the countdown ends.
func _catapult(before: Phase) -> void:
	if before == Phase.COUNTDOWN and phase == Phase.FIGHT:
		for i in pilots:
			fighters[i].flight.velocity = fighters[i].flight.forward() * LAUNCH_SPEED


func _step_world(dt: float) -> void:
	var deciding := predicting < 0
	if deciding and phase == Phase.FIGHT:
		_steer(dt)
		_step_rail(dt)
		_step_waves(dt)
	super(dt)
	if not deciding:
		return
	if phase == Phase.FIGHT:
		_step_returns(dt)
		if phase == Phase.FIGHT:
			_check_lost()
	elif score[0] > 0: # without their carrier the fighters burn out, one after another
		_doom -= dt
		if _doom <= 0.0:
			_doom = 0.35
			for i in range(pilots, pilots + slots):
				if fighters[i].is_alive():
					fighters[i].hull = 0.0
					_destroyed(i, -1)
					break


func _step_fighter(i: int, dt: float) -> void:
	var f := fighters[i]
	if f.kind == Fighter.PART:
		(f as Part).ride(carrier, arena.time, dt)
		return
	f.guard = 0.0 if f.input.fire and f.kind == Fighter.PILOT else maxf(f.guard - dt, 0.0)
	super(i, dt)


## Ships meet each other and the parts of the carrier; the swarm keeps out of its own way.
func _step_ship_contact(dt: float) -> void:
	for i in pilots:
		if fighters[i].is_alive():
			for k in range(i + 1, fighters.size()):
				if fighters[k].is_alive():
					_touch(i, k, dt)


## The bow follows whoever is easiest to reach outside the bubble.
func _steer(dt: float) -> void:
	_prey_left -= dt
	if _prey < 0 or not fighters[_prey].is_alive() or _prey_left <= 0.0:
		_prey_left = 9.0
		_prey = -1
		var least := INF
		for i in pilots:
			if not fighters[i].is_alive():
				continue
			var cost := _off_bow(fighters[i].flight.position) + (120.0 if is_inside(i) else 0.0) + _luck.randf() * 40.0
			if cost < least:
				least = cost
				_prey = i
	var helm := carrier.helm
	var way := (fighters[_prey].flight.position - Carrier.PLACE).normalized() if _prey >= 0 else carrier.pose(arena.time).basis * Vector3.FORWARD
	var fastest := deg_to_rad(level.turn)
	var tilt := deg_to_rad(TILT)
	var yaw := wrapf(atan2(-way.x, -way.z) - helm.yaw - helm.yaw_rate * (arena.time - helm.time), -PI, PI)
	var pitch := clampf(asin(clampf(way.y, -1.0, 1.0)), -tilt, tilt) - helm.pitch - helm.pitch_rate * (arena.time - helm.time)
	var ease_in := dt * fastest * 0.5 # two seconds to get going
	carrier.steer(arena.time, move_toward(helm.yaw_rate, clampf(yaw * 0.8, -fastest, fastest), ease_in),
		move_toward(helm.pitch_rate, clampf(pitch * 0.8, -fastest, fastest) * 0.6, ease_in))


func _off_bow(at: Vector3) -> float:
	var pose := carrier.pose(arena.time)
	return rad_to_deg((at - pose * Carrier.MUZZLE).angle_to(pose.basis * Vector3.FORWARD))


# The railgun --------------------------------------------------------------------------------

func _step_rail(dt: float) -> void:
	rail_left -= dt
	match rail:
		Rail.COOLING:
			if rail_left <= 0.0:
				rail_target = _find_victim()
				if rail_target < 0:
					rail_left = 0.4
					return
				rail = Rail.CHARGING
				rail_left = level.charge - level.lock
				_aim_rail(1.0)
				events.append({"type": "rail_charge", "who": rail_target})
		Rail.CHARGING:
			_aim_rail(dt)
			if rail_left <= 0.0:
				rail = Rail.LOCKED
				rail_left = level.lock
				events.append({"type": "rail_lock", "who": rail_target})
		Rail.LOCKED:
			if rail_left <= 0.0:
				_fire_rail()
				rail = Rail.COOLING
				rail_left = level.cool * _luck.randf_range(0.85, 1.2)
				rail_target = -1


## Someone in front of the bow whom nothing hides.
func _find_victim() -> int:
	var from := carrier.pose(arena.time) * Carrier.MUZZLE
	var best := -1
	var least := INF
	for i in pilots:
		var f := fighters[i]
		if not f.is_alive() or f.guard > 0.0:
			continue
		var to := f.flight.position - from
		var off := _off_bow(f.flight.position)
		if off > CONE or arena.solids.ray(from, to.normalized(), to.length()) < to.length():
			continue
		var cost := off + _luck.randf() * 12.0
		if cost < least:
			least = cost
			best = i
	return best


## It points to where the target will be when it fires. Whoever flies straight on is hit.
func _aim_rail(dt: float) -> void:
	if rail_target < 0:
		return
	var pose := carrier.pose(arena.time)
	var from := pose * Carrier.MUZZLE
	var ship := fighters[rail_target].flight
	var bow := pose.basis * Vector3.FORWARD
	var wanted := rail_aim
	if fighters[rail_target].is_alive():
		wanted = (ship.position + ship.velocity * (maxf(rail_left, 0.0) + level.lock) - from).normalized()
	var off := bow.angle_to(wanted)
	if off > deg_to_rad(CONE):
		wanted = bow.slerp(wanted, deg_to_rad(CONE) / off).normalized()
	rail_aim = rail_aim.lerp(wanted, 1.0 - exp(-9.0 * dt)).normalized()


## Where the beam starts and where it ends.
func rail_line() -> Array[Vector3]:
	var from := carrier.pose(arena.time) * Carrier.MUZZLE
	return [from, from + rail_aim * arena.solids.ray(from, rail_aim, RANGE)]


func _fire_rail() -> void:
	var line := rail_line()
	events.append({"type": "rail_fire", "from": line[0], "to": line[1]})
	for i in pilots + slots:
		var f := fighters[i]
		if not f.is_alive() or f.guard > 0.0:
			continue
		var near := Geometry3D.get_closest_point_to_segment(f.flight.position, line[0], line[1])
		if near.distance_to(f.flight.position) < BEAM + f.stats.collision_radius * 0.5:
			f.hull = 0.0
			_destroyed(i, -1)
			events[-1].rail = true


# Waves ---------------------------------------------------------------------------------------

func _step_waves(dt: float) -> void:
	_wave_left -= dt
	if _wave_left <= 0.0 or (_queue == 0 and aliens_alive() <= 1 and _wave_left < PATIENCE - level.rest):
		_send_wave(0)
	_next_launch -= dt
	if _queue > 0 and _next_launch <= 0.0:
		_next_launch = STAGGER
		for i in range(pilots, pilots + slots):
			if not fighters[i].is_alive() and _wait[i] == INF:
				_queue -= 1
				_launch_alien(i)
				return
		_queue = mini(_queue, 2) # no room: only a few of them wait for it


func _send_wave(extra: int) -> void:
	wave += 1
	_wave_left = PATIENCE
	_queue += roundi(level.swarm * (0.55 + 0.45 * strength()) + wave * level.grow) + extra
	events.append({"type": "wave", "index": wave, "extra": extra > 0})


func _launch_alien(i: int) -> void:
	var pose := carrier.pose(arena.time)
	_bay = (_bay + 1) % Carrier.BAYS.size()
	var way := (pose.basis * Carrier.BAY_WAYS[_bay]).normalized()
	_back(i, pose * Carrier.BAYS[_bay], Basis.looking_at(way, Vector3.UP).get_rotation_quaternion())


## Which AI flies an alien that has just launched.
func skill_of_alien() -> String:
	var late: bool = _luck.randf() < clampf(wave * 0.09, 0.0, 0.9)
	var some: Array = level.late if late else level.skills
	return some[_luck.randi() % some.size()]


# Coming back ------------------------------------------------------------------------------------

func _back(i: int, at: Vector3, turn: Quaternion) -> void:
	_wait[i] = INF
	bring_back(i, at, turn, (fighters[i].life + 1) % 256)
	events.append({"type": "respawn", "who": i, "at": at, "turn": fighters[i].flight.rotation, "life": fighters[i].life})


## Puts a ship into the fight. A copy of the match does it when the host says so.
func bring_back(who: int, at: Vector3, turn: Quaternion, life: int) -> void:
	var f := fighters[who]
	f.reset(Transform3D(Basis(turn), at))
	f.born = Transform3D(Basis(turn), at)
	f.life = life
	var alien := f.kind == Fighter.ALIEN
	f.guard = ALIEN_GUARD if alien else GUARD
	f.flight.velocity = f.flight.forward() * (ALIEN_SPEED if alien else LAUNCH_SPEED)


func _step_returns(dt: float) -> void:
	for i in pilots:
		if fighters[i].is_alive() or fighters[i].gone or _wait[i] == INF:
			continue
		_wait[i] -= dt
		if _wait[i] <= 0.0:
			var at := Carrier.launch(i)
			_back(i, at.origin, at.basis.get_rotation_quaternion())


## Lost when no player is in the air and none is coming back.
func _check_lost() -> void:
	for i in humans:
		if not fighters[i].gone and (fighters[i].is_alive() or _wait[i] < INF):
			return
	_end(1, ROUND_PAUSE + 1.0)


func _end(winner: int, pause: float) -> void:
	phase = Phase.ROUND_OVER
	phase_left = pause
	score[winner] = 1
	events.append({"type": "round_over", "winner": winner})


func _check_round() -> void:
	pass


## A wingman goes on; without players it is over.
func remove(i: int) -> void:
	var f := fighters[i]
	f.gone = true
	if f.is_alive():
		f.hull = 0.0
		events.append({"type": "destroyed", "who": i, "by": -1})
	if phase != Phase.FINISHED and humans.all(func(n: int) -> bool: return fighters[n].gone):
		phase = Phase.FINISHED
		events.append({"type": "finished", "winner": 1})


# Damage -------------------------------------------------------------------------------------------

func _step_shots(dt: float) -> void:
	if shield_up:
		var kept: Array[Shot] = []
		for shot in shots:
			if fighters[shot.owner].team == 0:
				var span := minf(dt, shot.life)
				var share := carrier.enters(shot.position, shot.position + shot.velocity * span, arena.time)
				if share <= 1.0:
					events.append({"type": "ripple", "at": shot.position + shot.velocity * span * share, "by": shot.owner})
					continue
			kept.append(shot)
		shots = kept
	super(dt)


## A shot has ended on something solid.
func _hit_solid(shot: Shot) -> void:
	var section := shot.met as Carrier.Section
	if section == null or fighters[shot.owner].team != 0 or shield_up or not carrier.is_whole(section.index) or phase != Phase.FIGHT:
		super(shot)
		return
	events.append({"type": "hull", "at": shot.position, "by": shot.owner, "weak": false})
	if predicting < 0:
		var damage: float = Blaster.ALL[shot.gun].damage
		fighters[shot.owner].hits += 1
		fighters[shot.owner].damage_dealt += damage
		_hurt_carrier(damage, shot.position)


func _land(shot: Shot, who: int) -> void:
	if phase != Phase.FIGHT:
		return
	var target := fighters[who]
	if target.guard > 0.0:
		events.append({"type": "hit", "who": who, "at": shot.position, "shielded": true, "by": shot.owner, "from": shot.velocity.normalized(), "gun": shot.gun})
		return
	if target.kind != Fighter.PART:
		super(shot, who)
		return
	var damage: float = Blaster.ALL[shot.gun].damage
	fighters[shot.owner].hits += 1
	events.append({"type": "hit", "who": who, "at": shot.position, "shielded": false, "by": shot.owner, "from": shot.velocity.normalized(), "gun": shot.gun})
	if not (target as Part).generator:
		fighters[shot.owner].damage_dealt += damage * WEAK
		target.since_hit = 0.0
		_hurt_carrier(damage * WEAK, shot.position)
		return
	fighters[shot.owner].damage_dealt += damage
	target.take_damage(damage)
	if target.is_alive():
		return
	var left := generators_left()
	events.append({"type": "generator", "who": who, "by": shot.owner, "left": left})
	if left == 0:
		_drop_shield()
	else:
		_send_wave(1 + (Carrier.GENERATORS.size() - left) / 3)


func _drop_shield() -> void:
	shield_up = false
	for i in range(pilots + slots + Carrier.GENERATORS.size(), fighters.size()):
		fighters[i].hull = fighters[i].stats.hull
	events.append({"type": "shield_down"})
	_send_wave(3)


func _hurt_carrier(damage: float, at: Vector3) -> void:
	var before := hull / hull_full
	hull = maxf(hull - damage, 0.0)
	var local := carrier.pose(arena.time).affine_inverse() * at
	if absf(local.x) > 120.0:
		_side_damage[0 if local.x < 0.0 else 1] += damage
	var now := hull / hull_full
	if before > STAGES[0] and now <= STAGES[0]:
		_lose_section(Carrier.PORT if _side_damage[0] >= _side_damage[1] else Carrier.STARBOARD, DRIFT)
		_send_wave(2)
	elif before > STAGES[1] and now <= STAGES[1]:
		_lose_section(Carrier.STARBOARD if carrier.is_whole(Carrier.STARBOARD) else Carrier.PORT, DRIFT)
		_lose_section(Carrier.TOWER, DRIFT)
		_send_wave(3)
	elif now <= 0.0:
		rail = Rail.COOLING
		rail_target = -1
		_doom = 0.6
		_lose_section(Carrier.BOW, FINALE - 2.0)
		_lose_section(Carrier.STERN, FINALE - 1.4)
		events.append({"type": "carrier_lost"})
		_end(0, FINALE)


func _lose_section(index: int, lasts: float) -> void:
	if not carrier.is_whole(index):
		return
	carrier.break_off(index, arena.time, lasts)
	for i in range(pilots + slots + Carrier.GENERATORS.size(), fighters.size()):
		if Carrier.CORE_ON[part(i).index] == index:
			fighters[i].hull = 0.0
	events.append({"type": "section", "index": index})


func _crash(who: int, speed: float) -> void:
	var f := fighters[who]
	if f.kind == Fighter.PART or f.guard > 0.0:
		return
	super(who, speed * (0.6 if f.kind == Fighter.ALIEN else 1.0))


func _destroyed(who: int, by: int, swallowed := false) -> void:
	super(who, by, swallowed)
	if fighters[who].kind != Fighter.PILOT or phase != Phase.FIGHT:
		return
	if not who in humans:
		_wait[who] = AWAY_AI
	elif lives > 0:
		lives -= 1
		_wait[who] = AWAY
	else:
		_wait[who] = INF
	events[-1].last = _wait[who] == INF


# For everyone who joined ----------------------------------------------------------------------------

func put_extra(b: StreamPeerBuffer) -> void:
	b.put_u8(lives)
	b.put_u16(wave)
	b.put_u8(int(shield_up) | rail << 1)
	b.put_float(hull)
	var helm := carrier.helm
	for v: float in [helm.yaw, helm.pitch, helm.yaw_rate, helm.pitch_rate, helm.time, rail_left, rail_aim.x, rail_aim.y, rail_aim.z]:
		b.put_float(v)
	b.put_8(rail_target)
	var broken := 0
	for i in 5:
		broken |= int(not carrier.is_whole(i)) << i
	b.put_u8(broken)
	for i in 5:
		if not carrier.is_whole(i):
			for v: float in [helm.broke[i], helm.broke_turn[i].x, helm.broke_turn[i].y, helm.burnt[i]]:
				b.put_float(v)


func get_extra(b: StreamPeerBuffer) -> void:
	lives = b.get_u8()
	wave = b.get_u16()
	var flags := b.get_u8()
	shield_up = flags & 1
	rail = clampi(flags >> 1, 0, 2) as Rail
	hull = b.get_float()
	var helm := carrier.helm
	helm.yaw = b.get_float()
	helm.pitch = b.get_float()
	helm.yaw_rate = b.get_float()
	helm.pitch_rate = b.get_float()
	helm.time = b.get_float()
	rail_left = b.get_float()
	rail_aim = Vector3(b.get_float(), b.get_float(), b.get_float())
	rail_target = clampi(b.get_8(), -1, pilots - 1)
	var broken := b.get_u8()
	for i in 5:
		if broken >> i & 1:
			helm.broke[i] = b.get_float()
			helm.broke_turn[i] = Vector2(b.get_float(), b.get_float())
			helm.burnt[i] = b.get_float()
	carrier.forget()


## Is this something only a mission tells of?
static func is_news(e: Dictionary) -> bool:
	return e.type in ["generator", "shield_down", "section", "carrier_lost", "wave", "rail_charge", "rail_lock", "rail_fire"]


## Checks such news from the host.
func makes_sense(e: Dictionary) -> bool:
	match e.type:
		"generator": return e.get("who") is int and fighters[e.who].kind == Fighter.PART and e.get("by") is int and e.get("left") is int
		"section": return e.get("index") is int and e.index in range(carrier.sections.size())
		"wave": return e.get("index") is int and e.get("extra") is bool
		"rail_charge", "rail_lock": return e.get("who") is int
		"rail_fire": return e.get("from") is Vector3 and e.get("to") is Vector3 and e.from.is_finite() and e.to.is_finite()
	return true


# How it stands --------------------------------------------------------------------------------------

## The pilots, the best first.
func standings() -> Array:
	var order := range(pilots)
	order.sort_custom(func(a: int, b: int) -> bool:
		var f := fighters[a]
		var g := fighters[b]
		return f.damage_dealt > g.damage_dealt if f.damage_dealt != g.damage_dealt else a < b)
	return order
