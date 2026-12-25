class_name Siege
extends Mission
## The mission against a giant alien carrier. A bubble stops every shot from outside, but ships
## can fly in. Six generators inside feed it. Once they are gone the hull can be hurt, and the
## ship breaks apart in stages. Its railgun needs one hit, but it aims by turning the whole
## ship. Fighters come in waves until it is gone.

const LEVELS_OF := {
	"easy": {"name": "EASY", "blurb": "Few fighters, and a slow gun. More ships to spare.",
		"lives": 5, "swarm": 2.0, "grow": 0.35, "skills": ["cadet"], "late": ["cadet", "rookie"], "turn": 5.0, "cool": 11.0, "charge": 4.6, "lock": 1.6, "hull": 5000.0, "generator": 220.0, "rest": 13.0},
	"normal": {"name": "NORMAL", "blurb": "A steady stream of fighters. Watch the bow.",
		"lives": 4, "swarm": 3.0, "grow": 0.5, "skills": ["cadet", "rookie"], "late": ["rookie", "pilot"], "turn": 6.5, "cool": 8.0, "charge": 3.8, "lock": 1.25, "hull": 7500.0, "generator": 290.0, "rest": 9.0},
	"hard": {"name": "HARD", "blurb": "A swarm that can fly, and a gun that hardly rests.",
		"lives": 3, "swarm": 4.0, "grow": 0.7, "skills": ["rookie", "pilot"], "late": ["pilot", "ace"], "turn": 8.0, "cool": 6.0, "charge": 3.2, "lock": 1.0, "hull": 9500.0, "generator": 340.0, "rest": 7.0},
}
const WEAK := 2.5 ## times the damage on a weak spot
const CONE := 20.0 ## degrees off the bow within which the gun can be aimed
const BEAM := 12.0 ## metres around the beam that nothing survives
const RANGE := 4200.0
const FIRST_SHOT := 3.0 ## seconds before it is ready the first time: on the way in, everyone should meet it
const TILT := 32.0 ## degrees the carrier can look up or down
const STAGES: Array[float] = [0.66, 0.33] ## shares of the hull at which something comes off
const DRIFT := 14.0 ## seconds a lost section burns before it is gone
const FINALE := 9.0

enum Rail { COOLING, CHARGING, LOCKED }

var carrier: Carrier
var shield_up := true
var rail := Rail.COOLING
var rail_left := 0.0 ## seconds until it is ready, takes hold, or fires
var rail_target := -1
var rail_aim := Vector3.BACK ## where it points, in the world
var _bay := 0
var _prey := -1 ## whom the carrier turns to
var _prey_left := 0.0
var _side_damage := [0.0, 0.0]


func _init(world: Arena, everyone: Array[Fighter], players: Array[int], level_id: String, seed_value := 1) -> void:
	carrier = world.carrier
	super(world, everyone, players, LEVELS_OF[level_id], seed_value)


func _make_alien() -> Fighter:
	var alien := super()
	alien.skin = "hive"
	return alien


func _make_parts() -> Array[Fighter]:
	var out: Array[Fighter] = []
	for n in Carrier.GENERATORS.size():
		out.append(Part.new("SHIELD GENERATOR", Part.GENERATOR, level.generator * (0.6 + 0.4 * strength()), Carrier.GENERATORS[n], n))
	for n in Carrier.CORES.size():
		out.append(Part.new("WEAK SPOT", Part.CORE, 1000.0, Carrier.CORES[n], n, true))
	return out


func _open() -> void:
	carrier.reset()
	hull_full = level.hull * (0.2 + 0.8 * strength())
	hull = hull_full
	shield_up = true
	rail = Rail.COOLING
	rail_left = FIRST_SHOT
	rail_target = -1
	_prey = -1
	_prey_left = 0.0
	_side_damage = [0.0, 0.0]
	for i in range(first_part(), fighters.size()):
		fighters[i].reset(Transform3D(Basis.IDENTITY, Carrier.PLACE))
		if part(i).weak:
			fighters[i].hull = 0.0
		_carry(part(i), Arena.STEP)


## A part goes where the carrier takes it.
func _carry(one: Part, dt: float) -> void:
	one.ride(carrier.pose(arena.time), carrier.pose(arena.time - dt), dt)


func giant_place() -> Vector3:
	return Carrier.PLACE


func story(won: bool) -> String:
	var generators := generators_left()
	return "CARRIER DESTROYED" if won else "%d OF 6 GENERATORS LEFT" % generators if shield_up else "THE CARRIER HAD %d%% OF ITS HULL LEFT" % maxi(roundi(100.0 * hull / hull_full), 1)


func generators_left() -> int:
	var count := 0
	for n in Carrier.GENERATORS.size():
		count += int(fighters[first_part() + n].is_alive())
	return count


func is_inside(i: int) -> bool:
	return carrier.surrounds(fighters[i].flight.position, arena.time)


## How much of the carrier is broken, 0 to 3.
func stage() -> int:
	return 0 if shield_up else 3 if not (carrier.is_whole(Carrier.PORT) or carrier.is_whole(Carrier.STARBOARD)) else 1 if carrier.is_whole(Carrier.PORT) and carrier.is_whole(Carrier.STARBOARD) else 2


## The parts of the carrier only count for pilots who can hurt them.
func is_foe(i: int, other: int) -> bool:
	if not super(i, other):
		return false
	var f := fighters[other]
	if f.kind != Fighter.PART:
		return true
	if fighters[i].kind != Fighter.PILOT:
		return false
	return is_inside(i) if not (f as Part).weak else not shield_up


# One step ---------------------------------------------------------------------------------

func _step_giant(dt: float) -> void:
	_steer(dt)
	_step_rail(dt)


func _step_fighter(i: int, dt: float) -> void:
	if fighters[i].kind == Fighter.PART:
		_carry(part(i), dt)
		return
	super(i, dt)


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


func _launch_alien(i: int) -> void:
	var pose := carrier.pose(arena.time)
	_bay = (_bay + 1) % Carrier.BAYS.size()
	var way := (pose.basis * Carrier.BAY_WAYS[_bay]).normalized()
	_back(i, pose * Carrier.BAYS[_bay], Basis.looking_at(way, Vector3.UP).get_rotation_quaternion())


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
	if _shrugs_off(shot, who):
		return
	if target.kind != Fighter.PART:
		super(shot, who)
		return
	var damage: float = Blaster.ALL[shot.gun].damage
	fighters[shot.owner].hits += 1
	events.append({"type": "hit", "who": who, "at": shot.position, "shielded": false, "by": shot.owner, "from": shot.velocity.normalized(), "gun": shot.gun})
	if (target as Part).weak:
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
	for i in range(first_part() + Carrier.GENERATORS.size(), fighters.size()):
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
	for i in range(first_part() + Carrier.GENERATORS.size(), fighters.size()):
		if Carrier.CORE_ON[part(i).index] == index:
			fighters[i].hull = 0.0
	events.append({"type": "section", "index": index})


# For everyone who joined ----------------------------------------------------------------------------

func put_extra(b: StreamPeerBuffer) -> void:
	super(b)
	b.put_u8(int(shield_up) | rail << 1)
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
	super(b)
	var flags := b.get_u8()
	shield_up = flags & 1
	rail = clampi(flags >> 1, 0, 2) as Rail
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


func makes_sense(e: Dictionary) -> bool:
	match e.type:
		"generator": return e.get("who") is int and fighters[e.who].kind == Fighter.PART and e.get("by") is int and e.get("left") is int
		"section": return e.get("index") is int and e.index in range(carrier.sections.size())
		"rail_charge", "rail_lock": return e.get("who") is int
		"rail_fire": return e.get("from") is Vector3 and e.get("to") is Vector3 and e.from.is_finite() and e.to.is_finite()
		"wave": return super(e)
	return e.type in ["shield_down", "carrier_lost"]
