class_name LowRun
extends RefCounted
## What makes flying low pay: points for near misses, for threading through
## obstacles, for barrel rolls and for skimming the ground, and a combo for doing one after another.
## No nodes. Between steps it keeps distances and obstacle places in whole-world
## metres, never ship positions, so moving the world changes nothing.

const NEAR := 14.0 ## metres between hull and rock that count as a near miss
const FAST := 150.0 ## m/s; slower passes earn nothing
const BOOSTED := 50.0 ## m/s above the ship's top speed without boost, where the bonus starts
const SUPER := 1.3 ## how much more top boost speed pays than the best boosted trick
const AT_TOP := 0.98 ## share of the boost speed that counts as top; steering always costs a little
const TOUCH := 0.35 ## a hull this close has hit
const COMBO_SECONDS := 4.0
const MOST_COMBO := 5
const SKIM := 20.0 ## metres under the hull that count as skimming
const SKIM_AFTER := 0.7 ## seconds of it before points start
const SKIM_POINTS := 25.0 ## each second, at cruise speed
const DIVE := 1200.0 ## metres of tunnel in one go that pay when leaving it
const ALLEY := 350.0 ## metres between close walls in one go that pay when leaving them
const CROSSING := 80.0 ## metres of open air that still belong to it: another alley
const ROLL_POINTS := 150.0 ## for a full turn about the nose
const TRICK_IN_ROLL := 150.0 ## more for each trick done during it
const MOST_IN_ROLL := 3
const ROLLING := 45.0 ## degrees a second; anything slower is only leaning
const ROLL_REST := 0.3 ## seconds it may be slower than that before the turn starts over
const ROLLS := 3 ## in a row that pay, each half as much as the one before, until there is another trick
const SIDE := 100.0 ## metres to a part beside the ship for it to be a side of a gap
const ABOVE := 115.0 ## and to one overhead

var score := 0.0
var combo := 0 ## tricks in a row
var combo_left := 0.0 ## seconds until it runs out
var skimming := false
var rush := 0 ## how the ship is flying right now: 1 boosted, 2 at top boost speed

var _cruise := INF ## the ship's top speed without boost, m/s
var _top := INF ## and with it
var _passes := {} ## whole-world foot of an obstacle, or the id of a travelling one -> what has happened there
var _ground_min := INF ## closest so far in this pass of ground or wall
var _ground_speed := 0.0
var _ground_wall := false
var _ground_armed := true
var _ground_wait := 0.0
var _skim_time := 0.0
var _deep_kind := "dive" ## and what flying out of it is called
var _deep := 0.0 ## metres flown in the tunnel so far
var _alley := 0.0 ## and between close walls
var _alley_gap := 0.0 ## and since then
var _lay := Basis.IDENTITY ## how the ship lay a step ago
var _laid := false ## whether that is known
var _rolled := 0.0 ## degrees turned about the nose so far, more than 0 to the left
var _roll_rest := 0.0
var _in_roll := 0 ## tricks done since this roll began
var _rolls := 0 ## in a row, with no other trick in between
var _stunned := 0.0 ## seconds after a bump in which nothing counts


class Pass:
	var closest := INF ## clearance from the hull
	var speed := 0.0 ## when closest
	var through := false ## hard parts are on opposite sides right now
	var tight := INF ## metres to the nearer side while through
	var threaded := false ## already paid for
	var under := false ## with a part of it overhead
	var called := false ## already paid for
	var spoiled := false ## hit it


func combo_times() -> int:
	return clampi(combo, 1, MOST_COMBO)


func reset() -> void:
	score = 0.0
	crash()


## The run is over. The score stays to be read until the next one starts.
func crash() -> void:
	combo = 0
	combo_left = 0.0
	skimming = false
	rush = 0
	_skim_time = 0.0
	_stunned = 0.0
	_laid = false
	_rolled = 0.0
	_rolls = 0
	_in_roll = 0
	_deep = 0.0
	_alley = 0.0
	_alley_gap = 0.0
	_passes.clear()
	_ground_min = INF
	_ground_armed = true
	_ground_wait = 0.0


## The ship touched something: whatever was under way earns nothing.
func bumped() -> void:
	_stunned = 0.6
	_ground_min = INF
	_ground_armed = false
	_skim_time = 0.0
	_rolled = 0.0
	for p: Pass in _passes.values():
		p.spoiled = true


## One physics step, from one place of the ship to the next in moved metres.
## `shape` and `turned` are the ship's form and which way it lies, for the metres between hull and rock.
## `cruise` and `top` are the ship's top speeds without and with boost.
## Returns the tricks finished in it: {"kind", "points", "closeness", "combo", "rush"}.
func step(from: Vector3, to: Vector3, land: Surface, shape: ShipShape, dt: float, cruise := INF, top := INF, turned := Basis.IDENTITY) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	combo_left = maxf(combo_left - dt, 0.0)
	if combo_left <= 0.0:
		combo = 0
	_stunned = maxf(_stunned - dt, 0.0)
	_ground_wait = maxf(_ground_wait - dt, 0.0)
	var travel := to - from
	var length := travel.length()
	if length < 0.01 or length > 60.0: # standing, or set down somewhere new
		skimming = false
		rush = 0
		_passes.clear()
		_ground_min = INF
		_laid = false
		_rolled = 0.0
		return out
	var speed := length / dt
	_cruise = cruise
	_top = top
	rush = rush_at(speed)
	var forward := travel / length
	_obstacles(from, to, forward, length, speed, land, shape, turned, out)
	_ground(to, forward, speed, land, shape, turned, dt, out)
	_barrel_roll(turned, speed, dt, out)
	if land.in_tunnel(to):
		_deep += length
		_deep_kind = land.dive_kind_at(to)
	elif _deep > 0.0:
		if _deep > land.dive_pays_after():
			out.append(_pay(_deep_kind, 500.0, 1.0, speed))
		_deep = 0.0
	if land.in_alley(to):
		_alley += length
		_alley_gap = 0.0
	elif _alley > 0.0 and _alley_gap < CROSSING:
		_alley_gap += length
	elif _alley > 0.0:
		if _alley > ALLEY and speed > FAST:
			out.append(_pay("alley", minf(_alley * 0.8, 1200.0), 1.0, speed))
		_alley = 0.0
	return out


func _obstacles(from: Vector3, to: Vector3, forward: Vector3, length: float, speed: float, land: Surface, shape: ShipShape, turned: Basis, out: Array[Dictionary]) -> void:
	var moved := land.shift()
	var right := forward.cross(Vector3.UP).normalized()
	var seen := {}
	var ground_below := INF
	for o in land.near(to):
		var foot := o.at - moved
		var far := o.reach + shape.reach + ABOVE
		if (to - foot).length_squared() > far * far:
			continue
		var a := from - foot
		var b := to - foot
		var closest := INF
		var left := INF
		var rightward := INF
		var above := INF
		var below := INF
		for part in o.parts:
			if not part.hard or part.dead():
				continue
			var g := part.gap(b)
			if g.w > ABOVE + shape.reach:
				closest = minf(closest, g.w - shape.reach)
				continue
			var size := shape.extent(Vector3(-g.x, -g.y, -g.z) * turned) # towards the part
			var clear := g.w - size
			if clear < TOUCH: # one side of the hull may reach past a part that another side misses
				clear = shape.clearance(part, Transform3D(turned, b))
			closest = minf(closest, clear)
			if clear < NEAR + length: # it may have been closer between the two steps
				for t: float in [0.33, 0.67]:
					var between := part.gap(a.lerp(b, t)).w - size
					if between < TOUCH:
						between = shape.clearance(part, Transform3D(turned, a.lerp(b, t)))
					closest = minf(closest, between)
			if clear > ABOVE:
				continue
			var way := Vector3(-g.x, -g.y, -g.z) # from the ship to the part
			# Level with the ship, not merely ahead of it or behind
			if absf(way.dot(forward)) * g.w > maxf(g.w * 0.3, length * 0.7):
				continue
			if way.y > 0.75:
				above = minf(above, clear)
			elif way.y < -0.75:
				below = minf(below, clear)
			elif clear < SIDE:
				var side := way.dot(right)
				if side > 0.85:
					rightward = minf(rightward, clear)
				elif side < -0.85:
					left = minf(left, clear)
		var travels := o.id != Vector3i.ZERO
		var key: Variant = o.id if travels else o.at
		var p: Pass = _passes.get(key)
		if p == null:
			if closest > NEAR and above == INF and (left == INF or rightward == INF):
				continue
			p = Pass.new()
			_passes[key] = p
		seen[key] = true
		if above < INF:
			if ground_below == INF:
				ground_below = land.above_ground(to) - shape.extent(Vector3.DOWN * turned)
			below = minf(below, ground_below)
		p.through = false
		var sides := left < INF and rightward < INF
		var under := above < INF and below < ABOVE
		if sides or under:
			p.through = true
			p.tight = minf(p.tight, maxf(minf(left, rightward) if sides else INF, 0.0))
			p.under = under
			if under:
				p.tight = minf(p.tight, maxf(above, 0.0))
		if closest < p.closest:
			p.closest = closest
			p.speed = speed
		if closest < TOUCH or _stunned > 0.0:
			p.spoiled = true
		if p.spoiled:
			if closest > NEAR * 2.0 and _stunned <= 0.0:
				_passes.erase(key)
			continue
		if not p.through:
			if p.tight < INF and not p.threaded and speed > FAST:
				# Out the other side
				p.threaded = true
				p.called = true
				var tight := 1.0 - clampf(minf(p.tight, p.closest) / 60.0, 0.0, 1.0)
				out.append(_pay("drill" if o.kind == "drill" and p.under else "digger" if o.kind == "digger" else "thread", 200.0 + 100.0 * tight + 100.0 * _quick(p.speed), tight, p.speed))
			elif not p.called and p.closest < NEAR and closest > p.closest + 3.0 and p.speed > FAST:
				p.called = true
				var tight := 1.0 - clampf(p.closest / NEAR, 0.0, 1.0)
				out.append(_pay("traffic" if travels else "close", 50.0 + 100.0 * tight + 60.0 * _quick(p.speed), tight, p.speed))
			elif p.called and closest > p.closest + 30.0: # the next tooth of the same thing
				p.called = false
				p.closest = closest
	for key: Variant in _passes.keys():
		if not seen.has(key):
			_passes.erase(key)


## Ground and canyon walls.
func _ground(at: Vector3, forward: Vector3, speed: float, land: Surface, shape: ShipShape, turned: Basis, dt: float, out: Array[Dictionary]) -> void:
	skimming = false
	if speed < FAST:
		_skim_time = 0.0
		_ground_min = INF
		return
	var g := land.ground_below(at)
	var under := at.y - g.w
	var below := under - shape.extent(Vector3.DOWN * turned)
	if below < SKIM and _stunned <= 0.0:
		_skim_time += dt
		if _skim_time > SKIM_AFTER:
			skimming = true
			score += SKIM_POINTS * minf(speed, _cruise) / 300.0 * dt * bonus(speed)
	else:
		_skim_time = 0.0
	var nearest := under * g.y
	var toward := Vector3(-g.x, -g.y, -g.z)
	var wall := false
	if not land is Station and (under < 45.0 or land.in_canyon(at)):
		var right := forward.cross(Vector3.UP).normalized()
		for off: float in [-22.0, -14.0, -7.0, 7.0, 14.0, 22.0]:
			var x := at.x + right.x * off
			var z := at.z + right.z * off
			var s := land.ground(x, z)
			var d: float
			var to: Vector3
			if s.w >= at.y: # it rises past the ship: a wall
				var plane := (at.x - x) * s.x + (at.y - s.w) * s.y + (at.z - z) * s.z
				d = minf(absf(off), maxf(plane, 0.0))
				to = right * signf(off) if absf(off) <= plane else Vector3(-s.x, -s.y, -s.z)
			else:
				d = Vector2(off, at.y - s.w).length()
				to = (right * off + Vector3(0, s.w - at.y, 0)) / d
			if d < nearest:
				nearest = d
				toward = to
				wall = s.y < 0.7
	var beside := land.wall_gap(at)
	var size := shape.extent(toward * turned)
	if beside < nearest:
		var right := forward.cross(Vector3.UP).normalized() * turned
		size = maxf(shape.extent(right), shape.extent(-right))
		nearest = beside
		wall = true
	var clear := nearest - size
	if clear > NEAR + 8.0 and _ground_wait <= 0.0 and _stunned <= 0.0:
		_ground_armed = true
	if not _ground_armed:
		return
	if clear < TOUCH:
		_ground_armed = false
		_ground_min = INF
		return
	if clear < minf(_ground_min, NEAR):
		_ground_min = clear
		_ground_speed = speed
		_ground_wall = wall
	elif _ground_min < NEAR and clear > _ground_min + 4.0:
		var tight := 1.0 - clampf(_ground_min / NEAR, 0.0, 1.0)
		out.append(_pay("wall" if _ground_wall else "ground", 30.0 + 60.0 * tight + 40.0 * _quick(_ground_speed), tight, _ground_speed))
		_ground_min = INF
		_ground_armed = false
		_ground_wait = 1.5


## A full turn about the nose, without stopping or turning back. Anyone could roll for ever
## where nothing is in the way, so rolls soon stop paying unless something else is done in
## between, and only the first one counts for the combo. A trick done during a roll makes it
## worth more, once the roll is complete.
func _barrel_roll(turned: Basis, speed: float, dt: float, out: Array[Dictionary]) -> void:
	var change := _lay.inverse() * turned
	var angle := rad_to_deg(atan2(change.x.y, change.x.x)) if _laid else 0.0
	_lay = turned
	_laid = true
	if speed < FAST or _stunned > 0.0:
		_rolled = 0.0
		_in_roll = 0
		return
	if absf(angle) < ROLLING * dt:
		_roll_rest += dt
		if _roll_rest > ROLL_REST:
			_rolled = 0.0
			_in_roll = 0
	else:
		_roll_rest = 0.0
		if angle * _rolled < 0.0: # the other way
			_rolled = 0.0
			_in_roll = 0
	_rolled += angle
	if absf(_rolled) < 360.0:
		return
	_rolled -= signf(_rolled) * 360.0
	_rolls += 1
	var tricks := mini(_in_roll, MOST_IN_ROLL)
	if tricks > 0: # so it is the first since another trick
		out.append(_pay("trick_roll", ROLL_POINTS + TRICK_IN_ROLL * tricks, 1.0, speed))
		_rolls = 1
	elif _rolls == 1:
		out.append(_pay("roll", ROLL_POINTS, 0.5, speed))
		_rolls = 1 # as being paid for a trick has just set it back
	elif _rolls <= ROLLS:
		var points := roundi(ROLL_POINTS / pow(2.0, _rolls - 1) * bonus(speed) / 10.0) * 10 * combo_times()
		score += points
		out.append({"kind": "roll", "points": points, "closeness": 0.5, "combo": combo_times(), "rush": rush_at(speed)})
	_in_roll = 0


## Beyond normal top speed only the bonus grows, so that it is all the difference.
func _quick(speed: float) -> float:
	return clampf((minf(speed, _cruise) - FAST) / 550.0, 0.0, 1.0)


func rush_at(speed: float) -> int:
	if speed >= _top * AT_TOP:
		return 2
	return int(speed >= _cruise + BOOSTED - 0.01) # speeds are worked out from places, so never exact


## What a trick is multiplied by: 10% over normal top speed pays 10% more, and so on.
func bonus(speed: float) -> float:
	match rush_at(speed):
		1: return speed / _cruise
		2: return _top / _cruise * SUPER
	return 1.0


## Something shot to pieces. It counts as a trick.
func prize(kind: String, points: int, speed: float) -> Dictionary:
	return _pay(kind, points, 1.0, speed)


## Something worth the same at any speed and in any combo. It keeps the combo going.
func award(kind: String, points: int) -> Dictionary:
	combo += 1
	combo_left = COMBO_SECONDS
	_rolls = 0
	_in_roll += 1
	score += points
	return {"type": "trick", "who": 0, "kind": kind, "points": points, "closeness": 1.0, "combo": combo_times(), "rush": 0}


## `speed` is that at the closest point, so that is where the boost has to be on.
func _pay(kind: String, base: float, closeness: float, speed: float) -> Dictionary:
	combo += 1
	combo_left = COMBO_SECONDS
	_rolls = 0
	_in_roll += 1
	var points := roundi(base * bonus(speed) / 10.0) * 10 * combo_times()
	score += points
	return {"kind": kind, "points": points, "closeness": closeness, "combo": combo_times(), "rush": rush_at(speed)}
