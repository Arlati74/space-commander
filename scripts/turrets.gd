class_name Turrets
extends RefCounted
## The battle station defends itself: whoever stays in a turret's zone is locked on to
## and shot at until they leave it, or shoot the turret first. Also the beams that burn, and
## the exhaust ports worth a lucky shot. No nodes; what happened is listed for the
## picture and sound to use.

const SIZE := 9.0 ## radius of a turret's ball
const LOCK_SECONDS := 0.5 ## in a zone before the turret has its aim
const LOSE_SECONDS := 0.4 ## outside it before it has to start over
const RATE := 0.3 ## seconds between bolts
const HITS := 3 ## that destroy any ship, however tough, from full shield and hull
const TOUGH := 20.0 ## damage a turret takes
const AIM_HELP := 7.0 ## metres a shot may miss a turret by: they go by fast
const TURRET_POINTS := 400
const PORT_POINTS := 1500
const BURN := 45.0 ## damage from touching a beam
const GUN := "turret"

var zone: Station.Zone ## the one the ship is in, or null
var lock := 0.0 ## 0 to 1
var bolts: Array[Duel.Shot] = []
var facing := {} ## zone id -> where its barrels point
var _wait := 0.0
var _barrel := 1.0
var _burn_wait := 0.0
var _hurt := {} ## zone id -> damage taken


func reset() -> void:
	zone = null
	lock = 0.0
	bolts.clear()
	facing.clear()
	_hurt.clear()


## Everything in flight goes along when the world is moved under the ship.
func shift(by: Vector3) -> void:
	for bolt in bolts:
		bolt.position += by


func step(duel: Duel, who: int, land: Station, dt: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var target := duel.fighters[who]
	_step_shots(duel, who, land, out)
	_wait -= dt
	_burn_wait -= dt
	if target.is_alive():
		_watch(target, who, land, dt, out)
	else:
		zone = null
		lock = 0.0
	_step_bolts(duel, who, dt, out)
	if target.is_alive() and _burn_wait <= 0.0 and _touches_beam(target.flight, land):
		_burn_wait = 0.4
		_strike(duel, who, target.flight.position, target.flight.forward(), BURN, true, out)
	return out


func _watch(target: Fighter, who: int, land: Station, dt: float, out: Array[Dictionary]) -> void:
	var ship := target.flight
	var whole := ship.position + land.shift()
	var on_grid := Vector3(whole.x - land.bend(whole.z), whole.y, whole.z)
	var found: Station.Zone = null
	for z in land.zones_near(ship.position):
		if z.holds(on_grid) and not land.broken.has(z.id):
			found = z
			break
	var before := lock
	if found:
		if zone == null or zone.id != found.id:
			if before < 0.3:
				lock = 0.0
			out.append({"type": "watched"})
		lock = minf(lock + dt / LOCK_SECONDS, 1.0)
	else:
		lock = maxf(lock - dt / LOSE_SECONDS, 0.0)
	zone = found
	if zone == null:
		return
	var muzzle := zone.turret - land.shift()
	# Where the ship will be once a bolt gets there
	var speed: float = Blaster.ALL[GUN].speed
	var meet := ship.position
	for n in 3:
		meet = ship.position + ship.velocity * (muzzle.distance_to(meet) / speed)
	var way := (meet - muzzle).normalized()
	facing[zone.id] = way
	if lock < 1.0:
		return
	if before < 1.0:
		out.append({"type": "locked"})
		_wait = 0.0
	if _wait > 0.0:
		return
	_wait = RATE
	_barrel = -_barrel
	var side := way.cross(Vector3.UP).normalized()
	var bolt := Duel.Shot.new()
	bolt.owner = who
	bolt.gun = GUN
	bolt.position = muzzle + way * (SIZE + 14.0) + side * _barrel * 4.0
	bolt.velocity = (meet - bolt.position).normalized() * speed
	bolt.life = 1.6
	# What stands in the way takes the bolt instead
	var free := land.ray(bolt.position, bolt.velocity / speed, speed * bolt.life)
	bolt.solid = free < speed * bolt.life
	bolt.life = free / speed
	bolts.append(bolt)
	out.append({"type": "turret_shot", "at": bolt.position})


func _step_bolts(duel: Duel, who: int, dt: float, out: Array[Dictionary]) -> void:
	var target := duel.fighters[who]
	var kept: Array[Duel.Shot] = []
	for bolt in bolts:
		var span := minf(dt, bolt.life)
		if target.is_alive():
			if Duel.strikes(bolt, target, span, dt, Blaster.ALL[GUN].size.x * 0.5 + Duel.GRAZE):
				_strike(duel, who, bolt.position, bolt.velocity.normalized(), bolt_damage(target.stats), false, out)
				continue
		bolt.position += bolt.velocity * span
		bolt.life -= dt
		if bolt.life > 0.0:
			kept.append(bolt)
		elif bolt.solid:
			out.append({"type": "spark", "at": bolt.position})
	bolts = kept


## A little over the share of one hit, so that rounding never leaves a splinter flying.
static func bolt_damage(stats: ShipStats) -> float:
	return (stats.shield + stats.hull) / HITS + 0.1


func _strike(duel: Duel, who: int, at: Vector3, from: Vector3, damage: float, beam: bool, out: Array[Dictionary]) -> void:
	var target := duel.fighters[who]
	var shielded := target.shield > 0.0
	target.take_damage(damage)
	out.append({"type": "hit", "who": who, "at": at, "shielded": shielded, "by": -1, "from": from, "gun": GUN, "beam": beam})
	if not target.is_alive():
		target.deaths += 1
		out.append({"type": "destroyed", "who": who, "by": -1, "shot": not beam})


static func _touches_beam(ship: FlightModel, land: Station) -> bool:
	var shape := ship.stats.shape
	var turned := Basis(ship.rotation)
	for o in land.near(ship.position):
		var place := ship.position + land.shift() - o.at
		if place.length() < o.reach + 30.0:
			for part in o.parts:
				if part.burns and (part.motion == null or part.motion.hot(Solid.clock)) and part.gap(place).w < shape.reach \
						and shape.clearance(part, Transform3D(turned, place)) < 0.0:
					return true
	return false


## The player's shots against turrets and ports.
func _step_shots(duel: Duel, who: int, land: Station, out: Array[Dictionary]) -> void:
	if duel.shots.is_empty():
		return
	var ship := duel.fighters[who].flight.position
	var marks := land.zones_near(ship) + land.ports_near(ship)
	for shot in duel.shots:
		if shot.owner != who:
			continue
		for mark in marks:
			if land.broken.has(mark.id):
				continue
			var middle := mark.turret - land.shift()
			var back := shot.position - shot.velocity / 60.0
			if Geometry3D.get_closest_point_to_segment(middle, back, shot.position).distance_to(middle) > SIZE + AIM_HELP:
				continue
			shot.life = 0.0
			shot.solid = false
			var port := mark.id.z == 2
			_hurt[mark.id] = _hurt.get(mark.id, 0.0) + Blaster.ALL[shot.gun].damage
			if port or _hurt[mark.id] >= TOUGH:
				land.broken[mark.id] = true
				out.append({"type": "broken", "at": middle, "port": port, "points": PORT_POINTS if port else TURRET_POINTS})
			else:
				out.append({"type": "chipped", "at": shot.position})
			break
