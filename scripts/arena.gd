class_name Arena
extends RefCounted
## The solid things on a map and the course through them. Data only, built from a
## fixed seed, so every player gets the same map. Maps says what goes where.

const RADIUS := 2600.0
const GATE_RADIUS := 38.0
const STEP := 1.0 / 60.0 ## seconds between two looks at where a ship is
const BOUNCE := 0.35
const SCRAPE := 0.12
const LINE_UP: Array[Vector3] = [Vector3.ZERO, Vector3(55, 0, 0), Vector3(-55, 0, 0), Vector3(0, 45, 0)]

class Rock:
	var position: Vector3
	var radius: float
	var variant: int
	var basis: Basis

class Block:
	var transform: Transform3D
	var inverse: Transform3D
	var half: Vector3
	var kind: int ## 0 hull, 1 trim, 2 light

class Beacon:
	var position: Vector3
	var color: Color
	var size: float ## metres
	var rate: float ## blinks each second, 0 for a steady light, negative to flicker

## A black hole. It pulls on ships, and swallows whatever comes too close.
class Well:
	var position: Vector3
	var radius: float ## nothing comes back from inside this
	var strength: float ## its pull in m/s^2 at 1 m; four times weaker at twice the distance
	var axis: Vector3 ## the disc of gas turns around this
	var color: Color

var solids := Cells.new() ## what stands still
var rocks := solids.rocks
var blocks := solids.blocks
var pieces := solids.pieces
var movers: Array[MapMover] = [] ## parts that move, each with solid things of its own
var time := 0.0 ## seconds since the round began, below zero while counting down; movers go by this
var decor: Array[Piece] = [] ## drawn, but ships and shots pass through
var beacons: Array[Beacon] = [] ## glowing points of light, only for show
var wells: Array[Well] = []
var carrier: Carrier ## the enemy of a mission, whose sections are among the movers
var leviathan: Leviathan ## or that of another
var vault: Vault ## what there is over Jupiter, for the third
var gates: Array[Transform3D] = []
var spawn := Transform3D(Basis.IDENTITY, Vector3(0, 0, 1500))
var duel_spawns: Array[Transform3D] = [ ## facing each other
	Transform3D(Basis.looking_at(Vector3(1300, 150, -100)), Vector3(0, 0, 1500)),
	Transform3D(Basis.looking_at(Vector3(-1300, -150, 100)), Vector3(1300, 150, 1400)),
]


var map := ""
var clearings: Array[Vector4] = [] ## centre and radius of places without loose rocks


func _init(map_id := "relay") -> void:
	map = map_id
	Maps.build(self)


## Where a member of a team starts. The first is in the middle of the line.
func team_spawn(side: int, slot: int) -> Transform3D:
	return duel_spawns[side].translated_local(LINE_UP[slot % LINE_UP.size()])


## Pushes a ship out of anything solid, bounces it, and returns the impact speed.
## `dt` is the time since it was last checked: whatever it met on the way counts too.
func collide(ship: FlightModel, dt := STEP) -> float:
	var impact := 0.0
	var cell := solids.near_to(ship.position)
	var near := ship.stats.shape.reach + ship.velocity.length() * dt
	if cell:
		impact = _press_all(ship, ship.position - ship.velocity * dt, cell, near)
	for mover in movers:
		if mover.is_near(ship.position, near + MapMover.SLACK, time):
			impact = maxf(impact, _meet(ship, mover, dt, near))
	return impact


## Against all that stands in a cell. If they belong to something that moves, `pose` is
## where it is and `scale` its size.
func _press_all(ship: FlightModel, start: Vector3, cell: Cells.Cell, near: float, pose := Transform3D.IDENTITY, scale := 0.0) -> float:
	var impact := 0.0
	var moves := scale > 0.0
	var inverse := pose.affine_inverse() if moves else pose
	if not moves:
		scale = 1.0
	near /= scale
	for rock in cell.rocks:
		var reach := rock.radius + near
		if (inverse * ship.position).distance_squared_to(rock.position) < reach * reach:
			impact = maxf(impact, _press(ship, start, _ball_gap.bind(pose * rock.position, rock.radius * scale)))
	for block in cell.blocks:
		var local := block.inverse * (inverse * ship.position)
		if local.distance_squared_to(local.clamp(-block.half, block.half)) < near * near:
			var gap := _block_gap.bind(block)
			impact = maxf(impact, _press(ship, start, _moved_gap.bind(gap, pose, inverse, scale) if moves else gap))
	for piece in cell.pieces:
		var at := inverse * ship.position
		if at.distance_squared_to(piece.middle) < (piece.reach + near) * (piece.reach + near) and piece.gap(at).w < near:
			impact = maxf(impact, _press(ship, start, _moved_gap.bind(piece.gap, pose, inverse, scale) if moves else piece.gap))
	return impact


## Against something that moves: the same, as seen by someone riding on it.
func _meet(ship: FlightModel, mover: MapMover, dt: float, near: float) -> float:
	if not mover.settle(time, dt):
		return 0.0
	var cell := mover.solids.near_to(mover.inverse * ship.position)
	if cell == null:
		return 0.0
	var start := mover.now * (mover.back * (ship.position - ship.velocity * dt))
	var drift := mover.drift(ship.position, dt)
	var velocity := ship.velocity
	ship.velocity -= drift
	var impact := _press_all(ship, start, cell, near + drift.length() * dt, mover.now, mover.now.basis.x.length())
	if impact > 0.0:
		ship.velocity += drift
	else:
		ship.velocity = velocity
	return impact


static func _moved_gap(p: Vector3, gap: Callable, pose: Transform3D, inverse: Transform3D, scale: float) -> Vector4:
	var g: Vector4 = gap.call(inverse * p)
	var out := pose.basis * Vector3(g.x, g.y, g.z) / scale
	return Vector4(out.x, out.y, out.z, g.w * scale)


## Follows every ball that fills the ship from `start` to where it is now. If one meets
## something on the way, the ship ends up sliding along that instead. `gap` tells how far
## a place is from the thing, and the way out of it.
func _press(ship: FlightModel, start: Vector3, gap: Callable) -> float:
	const FINEST := 0.4 # metres between two looks when very close
	var impact := 0.0
	var fill := ship.stats.shape.fill
	var turned := Basis(ship.rotation)
	for n in 3: # pushed off one side, it may touch another
		var travel := ship.position - start
		var length := travel.length()
		var way := travel / length if length > 0.0001 else Vector3.ZERO
		var first := INF
		var out := Vector3.ZERO
		var depth := 0.0
		for ball in fill:
			var end := ship.position + turned * Vector3(ball.x, ball.y, ball.z)
			var g: Vector4 = gap.call(end)
			if g.w - ball.w >= length:
				continue
			var gone := 0.0
			while gone <= minf(length, first):
				g = gap.call(end - way * (length - gone))
				var clear := g.w - ball.w
				if clear < 0.0:
					var normal := Vector3(g.x, g.y, g.z)
					var deep := -clear - way.dot(normal) * (length - gone)
					if deep > 0.0005 and (gone < first or deep > depth): # else it is on its way out
						first = gone
						out = normal
						depth = deep
						break
				if gone >= length:
					break
				gone = minf(gone + maxf(clear, FINEST), length)
		if first == INF:
			break
		ship.position += out * (depth + 0.0002)
		impact = maxf(impact, _bounce(ship, out))
	return impact


static func _ball_gap(p: Vector3, middle: Vector3, radius: float) -> Vector4:
	var off := p - middle
	var far := off.length()
	var out := off / far if far > 0.001 else Vector3.UP
	return Vector4(out.x, out.y, out.z, far - radius)


static func _block_gap(p: Vector3, block: Block) -> Vector4:
	var local := block.inverse * p
	var out := local - local.clamp(-block.half, block.half)
	var far := out.length()
	if far > 0.0001:
		out /= far
	else: # inside: leave by the closest face
		var over := local.abs() - block.half
		var axis := over.max_axis_index()
		out = Vector3.ZERO
		out[axis] = 1.0 if local[axis] >= 0.0 else -1.0
		far = over[axis]
	out = block.transform.basis * out
	return Vector4(out.x, out.y, out.z, far)


## The pull of all black holes at a place, in m/s^2.
func pull(at: Vector3) -> Vector3:
	var sum := Vector3.ZERO
	for well in wells:
		var to := well.position - at
		var far := maxf(to.length(), well.radius * 0.7)
		sum += to / far * well.strength / (far * far)
	if leviathan:
		sum += leviathan.breath(at, time)
	return sum


## Metres along a ray until it ends in a black hole, or `reach`.
func well_ray(from: Vector3, direction: Vector3, reach: float, padding := 0.0) -> float:
	for well in wells:
		var to := well.position - from
		var along := to.dot(direction)
		var miss := to.length_squared() - along * along
		var radius := well.radius + padding
		if along > 0.0 and miss < radius * radius:
			reach = minf(reach, maxf(along - sqrt(radius * radius - miss), 0.0))
	return reach


## The black hole that has swallowed whatever is at a place, or null.
func swallows(at: Vector3) -> Well:
	for well in wells:
		if at.distance_squared_to(well.position) < well.radius * well.radius:
			return well
	return null


## Past the edge, a growing push sends ships back in.
func contain(ship: FlightModel, dt: float) -> void:
	var distance := ship.position.length()
	if distance > RADIUS:
		var inward := -ship.position / distance
		ship.velocity += inward * minf((distance - RADIUS) * 0.6, 260.0) * dt


## Metres along the ray until something solid, or `reach` if the way is clear. What
## moves counts where it is now.
func ray(from: Vector3, direction: Vector3, reach: float, padding := 0.0) -> float:
	var nearest := solids.ray(from, direction, reach, padding)
	for mover in movers:
		nearest = mover.ray(from, direction, nearest, padding, time)
	nearest = well_ray(from, direction, nearest, padding)
	return nearest


## The movers that something flying straight on for `seconds` might meet.
func movers_along(from: Vector3, velocity: Vector3, seconds: float) -> Array[MapMover]:
	var out: Array[MapMover] = []
	for mover in movers:
		if mover.may_cross(from, from + velocity * seconds, seconds, time):
			out.append(mover)
	return out


## Distance along a ray to a box, 0 from inside it, -1 for a miss.
static func ray_box(from: Vector3, direction: Vector3, low: Vector3, high: Vector3) -> float:
	var enter := 0.0
	var leave := INF
	for axis in 3:
		if absf(direction[axis]) < 0.0000001:
			if from[axis] < low[axis] or from[axis] > high[axis]:
				return -1.0
			continue
		var a := (low[axis] - from[axis]) / direction[axis]
		var b := (high[axis] - from[axis]) / direction[axis]
		enter = maxf(enter, minf(a, b))
		leave = minf(leave, maxf(a, b))
	return enter if enter <= leave else -1.0


func passed_gate(index: int, from: Vector3, to: Vector3) -> bool:
	var inverse := gates[index].affine_inverse()
	var a := inverse * from
	var b := inverse * to
	if a.z * b.z > 0.0 or is_equal_approx(a.z, b.z):
		return false
	var hit := a.lerp(b, a.z / (a.z - b.z))
	return Vector2(hit.x, hit.y).length() < GATE_RADIUS


func _bounce(ship: FlightModel, normal: Vector3) -> float:
	var into := -ship.velocity.dot(normal)
	if into <= 0.0:
		return 0.0
	var slide := ship.velocity + normal * into
	ship.velocity = slide * (1.0 - SCRAPE) + normal * into * BOUNCE
	return into


# Building blocks for Maps --------------------------------------------------------

## Gates face along the course unless `facing` names a direction for their number.
func add_gates(points: Array[Vector3], facing := {}) -> void:
	for i in points.size():
		var before := points[posmod(i - 1, points.size())]
		var after := points[(i + 1) % points.size()]
		var way: Vector3 = facing.get(i, (after - before).normalized())
		gates.append(Transform3D(Basis.looking_at(way, Vector3.UP if absf(way.y) < 0.99 else Vector3.BACK), points[i]))


func add_block(at: Vector3, basis: Basis, size: Vector3, kind: int) -> void:
	blocks.append(make_block(at, basis, size, kind))


func add_beacon(at: Vector3, color: Color, size: float, rate := 0.0) -> void:
	beacons.append(make_beacon(at, color, size, rate))


func add_rock(at: Vector3, radius: float, variant: int, basis := Basis.IDENTITY) -> void:
	rocks.append(make_rock(at, radius, variant, basis))


static func make_block(at: Vector3, basis: Basis, size: Vector3, kind: int) -> Block:
	var block := Block.new()
	block.transform = Transform3D(basis, at)
	block.inverse = block.transform.affine_inverse()
	block.half = size * 0.5
	block.kind = kind
	return block


func add_well(at: Vector3, radius: float, strength: float, axis: Vector3, color: Color) -> void:
	var well := Well.new()
	well.position = at
	well.radius = radius
	well.strength = strength
	well.axis = axis.normalized()
	well.color = color
	wells.append(well)


static func make_beacon(at: Vector3, color: Color, size: float, rate := 0.0) -> Beacon:
	var beacon := Beacon.new()
	beacon.position = at
	beacon.color = color
	beacon.size = size
	beacon.rate = rate
	return beacon


static func make_rock(at: Vector3, radius: float, variant: int, basis := Basis.IDENTITY) -> Rock:
	var rock := Rock.new()
	rock.position = at
	rock.radius = radius
	rock.variant = variant
	rock.basis = basis
	return rock


## Loose rocks between `near` and the edge. `flat` squeezes them toward a disc.
func scatter_rocks(world_seed: int, count: int, small := 12.0, large := 135.0, flat := 0.55, near := 250.0) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = world_seed
	var tries := 0
	var goal := rocks.size() + count
	while rocks.size() < goal and tries < 8000:
		tries += 1
		var radius := lerpf(small, large, pow(rng.randf(), 2.6))
		var direction := Vector3(rng.randfn(), rng.randfn() * flat, rng.randfn()).normalized()
		var at := direction * lerpf(near, RADIUS - 200.0, sqrt(rng.randf()))
		var variant := rng.randi_range(0, 4)
		var turned := Basis.from_euler(Vector3(rng.randf(), rng.randf(), rng.randf()) * TAU)
		if _is_clear(at, radius):
			add_rock(at, radius, variant, turned)


func _is_clear(at: Vector3, radius: float) -> bool:
	for place in [spawn, duel_spawns[0], duel_spawns[1]] as Array[Transform3D]:
		if at.distance_to(place.origin) < radius + 160.0:
			return false
	for c in clearings:
		if at.distance_to(Vector3(c.x, c.y, c.z)) < radius + c.w:
			return false
	for i in gates.size():
		var nearest := Geometry3D.get_closest_point_to_segment(at, gates[i].origin, gates[(i + 1) % gates.size()].origin)
		if nearest.distance_to(at) < radius + 55.0:
			return false
	for other in rocks:
		if other.position.distance_to(at) < other.radius + radius + 30.0:
			return false
	return true
