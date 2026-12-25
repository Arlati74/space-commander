class_name Hunt
extends Mission
## The mission against the Leviathan. Eight sores along its body have to burst while it swims
## through the asteroids, thrashes and sheds parasites. Now and then it picks a pilot, roars,
## and lunges: whoever ends up in its mouth is swallowed. Without its sores it can only gasp:
## its jaws hang open for a while, and pilots can fly in and shoot its heart. When they shut
## again, nobody should still be inside.

const LEVELS_OF := {
	"easy": {"name": "EASY", "blurb": "A sleepy beast with few parasites. More ships to spare.",
		"lives": 5, "swarm": 2.0, "grow": 0.3, "skills": ["cadet"], "late": ["cadet", "rookie"], "swim": 62.0, "stalk": 3.4, "lunge": 200.0, "rest": 13.0, "every": 17.0, "sore": 170.0, "heart": 900.0, "open": 46.0, "shut": 13.0},
	"normal": {"name": "NORMAL", "blurb": "It is hungry. Watch where its head is.",
		"lives": 5, "swarm": 3.0, "grow": 0.45, "skills": ["cadet", "rookie"], "late": ["rookie", "pilot"], "swim": 76.0, "stalk": 2.8, "lunge": 235.0, "rest": 9.0, "every": 12.0, "sore": 240.0, "heart": 1500.0, "open": 36.0, "shut": 15.0},
	"hard": {"name": "HARD", "blurb": "Fast, furious, and covered in things that bite.",
		"lives": 3, "swarm": 3.6, "grow": 0.65, "skills": ["rookie", "pilot"], "late": ["pilot", "ace"], "swim": 90.0, "stalk": 2.3, "lunge": 265.0, "rest": 7.0, "every": 9.0, "sore": 300.0, "heart": 1800.0, "open": 28.0, "shut": 16.0},
}
const LUNGE_SECONDS := 3.4
const AIMING := 0.6 ## of which it still follows its prey
const FIRST_LUNGE := 14.0
const WARNING := 8.0 ## seconds before its jaws shut
const SNAP := 0.9 ## and how long they take
const THROES := 9.0 ## seconds from the last sore to the open mouth
const FINALE := 11.0
const NEAREST := 180.0 ## metres: anyone closer than this to its mouth cannot be aimed at any more
const FARTHEST := 1500.0
const EDGE := 1650.0 ## it stays this close to the middle of the field

enum Mood { PROWL, STALK, LUNGE, THROES, GAPE, SHUT, DEAD }

var beast: Leviathan
var mood := Mood.PROWL
var mood_left := 0.0 ## seconds until it does something else
var prey := -1 ## whom it is after
var _goal := Vector3.ZERO ## where it swims to
var _goal_left := 0.0
var _look := 0 ## which part of it is looked at next for rocks in the way
var _heart_marks := 0


func _init(world: Arena, everyone: Array[Fighter], players: Array[int], level_id: String, seed_value := 1) -> void:
	beast = world.leviathan
	super(world, everyone, players, LEVELS_OF[level_id], seed_value)


func _make_alien() -> Fighter:
	var mite := Fighter.new("mite", ["spit"] as Array[String], 1, "PARASITE")
	mite.skin = "mite"
	return mite


func _make_parts() -> Array[Fighter]:
	var out: Array[Fighter] = []
	for n in Leviathan.SORES.size():
		var at := Leviathan.SORES[n]
		out.append(Part.new("SORE", Leviathan.SORE_SIZE, level.sore * (0.55 + 0.45 * strength()), Leviathan.on_skin(at.x, at.y, 9.0), n))
	out.append(Part.new("HEART", Leviathan.HEART_SIZE, level.heart * (0.3 + 0.7 * strength()), Vector3.ZERO, 0, true))
	return out


func _open() -> void:
	beast.reset()
	beast.restore(arena)
	mood = Mood.PROWL
	mood_left = FIRST_LUNGE
	prey = -1
	_goal_left = 0.0
	_heart_marks = 0
	hull_full = 0.0
	for i in range(first_part(), fighters.size()):
		fighters[i].reset(Transform3D.IDENTITY)
		_carry(part(i), Arena.STEP)
		hull_full += fighters[i].stats.hull
	hull = hull_full


func _carry(one: Part, dt: float) -> void:
	var d := Leviathan.HEART if one.weak else Leviathan.SORES[one.index].x
	one.ride(beast.frame(d, arena.time), beast.frame(d, arena.time - dt), dt)


func heart() -> Part:
	return fighters[-1] as Part


func sores_left() -> int:
	var count := 0
	for n in Leviathan.SORES.size():
		count += int(fighters[first_part() + n].is_alive())
	return count


func giant_place() -> Vector3:
	return beast.frame(700.0, arena.time).origin


## Is this pilot in its mouth, throat or chamber?
func is_inside(i: int) -> bool:
	return beast.swallows(fighters[i].flight.position, arena.time)


## Can a pilot live in there now?
func is_open() -> bool:
	return mood == Mood.GAPE or mood == Mood.DEAD


func story(won: bool) -> String:
	var left := sores_left()
	return "LEVIATHAN SLAIN" if won else "%d OF 8 SORES LEFT" % left if left > 0 else "ITS HEART HAD %d%% LEFT" % maxi(roundi(100.0 * heart().hull / heart().stats.hull), 1)


# Who is after whom ------------------------------------------------------------------------

## Its heart only counts for those who are inside.
func is_foe(i: int, other: int) -> bool:
	if not super(i, other):
		return false
	var f := fighters[other]
	if f.kind != Fighter.PART:
		return true
	if fighters[i].kind != Fighter.PILOT:
		return false
	return not (f as Part).weak or sores_left() == 0 and is_inside(i)


# The beast -----------------------------------------------------------------------------------

func _step_giant(dt: float) -> void:
	_change_mood(dt)
	_plan(dt)
	_eat()
	_crush_rocks()


func _change_mood(dt: float) -> void:
	mood_left -= dt
	var now := arena.time
	var hurt := 1.0 - sores_left() / 8.0
	match mood:
		Mood.PROWL:
			beast.swim_at(level.swim * (1.0 + 0.35 * hurt), 30.0, now)
			if mood_left <= 0.0:
				prey = _find_prey()
				if prey < 0:
					mood_left = 0.5
					return
				_be(Mood.STALK, level.stalk)
				beast.jaws.go(0.55, now, level.stalk)
				beast.swim_at(level.swim * 1.5, 40.0, now)
				events.append({"type": "hunt", "who": prey})
		Mood.STALK:
			if mood_left <= 0.0:
				_be(Mood.LUNGE, LUNGE_SECONDS)
				beast.jaws.go(1.0, now, 0.5)
				beast.inhaling = true
				beast.swim_at(level.lunge * (1.0 + 0.1 * hurt), 130.0, now)
				events.append({"type": "lunge", "who": prey})
		Mood.LUNGE:
			if mood_left <= 0.0:
				_bite()
		Mood.THROES:
			if mood_left <= 0.0:
				_drop_jaws()
		Mood.GAPE:
			if mood_left <= WARNING and mood_left + dt > WARNING:
				events.append({"type": "clamp"})
			if mood_left <= 0.0:
				_be(Mood.SHUT, level.shut)
				beast.jaws.go(0.0, now, SNAP)
				beast.calm.go(0.45, now, 3.0)
				beast.swim_at(level.swim * 0.55, 20.0, now)
				events.append({"type": "shut"})
				_send_wave(0)
		Mood.SHUT:
			if mood_left <= 0.0:
				_drop_jaws()


func _be(next: Mood, lasts: float) -> void:
	mood = next
	mood_left = lasts


## Its mouth snaps shut, with or without someone in it.
func _bite() -> void:
	beast.jaws.go(0.0, arena.time, 0.28)
	beast.inhaling = false
	beast.swim_at(level.swim, 45.0, arena.time)
	_be(Mood.PROWL, level.every * _luck.randf_range(0.8, 1.25) * (0.7 if sores_left() <= 4 else 1.0))
	prey = -1
	_goal_left = 0.0
	events.append({"type": "bite"})


func _drop_jaws() -> void:
	_be(Mood.GAPE, level.open)
	beast.jaws.go(1.0, arena.time, 2.2)
	beast.calm.go(1.0, arena.time, 4.0)
	beast.swim_at(4.0, 28.0, arena.time)
	events.append({"type": "gape"})


## Someone in front of it, neither too close nor too far.
func _find_prey() -> int:
	var mouth := beast.frame(0.0, arena.time)
	var best := -1
	var least := INF
	for i in pilots:
		if not fighters[i].is_alive() or fighters[i].guard > 0.0:
			continue
		var to := fighters[i].flight.position - mouth.origin
		var far := to.length()
		var off := rad_to_deg(to.angle_to(-mouth.basis.z))
		if far < NEAREST or far > FARTHEST or off > 100.0 or fighters[i].flight.position.distance_to(Carrier.HOME) < 650.0:
			continue
		var cost := off + far * 0.03 + _luck.randf() * 35.0
		if cost < least:
			least = cost
			best = i
	return best


# Where it swims ---------------------------------------------------------------------------------

func _plan(dt: float) -> void:
	_goal_left -= dt
	var ahead := beast.speed(arena.time) * 0.75 + 70.0
	while beast.planned() < beast.covered(arena.time) + ahead:
		var bend := _next_bend()
		beast.add_bend(bend)
		events.append({"type": "swim", "n": beast.bends.size(), "bend": bend})


func _next_bend() -> Vector2:
	var end := beast.trail_end()
	var last := beast.bends[-1]
	if mood == Mood.GAPE or mood == Mood.DEAD or mood == Mood.THROES and mood_left < THROES - 2.0:
		return last.move_toward(Vector2.ZERO, 0.0007) # out straight, so that its throat is too
	var chasing := (mood == Mood.STALK or mood == Mood.LUNGE) and prey >= 0 and fighters[prey].is_alive()
	if chasing and (mood == Mood.STALK or mood_left > LUNGE_SECONDS - AIMING):
		var ship := fighters[prey].flight
		var far := ship.position.distance_to(end)
		_goal = ship.position + ship.velocity * minf(far / level.lunge, 1.6) * 0.4
	elif chasing: # it has thrown itself at a place, and whoever has left it is safe
		if (_goal - end).dot(Leviathan._way(beast.trail_heading())) < 0.0:
			return last.move_toward(Vector2.ZERO, 0.0011)
	elif mood == Mood.THROES or mood == Mood.SHUT:
		_goal = Vector3(0, 0, -200)
	elif _goal_left <= 0.0 or end.distance_to(_goal) < 260.0:
		_goal_left = 14.0
		_goal = _pick_goal(end)
	# A few ways to go on: the best leads to the goal without running into anything
	var tightest := (0.0028 if chasing else 0.0009 if mood == Mood.SHUT else 0.0017)
	var best := last
	var least := INF
	for x: float in [-1.0, -0.5, 0.0, 0.5, 1.0]:
		for y: float in [-1.0, 0.0, 1.0]:
			var bend := last.move_toward(Vector2(x, y * 0.7) * tightest, 0.0018 if chasing else 0.0011)
			var cost := _judge(end, beast.trail_heading(), bend, chasing) + (x * x + y * y) * 0.02
			if cost < least:
				least = cost
				best = bend
	return best


## How bad it would be to go on like that.
func _judge(at: Vector3, heading: Vector2, bend: Vector2, chasing: bool) -> float:
	var cost := 0.0
	var trail_long := beast.planned()
	var closest := INF ## to the goal
	for n in 7:
		heading += bend * 75.0
		var from := at
		at += Leviathan._way(heading) * 75.0
		closest = minf(closest, Geometry3D.get_closest_point_to_segment(_goal, from, at).distance_to(_goal))
		if absf(heading.y) > Leviathan.STEEP:
			cost += (absf(heading.y) - Leviathan.STEEP) * 6.0
		var out := at.length()
		if out > EDGE:
			cost += (out - EDGE) / 90.0
		var home := at.distance_to(Carrier.HOME)
		if home < 800.0:
			cost += (800.0 - home) / 60.0
		if n % 2 == 1: # not through itself
			var far := trail_long - 700.0
			while far > trail_long - Leviathan.LENGTH - 300.0:
				var near := at.distance_to(beast._trail(far))
				if near < 330.0:
					cost += (330.0 - near) / 60.0
				far -= 130.0
	var to := _goal - at
	var off := to.normalized().angle_to(Leviathan._way(heading)) if to.length() > 60.0 else 0.0
	return cost + (closest / 70.0 if chasing else off)


## Somewhere in the field, most often close to a pilot, so that it doesn't swim off alone.
func _pick_goal(end: Vector3) -> Vector3:
	var best := Vector3.ZERO
	var most := -INF
	for n in 8:
		var spot := Vector3(_luck.randfn(), _luck.randfn() * 0.4, _luck.randfn()).normalized() * _luck.randf_range(300.0, 1450.0)
		var good := minf(end.distance_to(spot), 1200.0) * 0.5
		for i in pilots:
			if fighters[i].is_alive() and fighters[i].flight.position.distance_to(Carrier.HOME) > 600.0:
				good -= absf(fighters[i].flight.position.distance_to(spot) - 450.0) * 0.6
				break
		if good > most:
			most = good
			best = spot
	return best


## Whoever is in its mouth while it bites, or anywhere inside while it is shut, is gone.
func _eat() -> void:
	if is_open():
		return
	var deep := 165.0 if mood == Mood.LUNGE or mood == Mood.STALK else 215.0
	for i in pilots + slots:
		var f := fighters[i]
		if not f.is_alive() or f.guard > 0.0 or not beast.swallows(f.flight.position, arena.time, deep):
			continue
		if mood == Mood.SHUT and beast.gape(arena.time) > 0.25: # still time to slip out
			continue
		f.hull = 0.0
		_destroyed(i, -1)
		events[-1].eaten = true
		if i == prey and mood == Mood.LUNGE:
			_bite()


func _crush_rocks() -> void:
	_look = (_look + 1) % 12
	for d: float in [40.0, 200.0, 250.0 + _look * 210.0]:
		var here := beast.frame(d, arena.time)
		var at := here.origin - here.basis.z * maxf(Leviathan.NECK - d, 0.0) # the head goes straight on from the neck
		var wide := 80.0 if d < Leviathan.NECK else Leviathan.girth(d)
		for rock in arena.rocks:
			if rock.position.distance_to(at) < rock.radius + wide:
				var index := beast.boulders.find(rock)
				beast.crush(arena, index)
				events.append({"type": "crush", "index": index})
				break


# Parasites ----------------------------------------------------------------------------------------

func _launch_alien(i: int) -> void:
	var pore := Leviathan.PORES[_luck.randi() % Leviathan.PORES.size()]
	var here := beast.frame(pore.x, arena.time)
	var out := here.basis * Leviathan.on_skin(pore.x, pore.y, 20.0)
	var way := (out.normalized() - here.basis.z * 0.5).normalized()
	_back(i, here.origin + out, Basis.looking_at(way, here.basis.z).get_rotation_quaternion())


func _step_fighter(i: int, dt: float) -> void:
	if fighters[i].kind == Fighter.PART:
		_carry(part(i), dt)
		return
	super(i, dt)


# Damage -------------------------------------------------------------------------------------------

func _step_world(dt: float) -> void:
	if predicting < 0 and phase == Phase.ROUND_OVER: # it swims on
		_plan(dt)
	super(dt)


## A veil in its throat stops what comes from outside.
func _step_shots(dt: float) -> void:
	if sores_left() == 0:
		var kept: Array[Shot] = []
		var mouth := beast.frame(Leviathan.VEIL, arena.time).affine_inverse()
		for shot in shots:
			if fighters[shot.owner].team == 0:
				var a := mouth * shot.position
				var b := mouth * (shot.position + shot.velocity * minf(dt, shot.life))
				if a.z < 0.0 and b.z >= 0.0:
					var through := a.lerp(b, a.z / (a.z - b.z))
					if Vector2(through.x, through.y).length() < Leviathan.gullet(Leviathan.VEIL) and (mouth * fighters[shot.owner].flight.position).z < -150.0:
						events.append({"type": "veil", "at": shot.position, "by": shot.owner})
						continue
			kept.append(shot)
		shots = kept
	super(dt)


## Its hide is too thick for any gun.
func _hit_solid(shot: Shot) -> void:
	if shot.met is Leviathan.Limb:
		events.append({"type": "hide", "at": shot.position, "by": shot.owner})
	else:
		super(shot)


func _land(shot: Shot, who: int) -> void:
	if phase != Phase.FIGHT or _shrugs_off(shot, who):
		return
	var target := fighters[who]
	if target.kind != Fighter.PART:
		super(shot, who)
		return
	if (target as Part).weak and not is_foe(shot.owner, who):
		return
	var damage: float = minf(Blaster.ALL[shot.gun].damage, target.hull)
	var by := fighters[shot.owner]
	by.hits += 1
	by.damage_dealt += damage
	events.append({"type": "hit", "who": who, "at": shot.position, "shielded": false, "by": shot.owner, "from": shot.velocity.normalized(), "gun": shot.gun})
	target.take_damage(damage)
	hull = maxf(hull - damage, 0.0)
	if (target as Part).weak:
		_hurt_heart(shot.owner)
	elif not target.is_alive():
		_burst(who, shot.owner)


func _burst(who: int, by: int) -> void:
	var left := sores_left()
	events.append({"type": "burst", "who": who, "by": by, "left": left})
	_thrash()
	if left == 0:
		beast.inhaling = false
		beast.jaws.go(0.25, arena.time, 1.0)
		_be(Mood.THROES, THROES)
		prey = -1
		beast.swim_at(125.0, 40.0, arena.time)
		events.append({"type": "gasp"})
	elif left % 2 == 0:
		_send_wave(2 if left <= 4 else 1)


func _hurt_heart(by: int) -> void:
	if not heart().is_alive():
		_slay(by)
		return
	var marks := floori((1.0 - heart().hull / heart().stats.hull) * 4.0)
	if marks > _heart_marks: # more come to its help
		_heart_marks = marks
		_thrash()
		_send_wave(1)


func _thrash() -> void:
	beast.thrash(arena.time)
	events.append({"type": "thrash"})


func _slay(by: int) -> void:
	hull = 0.0
	mood = Mood.DEAD
	_doom = 0.6
	beast.jaws.go(1.0, arena.time, 0.8)
	beast.calm.go(0.7, arena.time, 6.0)
	beast.thrash(arena.time)
	beast.swim_at(0.0, 10.0, arena.time)
	events.append({"type": "slain", "by": by})
	_end(0, FINALE)


# For everyone who joined ----------------------------------------------------------------------------

func put_extra(b: StreamPeerBuffer) -> void:
	super(b)
	b.put_u8(mood | int(beast.inhaling) << 4)
	b.put_8(prey)
	for v: float in [mood_left, beast.pace, beast.pace_goal, beast.pace_gain, beast.pace_at, beast.gone, beast.thrash_at]:
		b.put_float(v)
	beast.jaws.put(b)
	beast.calm.put(b)


func get_extra(b: StreamPeerBuffer) -> void:
	super(b)
	var flags := b.get_u8()
	mood = clampi(flags & 15, 0, Mood.size() - 1) as Mood
	beast.inhaling = flags & 16
	prey = clampi(b.get_8(), -1, pilots - 1)
	mood_left = b.get_float()
	beast.pace = b.get_float()
	beast.pace_goal = b.get_float()
	beast.pace_gain = maxf(b.get_float(), 0.01)
	beast.pace_at = b.get_float()
	beast.gone = b.get_float()
	beast.thrash_at = b.get_float()
	beast.jaws.take(b)
	beast.calm.take(b)
	beast.forget()


## Some of the news changes the beast itself.
func hear(e: Dictionary) -> void:
	match e.type:
		"swim":
			if e.n == beast.bends.size() + 1:
				beast.add_bend(e.bend)
				beast.forget()
		"crush": beast.crush(arena, e.index)


func makes_sense(e: Dictionary) -> bool:
	match e.type:
		"swim": return e.get("n") is int and e.get("bend") is Vector2 and e.bend.is_finite() and e.bend.length() < 0.01
		"crush": return e.get("index") is int and e.index in range(beast.boulders.size())
		"hunt", "lunge": return e.get("who") is int
		"burst": return e.get("who") is int and fighters[e.who].kind == Fighter.PART and e.get("by") is int and e.get("left") is int
		"slain": return e.get("by") is int
		"wave": return super(e)
	return e.type in ["bite", "thrash", "gasp", "gape", "clamp", "shut"]
