class_name Mission
extends Duel
## What all missions have in common: one to four pilots, launched from their own small carrier,
## against something giant and its swarm. Lost players come back while there are spare ships.
## The swarm comes in waves. Siege and Hunt are the missions; Missions lists them. As in a
## duel, the host's copy decides. No nodes.
##
## `fighters` has the pilots first, then the places for the swarm, which come back as others
## of their kind, and then the parts of the giant that can be shot.

const LEVEL := "normal"
const LEVELS: Array[String] = ["easy", "normal", "hard"]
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

## What the host tells the others about, beside what every duel has.
const NEWS: Array[String] = ["wave", "generator", "shield_down", "section", "carrier_lost", "rail_charge", "rail_lock", "rail_fire",
	"swim", "hunt", "lunge", "bite", "burst", "thrash", "gasp", "gape", "clamp", "shut", "slain", "crush",
	"course", "pour", "drift", "snap", "gnaw", "jam", "act", "mood", "tape", "burst_out", "key_lost", "scream", "rises", "tooth", "dock", "clunk", "thrown", "leave", "gone", "broken"]

const WINGMEN: Array[String] = ["MAVERIK", "NOVA", "ROOK"]
const WING_GUNS: Array[String] = ["pulse", "repeater"]
const WING_SKILL := "pilot"

var level: Dictionary ## its numbers, see LEVELS of each mission
var pilots := 0 ## how many of the fighters are on the players' side
var slots := 0 ## and how many places there are for aliens after them
var humans: Array[int] = []
var lives := 0 ## spare ships left for all players together
var wave := 0
var hull := 0.0 ## of the giant
var hull_full := 0.0
var _wait: Array[float] = [] ## seconds until each comes back, or INF
var _queue := 0 ## aliens still to launch
var _next_launch := 0.0
var _wave_left := 0.0
var _doom := 0.0
var _luck := RandomNumberGenerator.new()


## `everyone` are the pilots, and `players` which of them are flown by people.
func _init(world: Arena, everyone: Array[Fighter], players: Array[int], numbers: Dictionary, seed_value := 1) -> void:
	level = numbers
	humans = players.duplicate()
	pilots = everyone.size()
	slots = _places()
	_luck.seed = seed_value
	var all := everyone.duplicate()
	for i in pilots:
		all[i].kind = Fighter.PILOT
		all[i].slim = not i in humans
	for n in slots:
		var alien := _make_alien()
		alien.kind = Fighter.ALIEN
		alien.slim = true
		all.append(alien)
	all.append_array(_make_parts())
	_wait.resize(all.size())
	super(world, all, seed_value)
	wins = 1


## How many pilots the players' side is worth; a wingman counts for half.
func strength() -> float:
	return maxf(humans.size() + 0.5 * (pilots - humans.size()), 1.0)


# What each mission has its own way of --------------------------------------------------------

## How many of the swarm there can be at once.
func _places() -> int:
	return clampi(6 + pilots * 2, 8, 12)


func _make_alien() -> Fighter:
	return Fighter.new("stinger", ["sting"] as Array[String], 1, "ALIEN")


func _make_parts() -> Array[Fighter]:
	return []


## The giant is as new.
func _open() -> void:
	pass


## What the giant does, on the host only.
func _step_giant(_dt: float) -> void:
	pass


func _launch_alien(_i: int) -> void:
	pass


## Where the giant is, for whoever has nothing else to look at.
func giant_place() -> Vector3:
	return Vector3.ZERO


## The mood of the music while it is on, or none.
func music() -> String:
	return ""


## How far they got, for the last page.
func story(_won: bool) -> String:
	return ""


## In a copy of the match: news that changes the giant itself.
func hear(_e: Dictionary) -> void:
	pass


## Checks news from the host that only this mission has.
func makes_sense(e: Dictionary) -> bool:
	return e.type != "wave" or e.get("index") is int and e.get("extra") is bool


# The beginning -----------------------------------------------------------------------------

func place_fighters() -> void:
	lives = level.lives + EXTRA_LIVES * maxi(humans.size() - 1, 0)
	wave = 0
	_queue = 0
	_wave_left = 3.0
	_wait.fill(INF)
	_open()
	for i in fighters.size():
		var f := fighters[i]
		if f.kind == Fighter.PILOT:
			f.reset(Carrier.launch(i))
			if f.gone:
				f.hull = 0.0
		elif f.kind == Fighter.ALIEN:
			f.reset(Transform3D(Basis.IDENTITY, giant_place()))
			f.hull = 0.0


## Which of the fighters is the first part of the giant.
func first_part() -> int:
	return pilots + slots


func part(i: int) -> Part:
	return fighters[i] as Part


func aliens_alive() -> int:
	var count := 0
	for i in range(pilots, pilots + slots):
		count += int(fighters[i].is_alive())
	return count


# Who is after whom ------------------------------------------------------------------------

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
		_step_giant(dt)
		_step_waves(dt)
	super(dt)
	if not deciding:
		return
	if phase == Phase.FIGHT:
		_step_returns(dt)
		if phase == Phase.FIGHT:
			_check_lost()
	elif score[0] > 0: # without their giant the fighters burn out, one after another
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
	f.guard = 0.0 if f.input.fire and f.kind == Fighter.PILOT else maxf(f.guard - dt, 0.0)
	super(i, dt)


## Ships meet each other and the parts of the giant; the swarm keeps out of its own way.
func _step_ship_contact(dt: float) -> void:
	for i in pilots:
		if fighters[i].is_alive():
			for k in range(i + 1, fighters.size()):
				if fighters[k].is_alive():
					_touch(i, k, dt)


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

## A ship that cannot be hurt yet. True if that is so.
func _shrugs_off(shot: Shot, who: int) -> bool:
	if fighters[who].guard <= 0.0:
		return false
	events.append({"type": "hit", "who": who, "at": shot.position, "shielded": true, "by": shot.owner, "from": shot.velocity.normalized(), "gun": shot.gun})
	return true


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
	b.put_float(hull)


func get_extra(b: StreamPeerBuffer) -> void:
	lives = b.get_u8()
	wave = b.get_u16()
	hull = b.get_float()


## Is this something only a mission tells of?
static func is_news(e: Dictionary) -> bool:
	return e.type in NEWS


# How it stands --------------------------------------------------------------------------------------

## The pilots, the best first.
func standings() -> Array:
	var order := range(pilots)
	order.sort_custom(func(a: int, b: int) -> bool:
		var f := fighters[a]
		var g := fighters[b]
		return f.damage_dealt > g.damage_dealt if f.damage_dealt != g.damage_dealt else a < b)
	return order
