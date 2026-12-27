class_name Breach
extends Mission
## Jupiter 2011. A dead ship, its last recording, and keys that are alive. First swarms of
## small ones, then a big one with a face, which can be tricked into ramming rocks, and last
## the giant key, which wants to open a lock as large as a city. It loses its teeth and then
## its face is open to every gun, but it won't break while it can still turn. So someone has
## to leave their ship and hold the lock shut by hand, and the keys get whoever does.

const LEVELS_OF := {
	"easy": {"name": "EASY", "blurb": "Fewer keys, and slower ones. More ships to spare.",
		"lives": 5, "swarm": 1.2, "grow": 0.15, "skills": ["cadet"], "late": ["cadet", "rookie"], "rest": 13.0, "keys": 34, "pours": 1.6, "pace": 135.0, "gnaw": 4.0,
		"key": 360.0, "tooth": 170.0, "face": 1500.0, "aim": 2.9, "hold": 0.9, "every": 6.5, "turn": 13.0},
	"normal": {"name": "NORMAL", "blurb": "Hundreds of them. Watch where the big ones point.",
		"lives": 5, "swarm": 1.7, "grow": 0.2, "skills": ["cadet", "rookie"], "late": ["rookie", "pilot"], "rest": 9.0, "keys": 48, "pours": 2.0, "pace": 152.0, "gnaw": 5.5,
		"key": 560.0, "tooth": 230.0, "face": 2200.0, "aim": 2.3, "hold": 0.75, "every": 4.6, "turn": 11.0},
	"hard": {"name": "HARD", "blurb": "Do not duplicate. They did.",
		"lives": 3, "swarm": 2.3, "grow": 0.3, "skills": ["rookie", "pilot"], "late": ["pilot", "ace"], "rest": 7.0, "keys": 64, "pours": 2.7, "pace": 168.0, "gnaw": 7.0,
		"key": 850.0, "tooth": 300.0, "face": 2900.0, "aim": 1.8, "hold": 0.6, "every": 3.2, "turn": 9.0},
}
const QUIET := 16.0 ## seconds before it begins. The recording starts at 07:29:44
const LEAD := 0.3 ## seconds between planning a leg and flying it, for the news to travel
const KEY_HULL := 5.0 ## of a small key
const GNAW_EVERY := 0.10
const RAMMED := 13.0 ## metres round the blade of the key that kill while it charges
const STABBED := 78.0 ## and round that of the giant
const JAMMED := 6.5 ## seconds that it is stuck in a rock
const JAM_HURT := 2.5 ## times the damage then
const STUCK_HURT := 2.0
const THROW := 0.20 ## share of its face to shoot off to throw it out of the lock
const LAST := 0.16 ## share at which it won't break any more
const NOTCHES := 3
const FEW := 5 ## keys that flee when the rest are broken
const RISES := 11.0 ## seconds
const CALL_AI := 14.0 ## seconds until a wingman goes, if no player did
const CALL_CREW := 50.0 ## and until the last of the 2011 crew does
const FLOAT := 3.2 ## seconds from the ship to the latch
const HOLDS := 14.0 ## and until the keys have got them
const FINALE := 13.0

enum Act { TAPE, SWARM, KEY, RISE, GIANT, SACRIFICE, DONE }
enum Mood { ROAM, AIM, STILL, CHARGE, JAM, SWEEP, DOCK, TURN, BACK, STUCK }

const CREW: Array[Color] = [Color(0.62, 0.85, 1.0), Color(1.0, 0.80, 0.42), Color(0.60, 1.0, 0.72), Color(0.92, 0.70, 1.0)]
const LINES := [ ## who, and what; the crew of the Persephone, on their last day
	["COMMANDER", "Persephone to anyone. We made orbit. It is beautiful out here."],
	["PILOT", "Commander? There is a key out there. Just floating."],
	["ENGINEER", "Who brings a key to Jupiter?"],
	["COMMANDER", "Nobody touch it."],
	["PILOT", "That is not one key."],
	["ENGINEER", "They have legs. Why do they have legs?"],
	["COMMS", "Something is knocking. From the inside."],
	["COMMANDER", "That one has a face."],
	["PILOT", "It is looking right at me."],
	["ENGINEER", "Is that it? Did we win?"],
	["COMMS", "Commander, the Red Spot just blinked."],
	["COMMANDER", "Oh no. That is the big one."],
	["ENGINEER", "The thing behind us is a lock. Shoot its teeth before it turns!"],
	["COMMS", "One notch. Two more and that door is open."],
	["COMMS", "The door is open. All of them are coming."],
	["PILOT", "Ha! Wrong key!"],
	["ENGINEER", "No teeth left. Now hit it in the face!"],
	["ENGINEER", "It will not break. Someone has to hold that lock shut. By hand."],
	["COMMANDER", "There is an airlock beside the keyhole. Whoever goes is not coming back."],
	["", "I'll go. Keep shooting."],
	["ENGINEER", "I am already outside. Don't argue."],
	["COMMANDER", "They held it. Do not waste it."],
	["COMMS", "Persephone to Earth. Never mention the keys."],
	["COMMS", "Second notch. Get it out of there!"],
]

var vault: Vault
var act := Act.TAPE
var mood := Mood.ROAM
var mood_left := 0.0
var prey := -1
var clunks := 0
var pours_left := 0
var keys_full := 1 ## in the act of the swarms
var volunteer := -1 ## the pilot who left their ship
var crewed := false ## or it was one of the old crew
var held_at := INF ## when they left it
var gone := false ## and they are no more
var _said := -1
var _wait_pour: Array[float] = [INF, INF, INF, INF]
var _gnawed: Array[float] = []
var _bait := -1 ## the rock it is about to run into
var _from_face := 0.0 ## damage since it went into the lock
var _swept := 0
var _halved := false
var _act_time := 0.0
var _alone := false ## nobody is left to finish it: the lock does


func _init(world: Arena, everyone: Array[Fighter], players: Array[int], level_id: String, seed_value := 1) -> void:
	vault = world.vault
	_gnawed.resize(everyone.size())
	super(world, everyone, players, LEVELS_OF[level_id], seed_value)


## Fewer than elsewhere, since the swarms are there too.
func _places() -> int:
	return clampi(4 + pilots, 5, 8)


func _make_alien() -> Fighter:
	var key := Fighter.new("keyling", ["shard"] as Array[String], 1, "KEY")
	key.skin = "keyling"
	return key


## The swarms, the face of the key, the teeth of the giant, and its face.
func _make_parts() -> Array[Fighter]:
	var out: Array[Fighter] = []
	var share := 0.5 + 0.5 * strength()
	for n in Vault.SHOALS:
		out.append(Part.new("SWARM", 7.0, float(level.keys), Vector3.ZERO, n))
	out.append(_flat("THE KEY", vault.key, level.key * share))
	for n in KeyBody.TEETH.size():
		out.append(Part.new("TOOTH", 66.0, level.tooth * share, vault.giant.tooth_place(n), n))
	out.append(_flat("GIANT KEY", vault.giant, level.face * share))
	for p in out:
		p.stats.shape.fill = [] as Array[Vector4] # the metal behind it is what a ship runs into
	return out


## A face on both sides of a bow.
func _flat(called: String, body: KeyBody, strong: float) -> Part:
	var wide := body.round_bow * 0.80
	var out := Part.new(called, wide, strong, body.bow, 0, true)
	var deep := KeyBody.THICK * body.size * (1.35 if body.size < 1.0 else 1.0) + wide * 0.30
	out.stats.shape.parts = [Piece.drum(Vector3(-deep, 0, 0), Vector3(deep, 0, 0), wide, wide, 12)] as Array[Piece]
	out.stats.shape.reach = Vector2(wide, deep).length()
	out.stats.collision_radius = wide
	return out


# Which part is which --------------------------------------------------------------------------

func swarm_part(n: int) -> Part:
	return part(first_part() + n)


func key_face() -> Part:
	return part(first_part() + Vault.SHOALS)


func tooth(n: int) -> Part:
	return part(first_part() + Vault.SHOALS + 1 + n)


func giant_face() -> Part:
	return fighters[-1] as Part


func teeth_left() -> int:
	var count := 0
	for n in KeyBody.TEETH.size():
		count += int(tooth(n).is_alive())
	return count


func keys_left() -> int:
	var count := 0
	for s in vault.shoals:
		count += s.left()
	return count + pours_left * int(level.keys) if act == Act.SWARM else count


## Which of the two big ones is about, or null.
func body() -> KeyBody:
	return vault.key if act == Act.KEY else vault.giant if act >= Act.RISE else null


## Can its face be hurt now?
func bare() -> bool:
	match act:
		Act.KEY: return true
		Act.GIANT: return teeth_left() == 0 or mood == Mood.TURN
		Act.SACRIFICE: return is_held()
	return false


## Has someone taken hold of the latch?
func is_held() -> bool:
	return arena.time >= held_at + FLOAT


func music() -> String:
	return "dread" if act == Act.TAPE or act == Act.RISE and mood_left > 3.0 or act == Act.DONE else "vault"


func giant_place() -> Vector3:
	if act == Act.DONE:
		return Vault.DOCKED + vault.giant.bow
	if act == Act.KEY and vault.key.here:
		return vault.key.pose(arena.time) * vault.key.bow
	if act >= Act.RISE and vault.giant.here:
		return vault.giant.pose(arena.time) * vault.giant.bow
	return Vault.WRECK


func story(won: bool) -> String:
	if won:
		if volunteer >= 0:
			return "%s STAYED BEHIND" % (fighters[volunteer].title.to_upper() if fighters[volunteer].title else "YOU")
		return "THE ENGINEER STAYED BEHIND"
	match act:
		Act.TAPE, Act.SWARM: return "%d KEYS WERE LEFT" % keys_left()
		Act.KEY: return "THE KEY HAD %d%% LEFT" % maxi(roundi(100.0 * key_face().hull / key_face().stats.hull), 1)
	return "THE GIANT KEY HAD %d%% LEFT" % maxi(roundi(100.0 * giant_face().hull / giant_face().stats.hull), 1)


# The beginning --------------------------------------------------------------------------------

func _open() -> void:
	vault.reset(arena)
	act = Act.TAPE
	mood = Mood.ROAM
	mood_left = QUIET
	prey = -1
	clunks = 0
	volunteer = -1
	crewed = false
	held_at = INF
	gone = false
	_alone = false
	_said = -1
	_bait = -1
	_halved = false
	_swept = 0
	_act_time = 0.0
	_wait_pour.fill(INF)
	_gnawed.fill(0.0)
	pours_left = roundi(level.pours * (0.55 + 0.45 * strength()))
	keys_full = pours_left * int(level.keys)
	for i in range(first_part(), fighters.size()):
		fighters[i].reset(Transform3D.IDENTITY)
		fighters[i].hull = 0.0
	hull = 0.0
	hull_full = 1.0


# Who is after whom -----------------------------------------------------------------------------

func is_foe(i: int, other: int) -> bool:
	if not super(i, other):
		return false
	var f := fighters[other]
	if f.kind != Fighter.PART:
		return true
	if fighters[i].kind != Fighter.PILOT:
		return false
	if (f as Part).weak:
		return bare() and (f == key_face()) == (act == Act.KEY)
	return other < first_part() + Vault.SHOALS or act == Act.GIANT and mood != Mood.TURN


## What a gun takes hold of: a face or a tooth in front of one's nose comes before a swarm.
func pick_target(i: int, skip := -1) -> int:
	if fighters[i].kind != Fighter.PILOT:
		return super(i, skip)
	var me := fighters[i].flight
	var best := -1
	var least := INF
	for n in fighters.size():
		if n == skip or not is_foe(i, n):
			continue
		var to := fighters[n].flight.position - me.position
		var big := fighters[n].kind == Fighter.PART and n >= first_part() + Vault.SHOALS
		var cost := rad_to_deg(to.angle_to(me.forward())) + to.length() / 25.0 - (25.0 if big else 0.0)
		if cost < least:
			least = cost
			best = n
	return best


# The story on the host -------------------------------------------------------------------------

func _say(line: int) -> void:
	events.append({"type": "tape", "line": line})


## Lines that come at their time in an act.
func _tell(times: Array) -> void:
	for n in times.size():
		if n > _said and _act_time >= times[n][0]:
			_said = n
			_say(times[n][1])


func _enter(next: Act) -> void:
	act = next
	_act_time = 0.0
	_said = -1
	events.append({"type": "act", "act": act, "at": arena.time})


func _step_giant(dt: float) -> void:
	_act_time += dt
	mood_left -= dt
	match act:
		Act.TAPE:
			_tell([[1.2, 0], [5.6, 1], [9.4, 2], [12.4, 3]])
			if mood_left <= 0.0:
				_enter(Act.SWARM)
				_say(4)
				_wave_left = 9.0
				for n in clampi(roundi(1.0 + strength()), 2, Vault.SHOALS):
					_wait_pour[n] = n * 1.6
		Act.SWARM:
			_tell([[13.0, 5]])
			if pours_left <= 0 and _wait_pour.min() == INF and keys_left() <= FEW:
				for n in Vault.SHOALS: # nobody has to chase the last ones
					_scatter(n)
				_enter(Act.KEY)
				_say(6)
				mood_left = 5.0
				mood = Mood.STILL
				_queue = 0
		Act.KEY:
			_step_key()
		Act.RISE:
			_step_rise()
		Act.GIANT, Act.SACRIFICE:
			_step_lock()
	_fly_shoals(dt)
	_gnaw(dt)
	if act >= Act.KEY and act < Act.DONE:
		_crush_rocks()


# The key -----------------------------------------------------------------------------------------

func _fly(b: KeyBody, seconds: float, place: Vector3, velocity: Vector3, turned: Quaternion, spin := 0.0, start := LEAD) -> void:
	var leg := b.course.plan(arena.time + start, seconds, place, velocity, turned, spin)
	b.fly(leg)
	events.append({"type": "course", "body": 0 if b == vault.key else 1, "leg": leg.pack()})


func _be(next: Mood, lasts: float) -> void:
	mood = next
	mood_left = lasts
	events.append({"type": "mood", "mood": next, "prey": prey})


func _step_key() -> void:
	var b := vault.key
	if not b.here:
		if mood_left > 0.0:
			return
		# Out of the wreck it comes
		vault.break_up(arena.time)
		events.append({"type": "burst_out", "at": arena.time})
		var first := Course.Leg.new()
		first.t0 = arena.time
		first.t1 = arena.time + 2.6
		first.p0 = Vault.WRECK + Vector3(0, -10, -60)
		first.p1 = Vault.WRECK + Vector3(0, 90, 330)
		first.v0 = Vector3(0, 10, 60)
		first.v1 = Vector3(0, 30, 110)
		first.q0 = Basis.looking_at(Vector3(0, 0.1, 1)).get_rotation_quaternion()
		first.q1 = Basis.looking_at(Vector3(0.4, 0.1, 1)).get_rotation_quaternion()
		first.spin0 = 3.0
		first.spin1 = 0.0
		first = Course.unpack(first.pack())
		b.fly(first)
		events.append({"type": "course", "body": 0, "leg": first.pack()})
		key_face().hull = key_face().stats.hull
		hull_full = key_face().hull
		hull = hull_full
		_say(7)
		_be(Mood.ROAM, 5.0)
		_pour_soon(0, 3.0)
		return
	match mood:
		Mood.ROAM:
			if mood_left <= 0.0:
				prey = _find_prey(b, 1500.0)
				if prey < 0:
					_roam(b)
					mood_left = 1.0
					return
				var lasts: float = level.aim * (0.8 if _halved else 1.0)
				var way := _toward_prey(b, 0.3)
				_fly(b, lasts * 0.62, b.course.on(arena.time).place(arena.time + LEAD) + b.course.on(arena.time).velocity(arena.time) * 0.4, Vector3.ZERO, way)
				_be(Mood.AIM, lasts)
				_swept = 0
			elif arena.time > b.course.ends() - LEAD - 0.1:
				_roam(b)
		Mood.AIM:
			if _swept == 0 and mood_left < level.aim * 0.34: # a last look at where they are
				_swept = 1
				_fly(b, maxf(mood_left - LEAD + 0.05, 0.2), b.course.legs[-1].p1, Vector3.ZERO, _toward_prey(b, 0.35))
			if mood_left <= 0.0:
				_be(Mood.STILL, level.hold)
		Mood.STILL:
			if mood_left <= LEAD:
				_charge(b)
		Mood.CHARGE:
			_run_through(b, RAMMED)
			if mood_left <= 0.0:
				if _bait >= 0:
					events.append({"type": "jam", "index": _bait})
					_be(Mood.JAM, JAMMED * (0.75 if _halved else 1.0))
				else:
					_be(Mood.ROAM, level.every * _luck.randf_range(0.8, 1.2) * (0.6 if _halved else 1.0))
		Mood.JAM:
			if mood_left <= 0.0:
				_crush(_bait)
				_bait = -1
				_be(Mood.ROAM, level.every * (0.5 if _halved else 0.8))


## Straight ahead, until a rock stops it.
func _charge(b: KeyBody) -> void:
	var from := b.course.pose(arena.time + LEAD)
	var way := -from.basis.z
	var tip := KeyBody.TIP * b.size
	var far := 760.0
	_bait = -1
	for n in vault.boulders.size():
		var rock := vault.boulders[n]
		if rock.radius < 30.0 or not rock in arena.rocks:
			continue
		var to := rock.position - from.origin
		var along := to.dot(way)
		var aside := (to - way * along).length()
		if along > 0.0 and aside < rock.radius + 14.0: # it even turns a little to get there
			var stops := along - sqrt(maxf(rock.radius * rock.radius - aside * aside, 0.0)) - tip + 34.0
			if stops > 0.0 and stops < far:
				far = stops
				_bait = n
	var fast := 2.3 if _bait < 0 else clampf(far / 320.0, 0.35, 2.3)
	var turned := b.course.on(arena.time + LEAD).turn(arena.time + LEAD)
	var goal := from.origin + way * far
	if _bait >= 0:
		var rock := vault.boulders[_bait]
		var off := (rock.position - goal).slide(way)
		if off.length() > rock.radius * 0.6:
			goal += off.normalized() * (off.length() - rock.radius * 0.6)
			turned = Course.toward(turned, goal + way * tip - from.origin)
	_fly(b, fast, goal, way * (70.0 if _bait < 0 else 0.0), turned)
	_be(Mood.CHARGE, fast + LEAD)


## Towards where its prey will be.
func _toward_prey(b: KeyBody, ahead: float) -> Quaternion:
	var ship := fighters[prey].flight
	var t := arena.time + LEAD
	var leg := b.course.on(t)
	return Course.toward(leg.turn(t), ship.position + ship.velocity * ahead - leg.place(t))


func _roam(b: KeyBody) -> void:
	var t := arena.time + LEAD
	var at := b.course.on(t).place(t)
	var near := Vault.WRECK
	var who := _find_prey(b, 9000.0)
	if who >= 0:
		near = fighters[who].flight.position
	var goal := near
	for n in 6:
		goal = near + Vector3(_luck.randfn(), _luck.randfn() * 0.5, _luck.randfn()).normalized() * _luck.randf_range(300.0, 460.0)
		if goal.distance_to(Carrier.HOME) > 850.0 and goal.length() < 1900.0 and arena.solids.ray(at, (goal - at).normalized(), at.distance_to(goal), 50.0) >= at.distance_to(goal) - 1.0:
			break
	var way := goal - at
	var speed := 215.0 if _halved else 170.0
	way = way.limit_length(speed * 2.6)
	var lasts := maxf(way.length() / speed, 1.1)
	_fly(b, lasts, at + way, way.normalized() * speed * 0.7, Course.toward(b.course.on(t).turn(t), way), _luck.randf_range(-1.2, 1.2))


## Someone it can point at: not at home, not just launched.
func _find_prey(b: KeyBody, farthest: float) -> int:
	var here := b.course.pose(arena.time)
	var best := -1
	var least := INF
	for i in pilots:
		var f := fighters[i]
		if not f.is_alive() or f.guard > 0.0 or f.flight.position.distance_to(Carrier.HOME) < 520.0:
			continue
		var to := f.flight.position - here.origin
		if to.length() > farthest:
			continue
		var cost := rad_to_deg(to.angle_to(-here.basis.z)) * (0.5 if b == vault.key else 1.3) + to.length() * 0.03 + _luck.randf() * 60.0 + (30.0 if i == prey else 0.0)
		if cost < least:
			least = cost
			best = i
	return best


## Whoever is where its blade goes through is gone.
func _run_through(b: KeyBody, wide: float) -> void:
	var now := b.pose(arena.time)
	var tip := now * b.tip()
	var end := now * b.shaft_end()
	for i in pilots + slots:
		var f := fighters[i]
		if f.is_alive() and f.guard <= 0.0 and Geometry3D.get_closest_point_to_segment(f.flight.position, tip, end).distance_to(f.flight.position) < wide:
			f.hull = 0.0
			_destroyed(i, -1)
			events[-1].keyed = true


func _crush(index: int) -> void:
	vault.crush(arena, index)
	events.append({"type": "crush", "index": index})


func _crush_rocks() -> void:
	var b := body()
	if b == null or not b.here or mood == Mood.JAM or act == Act.KEY and mood == Mood.CHARGE:
		return
	var now := b.pose(arena.time)
	var tip := now * b.tip()
	var end := now * b.shaft_end()
	var head := now * b.bow
	var thick := 70.0 * b.size
	for rock in arena.rocks:
		var near := Geometry3D.get_closest_point_to_segment(rock.position, tip, end).distance_to(rock.position) < rock.radius + thick
		if near or head.distance_to(rock.position) < rock.radius + b.round_bow * 0.9:
			_crush(vault.boulders.find(rock))
			return


# The giant ---------------------------------------------------------------------------------------

func _step_rise() -> void:
	_tell([[1.5, 9], [6.0, 10]])
	var b := vault.giant
	if b.here:
		if mood_left <= 0.0:
			for n in KeyBody.TEETH.size():
				tooth(n).hull = tooth(n).stats.hull
			giant_face().hull = giant_face().stats.hull
			hull_full = giant_face().hull
			hull = hull_full
			_enter(Act.GIANT)
			_be(Mood.ROAM, 1.5)
			_pour_soon(0, 1.0)
			_pour_soon(1, 6.0)
			_wave_left = 8.0
	elif mood_left <= RISES:
		# Out of the Red Spot, tip first, and up between the pilots and the lock
		var first := Course.Leg.new()
		first.t0 = arena.time
		first.t1 = arena.time + RISES
		first.p0 = Vault.SPOT * 1.12
		first.p1 = Vector3(520, 260, -420)
		first.v0 = -Vault.SPOT.normalized() * 700.0
		first.v1 = Vector3(20, 60, 40)
		first.q0 = Basis.looking_at(-Vault.SPOT.normalized()).get_rotation_quaternion()
		first.q1 = Basis.looking_at(Vector3(-0.72, 0.12, 0.45)).get_rotation_quaternion()
		first.spin0 = 0.9
		first.spin1 = 0.0
		first = Course.unpack(first.pack())
		b.fly(first)
		events.append({"type": "course", "body": 1, "leg": first.pack()})
		events.append({"type": "rises"})
		_say(11)


func _step_lock() -> void:
	var b := vault.giant
	if act == Act.SACRIFICE:
		_step_sacrifice(b)
		return
	_tell([[5.0, 12]])
	var toothless := teeth_left() == 0
	var hurry := 0.8 if toothless else 1.0
	match mood:
		Mood.ROAM:
			if mood_left <= 0.0:
				if not toothless and _swept >= 2:
					_swept = 0
					_go_to_lock(b)
					return
				prey = _find_prey(b, 6000.0)
				if prey < 0:
					_circle(b)
					mood_left = 2.0
					return
				_swept += 1
				_take_aim(b, hurry)
			elif arena.time > b.course.ends() - LEAD - 0.1:
				_circle(b)
		Mood.AIM:
			if mood_left <= 0.0:
				_be(Mood.STILL, level.hold * 1.35)
		Mood.STILL:
			if mood_left <= LEAD:
				if _swept % 3 == 2:
					_sweep(b)
				else:
					var from := b.course.pose(arena.time + LEAD)
					_fly(b, 2.3, from.origin - from.basis.z * 880.0, -from.basis.z * 30.0, b.course.on(arena.time + LEAD).turn(arena.time + LEAD))
					_be(Mood.CHARGE, 2.3 + LEAD)
		Mood.CHARGE:
			_run_through(b, STABBED)
			if mood_left <= 0.0:
				_be(Mood.ROAM, level.every * (1.6 if toothless else 1.0) * _luck.randf_range(0.8, 1.2))
		Mood.SWEEP:
			if mood_left <= 0.0:
				_be(Mood.ROAM, level.every * (1.6 if toothless else 1.0))
		Mood.DOCK:
			if mood_left <= 0.0:
				_from_face = 0.0
				# It turns by a quarter and stops there
				var leg := b.course.plan(arena.time + 0.1, level.turn, Vault.DOCKED, Vector3.ZERO, Quaternion.IDENTITY)
				leg.spin0 = PI * 0.5 / level.turn
				leg.spin1 = leg.spin0
				leg.roll0 = 0.0
				b.fly(Course.unpack(leg.pack()))
				events.append({"type": "course", "body": 1, "leg": leg.pack()})
				_be(Mood.TURN, level.turn + 0.1)
		Mood.TURN:
			if mood_left <= 0.0:
				clunks += 1
				events.append({"type": "clunk", "index": clunks})
				_say(13 if clunks == 1 else 23 if clunks == 2 else 14)
				_leave_lock(b)
				_pour_soon(clunks % Vault.SHOALS, 1.0)
				_send_wave(1)
		Mood.BACK:
			if mood_left <= 0.0:
				_be(Mood.ROAM, 1.0)


## Slowly round, never far from the pilots, with its tip somewhere toward them.
func _circle(b: KeyBody) -> void:
	var t := arena.time + LEAD
	var leg := b.course.on(t)
	var at := leg.place(t)
	var middle := Vector3(0, 60, 250)
	var out := (at - middle) * Vector3(1, 0, 1)
	out = out.normalized() if out.length() > 1.0 else Vector3.RIGHT
	var goal := middle + out.rotated(Vector3.UP, 0.42) * 760.0 + Vector3.UP * _luck.randf_range(-160.0, 330.0)
	var way := (goal - at).limit_length(330.0) # slow enough to keep up with
	var who := _find_prey(b, 9000.0)
	var look := (fighters[who].flight.position if who >= 0 else middle) - goal
	_fly(b, 4.2, at + way, way / 4.2 * 0.6, _limited(leg.turn(t), look, 0.5), 0.0)


## Turns toward `look`, but by no more than this.
func _limited(from: Quaternion, look: Vector3, most: float) -> Quaternion:
	var goal := Course.toward(from, look)
	var angle := from.angle_to(goal)
	return goal if angle <= most else from.slerp(goal, most / angle).normalized()


## Points at someone from as far off as it takes for its tip to have a way to go.
func _take_aim(b: KeyBody, hurry: float) -> void:
	var t := arena.time + LEAD
	var leg := b.course.on(t)
	var at := leg.place(t)
	var ship := fighters[prey].flight
	var place := ship.position + ship.velocity * 0.9
	var out := (at - place)
	out = out.normalized() if out.length() > 1.0 else Vector3.FORWARD
	out.y = clampf(out.y, -0.45, 0.45)
	var goal := place + out.normalized() * (KeyBody.TIP + 520.0)
	goal = at + (goal - at).limit_length(380.0)
	var turned := Course.toward(leg.turn(t), place - goal)
	var lasts := maxf(level.aim * hurry, leg.turn(t).angle_to(turned) * 4.2)
	_fly(b, lasts, goal, Vector3.ZERO, turned)
	_be(Mood.AIM, lasts + LEAD)


## A stroke from the side instead of a stab.
func _sweep(b: KeyBody) -> void:
	var t := arena.time + LEAD
	var from := b.course.on(t).turn(t)
	var ship := fighters[prey].flight if prey >= 0 else null
	var way := from * Vector3.FORWARD
	var side := signf((ship.position - b.course.on(t).place(t)).dot(from * Vector3.RIGHT)) if ship else 1.0
	var goal := Course.toward(from, way.rotated(Vector3.UP, -(side if side else 1.0) * 1.35))
	_fly(b, 5.2, b.course.on(t).place(t) + way * 380.0, Vector3.ZERO, goal)
	_be(Mood.SWEEP, 5.2 + LEAD)


## Into the keyhole, all in one go: first to the door, then in.
func _go_to_lock(b: KeyBody) -> void:
	var t := arena.time + LEAD
	var leg := b.course.on(t)
	var turned := Quaternion.IDENTITY
	var lasts := maxf(maxf(leg.place(t).distance_to(Vault.DOOR) * 1.5 / 330.0, leg.turn(t).angle_to(turned) * 2.6), 3.0)
	var one := b.course.plan(t, lasts, Vault.DOOR, Vector3.ZERO, turned)
	one.roll0 = wrapf(one.roll0, -PI, PI)
	one.spin0 = 0.0
	one.spin1 = -2.0 * one.roll0 / lasts # upright again when it gets there
	_send_leg(b, one)
	var two := b.course.plan(t + lasts, 4.4, Vault.DOCKED, Vector3.ZERO, turned)
	two.roll0 = 0.0
	two.spin0 = 0.0
	_send_leg(b, two)
	prey = -1
	events.append({"type": "dock", "seconds": lasts + 4.4})
	_be(Mood.DOCK, lasts + 4.4 + LEAD)


func _send_leg(b: KeyBody, leg: Course.Leg) -> void:
	b.fly(Course.unpack(leg.pack()))
	events.append({"type": "course", "body": 1, "leg": leg.pack()})


## Turns back and pulls out.
func _leave_lock(b: KeyBody) -> void:
	var t := arena.time + 0.15
	var one := b.course.plan(t, 1.5, Vault.DOCKED, Vector3.ZERO, Quaternion.IDENTITY)
	one.spin0 = 0.0
	one.spin1 = -2.0 * one.roll0 / 1.5
	_send_leg(b, one)
	var two := b.course.plan(t + 1.5, 4.2, Vault.DOOR, Vector3(0, 40, 60), Quaternion.IDENTITY)
	two.roll0 = 0.0
	two.spin0 = 0.0
	_send_leg(b, two)
	_be(Mood.BACK, 5.8)


# The sacrifice ---------------------------------------------------------------------------------------

## Its face is all but gone, and still it does not break.
func _refuse() -> void:
	_enter(Act.SACRIFICE)
	_say(17)
	prey = -1
	if mood == Mood.TURN: # it is in there already
		_be(Mood.STUCK, INF)
		_creep(vault.giant, 0.1)
	else:
		_go_to_lock(vault.giant)


## Turning and turning, as long as nobody stops it.
func _creep(b: KeyBody, start: float) -> void:
	var leg := b.course.plan(arena.time + start, 600.0, Vault.DOCKED, Vector3.ZERO, Quaternion.IDENTITY)
	leg.spin0 = 0.0
	leg.spin1 = (PI * 0.5 - leg.roll0) / 300.0
	_send_leg(b, leg)


func _step_sacrifice(b: KeyBody) -> void:
	_tell([[4.6, 18]])
	if mood == Mood.DOCK and mood_left <= 0.0:
		_be(Mood.STUCK, INF)
		_creep(b, 0.1)
	if held_at == INF:
		if mood != Mood.STUCK and mood_left > FLOAT: # not before it is all but in there
			return
		var ready := false ## is there a wingman who could go?
		for i in pilots:
			var f := fighters[i]
			if not f.is_alive() or not f.flight.position.distance_to(Vault.AIRLOCK) < Vault.AIRLOCK_WIDE:
				ready = ready or not i in humans and f.is_alive()
				continue
			if i in humans or _act_time > CALL_AI:
				_step_out(i)
				return
		if mood == Mood.STUCK and _act_time > (CALL_CREW if humans.size() > 1 or pilots > humans.size() else CALL_CREW * 0.7):
			crewed = true
			_step_out(-1)
		return
	if not gone and arena.time >= held_at + HOLDS:
		gone = true
		events.append({"type": "gone", "pilot": volunteer})
		_say(21)
		lives += maxi(humans.size() - (1 if volunteer in humans else 0), 1) # nobody will waste it
		for n in vault.shoals.size():
			if n > clampi(roundi(strength()), 1, 3):
				_scatter(n)
	if gone and _nobody_left():
		_alone = true
	if _alone and arena.time > held_at + HOLDS + 3.5:
		_break_it(volunteer)


## Someone gets out of their ship.
func _step_out(who: int) -> void:
	volunteer = who
	held_at = arena.time
	events.append({"type": "leave", "pilot": who, "at": held_at})
	_say(19 if who >= 0 else 20)
	if who >= 0:
		fighters[who].hull = 0.0
		_wait[who] = INF
	for n in Vault.SHOALS: # every key there is turns round
		var s := vault.shoals[n]
		if s.left() < 24:
			_wait_pour[n] = 0.6 + n * 0.5
		s.prey = -2
		s.turn_for = 0.0


## Is there no pilot who can still finish it?
func _nobody_left() -> bool:
	for i in pilots:
		if i != volunteer and not fighters[i].gone and (fighters[i].is_alive() or _wait[i] < INF):
			return false
	return true


func _check_lost() -> void:
	if held_at < INF and volunteer >= 0:
		return # it is as good as won: see `_alone`
	if held_at < INF and not gone:
		return
	super()


func _break_it(by: int) -> void:
	hull = 0.0
	giant_face().hull = 0.0
	act = Act.DONE
	vault.giant.here = false
	vault.giant.forget()
	_doom = 0.8
	_wait_pour.fill(INF)
	events.append({"type": "broken", "by": by})
	_say(22)
	_end(0, FINALE)


# The swarms -------------------------------------------------------------------------------------------

func _pour_soon(n: int, seconds: float) -> void:
	if vault.shoals[n].whole == 0:
		_wait_pour[n] = seconds


func _fly_shoals(dt: float) -> void:
	for n in Vault.SHOALS:
		var s := vault.shoals[n]
		_wait_pour[n] -= dt
		if _wait_pour[n] <= 0.0:
			_wait_pour[n] = INF
			if act == Act.SWARM:
				pours_left -= 1
			_pour(n)
		elif s.whole != 0:
			s.turn_for -= dt
			if s.turn_for <= 0.0:
				_lead_shoal(n)


## Out of the wreck, or out of the keyhole once the giant is there.
func _pour(n: int) -> void:
	var s := vault.shoals[n]
	var from := Vault.WRECK + Vector3(0, -20, 0) if act <= Act.KEY else Vault.LOCK + Vector3(0, 60, -40)
	var way := Vector3(_luck.randf_range(-1, 1), _luck.randf_range(-0.5, 0.9), 1.1).normalized() if act <= Act.KEY else Vector3(_luck.randf_range(-0.5, 0.5), _luck.randf_range(-0.4, 0.4), 1.0).normalized()
	if act == Act.SWARM and n % 2 == 1:
		way.z = -way.z * 0.4
	var first := Course.Leg.new()
	first.t0 = arena.time + 0.12
	first.t1 = first.t0 + 1.7
	first.p0 = from
	first.v0 = way * level.pace * 0.6
	first.p1 = from + way * 240.0
	first.v1 = way * level.pace
	first.q0 = Basis.looking_at(way).get_rotation_quaternion()
	first.q1 = first.q0
	first = Course.unpack(first.pack())
	s.pour(level.keys, first)
	s.turn_for = 1.5
	s.prey = -2 if held_at < INF and not gone else -1
	var p := swarm_part(n)
	p.hull = s.count
	events.append({"type": "pour", "shoal": n, "count": s.count, "leg": first.pack()})


func _scatter(n: int) -> void:
	_wait_pour[n] = INF
	if vault.shoals[n].whole != 0:
		_snap(n, vault.shoals[n].whole, -1)


## Past a pilot, on for a while, and round again. All go for whoever holds the lock.
func _lead_shoal(n: int) -> void:
	var s := vault.shoals[n]
	var t := arena.time + LEAD * 0.6
	var leg := s.course.on(t)
	var at := leg.place(t)
	var speed: float = level.pace
	var goal: Vector3
	if held_at < INF and not gone:
		var late := arena.time > held_at + HOLDS - 5.0
		goal = Vault.LATCH + Vector3(_luck.randfn(), _luck.randfn(), absf(_luck.randfn()) + 0.6).normalized() * (30.0 if late else _luck.randf_range(110.0, 260.0))
		speed *= 1.35
	elif s.prey >= 0 and fighters[s.prey].is_alive(): # it has just gone for someone: go on past them
		s.prey = -1
		goal = at + (leg.velocity(t).normalized() + Vector3(_luck.randfn(), _luck.randfn() * 0.7, _luck.randfn()) * 0.55).normalized() * _luck.randf_range(320.0, 520.0)
	else:
		s.prey = _shoal_prey(n, at)
		goal = Vault.WRECK + Vector3(_luck.randfn(), _luck.randfn() * 0.4, _luck.randfn()).normalized() * 420.0
		if s.prey >= 0:
			var ship := fighters[s.prey].flight
			goal = ship.position + ship.velocity * minf(at.distance_to(ship.position) / (speed + 60.0), 2.2)
	goal = goal.limit_length(2150.0)
	var home := goal - Carrier.HOME
	if home.length() < 480.0: # the keys do not dare
		goal = Carrier.HOME + home.normalized() * 480.0
	for k in 0 if held_at < INF and not gone else 5:
		var to := goal - at
		if arena.solids.ray(at, to.normalized(), to.length(), 26.0) >= to.length() - 1.0:
			break
		goal += Vector3(_luck.randfn(), _luck.randfn(), _luck.randfn()) * 110.0
	var far := at.distance_to(goal)
	var lasts := clampf(far / speed, 0.8, 4.2)
	var way := (goal - at).normalized()
	if far / speed > 4.2:
		goal = at + way * speed * 4.2
	var next := s.course.plan(t, lasts, goal, way * speed, Course.toward(leg.turn(t), way))
	s.course.add(next)
	s.turn_for = lasts - LEAD * 0.7
	events.append({"type": "drift", "shoal": n, "leg": next.pack()})


func _shoal_prey(n: int, at: Vector3) -> int:
	var best := -1
	var least := INF
	for i in pilots:
		var f := fighters[i]
		if not f.is_alive() or f.guard > 0.0 or f.flight.position.distance_to(Carrier.HOME) < 420.0:
			continue
		var cost := f.flight.position.distance_to(at)
		for k in Vault.SHOALS:
			if k != n and vault.shoals[k].prey == i:
				cost += 500.0
		if cost < least:
			least = cost
			best = i
	return best


## Keys that touch a ship bite off a piece, and break their teeth on it.
func _gnaw(dt: float) -> void:
	for i in pilots:
		_gnawed[i] -= dt
	for n in Vault.SHOALS:
		var s := vault.shoals[n]
		if s.whole == 0:
			continue
		s.settle(arena.time, dt)
		for i in pilots:
			var f := fighters[i]
			if not f.is_alive() or f.guard > 0.0 or _gnawed[i] > 0.0:
				continue
			var near: float = f.stats.shape.reach * 0.55 + 4.0
			if s.hub.distance_to(f.flight.position) > s.reach + near:
				continue
			for k in s.count:
				if s.is_whole(k) and s.is_out(k, arena.time) and s.places[k].distance_squared_to(f.flight.position) < near * near:
					_gnawed[i] = GNAW_EVERY
					f.take_damage(level.gnaw)
					events.append({"type": "gnaw", "who": i, "at": s.places[k]})
					_snap(n, 1 << k, -1)
					if not f.is_alive():
						_destroyed(i, -1)
						events[-1].keys = true
					break


func _snap(n: int, mask: int, by: int) -> void:
	var s := vault.shoals[n]
	s.whole &= ~mask
	var p := swarm_part(n)
	p.hull = s.left()
	events.append({"type": "snap", "shoal": n, "keys": mask, "by": by})
	if s.whole != 0:
		return
	if act == Act.SWARM:
		if pours_left > _waiting():
			_wait_pour[n] = 2.0
	elif act == Act.KEY and vault.key.here:
		_wait_pour[n] = 22.0 if n < 1 + int(strength() > 2.0) + int(_halved) else INF
	elif act == Act.GIANT or act == Act.SACRIFICE and gone and n <= clampi(roundi(strength()), 1, 3):
		_wait_pour[n] = 12.0 if clunks >= NOTCHES else 20.0


func _waiting() -> int:
	return _wait_pour.filter(func(left: float) -> bool: return left < INF).size()


# Small ones that fly by themselves ---------------------------------------------------------------------

func _step_waves(dt: float) -> void:
	if act == Act.TAPE or act == Act.RISE or act == Act.KEY and not vault.key.here or act == Act.SACRIFICE and not gone:
		return
	super(dt)


func _launch_alien(i: int) -> void:
	var from := Vault.WRECK if act <= Act.KEY else Vault.LOCK + Vector3(0, 60, 40)
	var way := Vector3(_luck.randf_range(-1, 1), _luck.randf_range(-0.4, 0.6), _luck.randf_range(-1, 1) if act <= Act.KEY else 1.6).normalized()
	_back(i, from + way * (120.0 if act <= Act.KEY else 30.0), Basis.looking_at(way).get_rotation_quaternion())


func _step_fighter(i: int, dt: float) -> void:
	if fighters[i].kind != Fighter.PART:
		super(i, dt)
		return
	var p := part(i)
	var n := i - first_part()
	if n < Vault.SHOALS:
		_carry_lead(p, vault.shoals[n], dt)
		return
	var b := vault.key if n == Vault.SHOALS else vault.giant
	if not b.here:
		p.hull = 0.0 if predicting < 0 else p.hull
		return
	p.ride(b.pose(arena.time), b.pose(arena.time - dt), dt)


## The guns lock on to one key of a swarm. When it breaks, or is far behind, it is another.
func _carry_lead(p: Part, s: Shoal, dt: float) -> void:
	if s.whole == 0 or s.course.legs.is_empty():
		return
	s.settle(arena.time, dt)
	if predicting < 0:
		if not s.is_whole(s.lead) or not s.is_out(s.lead, arena.time) or Engine.get_physics_frames() % 90 == p.index * 20:
			var least := INF
			for k in s.count:
				if not s.is_whole(k) or not s.is_out(k, arena.time):
					continue
				for i in pilots:
					if fighters[i].is_alive():
						var far := s.places[k].distance_squared_to(fighters[i].flight.position)
						if far < least:
							least = far
							s.lead = k
	p.flight.position = s.places[s.lead]
	p.flight.velocity = (s.places[s.lead] - s.before[s.lead]) / dt


# Damage --------------------------------------------------------------------------------------------------

func _step_shots(dt: float) -> void:
	for n in Vault.SHOALS:
		var s := vault.shoals[n]
		if s.whole != 0 and not shots.is_empty() and s.course.legs:
			_shoot_shoal(n, s, dt)
	super(dt)


## A shot breaks the first key it meets, and a heavy one those around it too.
func _shoot_shoal(n: int, s: Shoal, dt: float) -> void:
	s.settle(arena.time, dt)
	var kept: Array[Shot] = []
	for shot in shots:
		if s.whole == 0 or fighters[shot.owner].team != 0 or s.hub.distance_to(shot.position) > s.reach + 40.0:
			kept.append(shot)
			continue
		var damage: float = Blaster.ALL[shot.gun].damage
		var met := s.struck(shot.position, shot.velocity * minf(dt, shot.life), 1 + floori(damage / 5.0), Blaster.ALL[shot.gun].size.x * 0.5)
		if met.is_empty():
			kept.append(shot)
			continue
		if predicting >= 0:
			continue
		var by := fighters[shot.owner]
		by.hits += 1
		var mask := 0
		for k in met:
			s.wounds[k] += damage
			if s.wounds[k] >= KEY_HULL:
				mask |= 1 << k
				by.kills += 1
				by.damage_dealt += KEY_HULL
		if mask:
			_snap(n, mask, shot.owner)
		else:
			events.append({"type": "clang", "at": s.places[met[0]], "by": shot.owner, "soft": true})
	shots = kept


func _strikes(shot: Shot, target: Fighter, span: float, dt: float) -> bool:
	if target.kind == Fighter.PART:
		var p := target as Part
		if p == key_face():
			return act == Act.KEY and super(shot, target, span, dt)
		if p.weak:
			return bare() and act != Act.KEY and super(shot, target, span, dt)
		if p.stats.collision_radius < 20.0: # a swarm: see above
			return false
	return super(shot, target, span, dt)


func _hit_solid(shot: Shot) -> void:
	if shot.met is KeyBody:
		events.append({"type": "clang", "at": shot.position, "by": shot.owner})
	else:
		super(shot)


func _land(shot: Shot, who: int) -> void:
	if phase != Phase.FIGHT or _shrugs_off(shot, who):
		return
	var target := fighters[who]
	if target.kind != Fighter.PART:
		super(shot, who)
		return
	var p := target as Part
	var damage: float = Blaster.ALL[shot.gun].damage
	if p.weak:
		damage *= JAM_HURT if mood == Mood.JAM else STUCK_HURT if act == Act.SACRIFICE else 1.0
	damage = minf(damage, target.hull)
	var by := fighters[shot.owner]
	by.hits += 1
	by.damage_dealt += damage
	events.append({"type": "hit", "who": who, "at": shot.position, "shielded": false, "by": shot.owner, "from": shot.velocity.normalized(), "gun": shot.gun})
	if p == giant_face():
		_hurt_giant(damage, shot.owner)
		return
	target.take_damage(damage)
	if p == key_face():
		_hurt_key(shot.owner)
	elif not target.is_alive():
		_lose_tooth(p.index, shot.owner)


func _hurt_key(by: int) -> void:
	var face := key_face()
	hull = face.hull
	if not face.is_alive():
		hull = 0.0
		vault.key.here = false
		vault.key.forget()
		_wait_pour.fill(INF)
		for n in Vault.SHOALS:
			_scatter(n)
		events.append({"type": "key_lost", "by": by, "at": face.flight.position, "turn": vault.key.course.pose(arena.time).basis.get_rotation_quaternion()})
		_enter(Act.RISE)
		mood_left = RISES + 9.0
		mood = Mood.STILL
		_queue = 0
	elif not _halved and face.hull < face.stats.hull * 0.5:
		_halved = true
		events.append({"type": "scream"})
		_say(8)
		_pour_soon(1, 0.5)


func _lose_tooth(n: int, by: int) -> void:
	vault.giant.lose_tooth(n)
	var left := teeth_left()
	events.append({"type": "tooth", "index": n, "by": by, "left": left})
	if left == 0:
		_say(16)
		if mood == Mood.DOCK: # it has no business there any more
			var t := arena.time + LEAD
			_fly(vault.giant, 3.0, vault.giant.course.on(t).place(t) + Vector3(0, 80, 160), Vector3.ZERO, vault.giant.course.on(t).turn(t))
			_be(Mood.ROAM, 3.4)
	elif left % 2 == 0:
		_pour_soon(2, 1.0)


func _hurt_giant(damage: float, by: int) -> void:
	var face := giant_face()
	var least := face.stats.hull * LAST if act == Act.GIANT else 1.0 if not gone else 0.0
	damage = minf(damage, maxf(face.hull - least, 0.0))
	face.hull -= damage
	hull = face.hull
	if act == Act.GIANT:
		if face.hull <= least + 0.01:
			_refuse()
		elif mood == Mood.TURN:
			_from_face += damage
			if _from_face >= face.stats.hull * THROW:
				events.append({"type": "thrown", "by": by})
				_say(15)
				_leave_lock(vault.giant)
				_from_face = 0.0
	elif face.hull <= 0.0:
		_break_it(by)


# For everyone who joined ------------------------------------------------------------------------------------

func put_extra(b: StreamPeerBuffer) -> void:
	super(b)
	b.put_u8(act | clunks << 4)
	b.put_u8(mood | int(_halved) << 5 | int(gone) << 6 | int(crewed) << 7)
	b.put_float(minf(mood_left, 999.0))
	b.put_8(prey)
	b.put_8(volunteer)
	b.put_float(minf(held_at, 99999.0))
	b.put_u8(maxi(pours_left, 0))
	for s in vault.shoals:
		b.put_64(s.whole)
		b.put_u8(s.lead)


func get_extra(b: StreamPeerBuffer) -> void:
	super(b)
	var flags := b.get_u8()
	act = clampi(flags & 15, 0, Act.size() - 1) as Act
	clunks = flags >> 4
	flags = b.get_u8()
	mood = clampi(flags & 31, 0, Mood.size() - 1) as Mood
	_halved = flags & 32
	gone = flags & 64
	crewed = flags & 128
	mood_left = b.get_float()
	prey = clampi(b.get_8(), -1, pilots - 1)
	volunteer = clampi(b.get_8(), -1, pilots - 1)
	held_at = b.get_float()
	if held_at > 90000.0:
		held_at = INF
	pours_left = b.get_u8()
	for s in vault.shoals:
		var whole := b.get_64()
		s.whole = whole if s.course.legs else 0 # its beginning is still on the way
		s.lead = b.get_u8() % Shoal.MOST
	keys_full = maxi(keys_full, 1)
	if act >= Act.GIANT:
		hull_full = giant_face().stats.hull
	elif act == Act.KEY:
		hull_full = key_face().stats.hull


func hear(e: Dictionary) -> void:
	match e.type:
		"course": (vault.key if e.body == 0 else vault.giant).fly(Course.unpack(e.leg))
		"pour": vault.shoals[e.shoal].pour(e.count, Course.unpack(e.leg))
		"drift":
			vault.shoals[e.shoal].course.add(Course.unpack(e.leg))
		"snap": vault.shoals[e.shoal].whole &= ~e.keys
		"crush": vault.crush(arena, e.index)
		"burst_out": vault.break_up(e.at)
		"key_lost":
			vault.key.here = false
			vault.key.forget()
		"tooth": vault.giant.lose_tooth(e.index)
		"leave": held_at = e.at
		"broken":
			vault.giant.here = false
			vault.giant.forget()


func makes_sense(e: Dictionary) -> bool:
	var pilot: bool = not e.has("pilot") or e.pilot is int and e.pilot >= -1 and e.pilot < pilots
	var time: bool = e.get("at") is float and is_finite(e.at)
	match e.type:
		"course": return e.get("body") in [0, 1] and Course.fits(e.get("leg"))
		"pour": return e.get("shoal") in range(Vault.SHOALS) and e.get("count") is int and e.count in range(1, Shoal.MOST + 1) and Course.fits(e.get("leg"))
		"drift": return e.get("shoal") in range(Vault.SHOALS) and Course.fits(e.get("leg")) and not vault.shoals[e.shoal].course.legs.is_empty()
		"snap": return e.get("shoal") in range(Vault.SHOALS) and e.get("keys") is int and e.get("by") is int
		"gnaw": return e.get("who") is int and e.get("at") is Vector3
		"crush", "jam": return e.get("index") is int and e.index in range(vault.boulders.size())
		"act": return e.get("act") in range(Act.size())
		"mood": return e.get("mood") in range(Mood.size()) and e.get("prey") is int and e.prey < pilots
		"tape": return e.get("line") in range(LINES.size())
		"burst_out": return time
		"key_lost": return e.get("by") is int and e.get("at") is Vector3 and e.at.is_finite() and e.get("turn") is Quaternion and e.turn.is_normalized()
		"tooth": return e.get("index") in range(KeyBody.TEETH.size()) and e.get("by") is int and e.get("left") is int
		"dock": return e.get("seconds") is float
		"clunk": return e.get("index") is int
		"thrown": return e.get("by") is int
		"broken": return e.get("by") is int
		"leave": return e.has("pilot") and pilot and time
		"gone": return e.has("pilot") and pilot
		"wave": return super(e)
	return e.type in ["scream", "rises"]
