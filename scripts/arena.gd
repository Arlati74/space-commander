class_name Arena
extends RefCounted
## The solid things on a map and the course through them. Data only, built from a
## fixed seed, so every player gets the same map. Maps says what goes where.

const RADIUS := 2600.0
const GATE_RADIUS := 38.0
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

var rocks: Array[Rock] = []
var blocks: Array[Block] = []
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
func collide(ship: FlightModel) -> float:
	var impact := 0.0
	var radius := ship.stats.collision_radius
	for rock in rocks:
		var offset := ship.position - rock.position
		var reach := rock.radius + radius
		if offset.length_squared() < reach * reach:
			var distance := offset.length()
			var normal := offset / distance if distance > 0.001 else Vector3.UP
			ship.position = rock.position + normal * reach
			impact = maxf(impact, _bounce(ship, normal))
	for block in blocks:
		var local := block.inverse * ship.position
		var nearest := local.clamp(-block.half, block.half)
		var gap := local - nearest
		if gap.length_squared() >= radius * radius:
			continue
		var normal_local: Vector3
		if gap.length_squared() > 0.000001:
			normal_local = gap.normalized()
			local = nearest + normal_local * radius
		else: # the centre is inside: leave by the closest face
			var depth := block.half - local.abs()
			var axis := depth.min_axis_index()
			normal_local = Vector3.ZERO
			normal_local[axis] = 1.0 if local[axis] >= 0.0 else -1.0
			local[axis] = normal_local[axis] * (block.half[axis] + radius)
		ship.position = block.transform * local
		impact = maxf(impact, _bounce(ship, block.transform.basis * normal_local))
	return impact


## Past the edge, a growing push sends ships back in.
func contain(ship: FlightModel, dt: float) -> void:
	var distance := ship.position.length()
	if distance > RADIUS:
		var inward := -ship.position / distance
		ship.velocity += inward * minf((distance - RADIUS) * 0.6, 260.0) * dt


## Metres along the ray until something solid, or `reach` if the way is clear.
func ray(from: Vector3, direction: Vector3, reach: float, padding := 0.0) -> float:
	var nearest := reach
	for rock in rocks:
		var to := rock.position - from
		var along := to.dot(direction)
		var radius := rock.radius + padding
		if along < -radius or along - radius > nearest:
			continue
		var miss := to.length_squared() - along * along
		if miss < radius * radius:
			var hit := along - sqrt(radius * radius - miss)
			if hit > 0.0:
				nearest = minf(nearest, hit)
			elif along > 0.0:
				return 0.0
	for block in blocks:
		var half := block.half + Vector3.ONE * padding
		var hit := ray_box(block.inverse * from, block.inverse.basis * direction, -half, half)
		if hit >= 0.0:
			nearest = minf(nearest, hit)
	return nearest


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
		gates.append(Transform3D(Basis.looking_at(facing.get(i, (after - before).normalized())), points[i]))


func add_block(at: Vector3, basis: Basis, size: Vector3, kind: int) -> void:
	var block := Block.new()
	block.transform = Transform3D(basis, at)
	block.inverse = block.transform.affine_inverse()
	block.half = size * 0.5
	block.kind = kind
	blocks.append(block)


func add_rock(at: Vector3, radius: float, variant: int, basis := Basis.IDENTITY) -> void:
	var rock := Rock.new()
	rock.position = at
	rock.radius = radius
	rock.variant = variant
	rock.basis = basis
	rocks.append(rock)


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
