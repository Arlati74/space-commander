class_name Arena
extends RefCounted
## The solid things in the arena and the course through them. Data only, built
## from a fixed seed, so every player gets the same map.

const RADIUS := 2600.0
const GATE_RADIUS := 38.0
const BOUNCE := 0.35
const SCRAPE := 0.12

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


func _init(world_seed := 2026) -> void:
	_build_gates()
	_build_station(Vector3(0, 40, -300))
	_build_rocks(world_seed)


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


func _build_gates() -> void:
	var points: Array[Vector3] = [
		Vector3(0, 0, 1050), Vector3(260, 60, 620), Vector3(700, 240, 200),
		Vector3(820, 80, -420), Vector3(420, -120, -900), Vector3(0, 40, -640),
		Vector3(0, 40, 60), Vector3(-460, -160, 320), Vector3(-880, 60, -60),
		Vector3(-760, 260, 560), Vector3(-320, 120, 960),
	]
	for i in points.size():
		var before := points[posmod(i - 1, points.size())]
		var after := points[(i + 1) % points.size()]
		var along := (after - before).normalized()
		if i == 5 or i == 6: # the pair either side of the station ring
			along = Vector3(0, 0, 1)
		gates.append(Transform3D(Basis.looking_at(along), points[i]))


func _build_station(center: Vector3) -> void:
	# A broken relay ring: fly through the middle, or through the gap in it.
	var segments := 16
	var ring := 150.0
	for i in segments:
		if i == 3 or i == 4:
			continue
		var angle := TAU * i / segments
		var basis := Basis(Vector3.BACK, angle)
		var out := basis * Vector3.RIGHT
		_block(center + out * ring, basis, Vector3(26, 56, 60), 0)
		_block(center + out * (ring - 14.5), basis, Vector3(3, 40, 10), 2)
		if i % 2 == 0:
			_block(center + out * (ring + 17), basis, Vector3(8, 30, 84), 1)
	for side: float in [-1.0, 1.0]:
		var spine := center + Vector3(side * 235, 0, 0)
		_block(spine, Basis.IDENTITY, Vector3(34, 34, 230), 0)
		_block(spine + Vector3(0, 0, 60), Basis.IDENTITY, Vector3(10, 190, 34), 1)
		_block(spine + Vector3(0, 0, -122), Basis.IDENTITY, Vector3(20, 20, 14), 2)
		_block(center + Vector3(side * 191, 0, 0), Basis.IDENTITY, Vector3(56, 12, 16), 1)


func _block(at: Vector3, basis: Basis, size: Vector3, kind: int) -> void:
	var block := Block.new()
	block.transform = Transform3D(basis, at)
	block.inverse = block.transform.affine_inverse()
	block.half = size * 0.5
	block.kind = kind
	blocks.append(block)


func _build_rocks(world_seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = world_seed
	var tries := 0
	while rocks.size() < 110 and tries < 5000:
		tries += 1
		var rock := Rock.new()
		rock.radius = lerpf(12.0, 135.0, pow(rng.randf(), 2.6))
		var direction := Vector3(rng.randfn(), rng.randfn() * 0.55, rng.randfn()).normalized()
		rock.position = direction * lerpf(250.0, RADIUS - 200.0, sqrt(rng.randf()))
		rock.variant = rng.randi_range(0, 4)
		rock.basis = Basis.from_euler(Vector3(rng.randf(), rng.randf(), rng.randf()) * TAU)
		if _is_clear(rock):
			rocks.append(rock)


func _is_clear(rock: Rock) -> bool:
	if rock.position.distance_to(spawn.origin) < rock.radius + 160.0:
		return false
	var a_side := duel_spawns[0].origin
	var b_side := duel_spawns[1].origin
	if Geometry3D.get_closest_point_to_segment(rock.position, a_side, b_side).distance_to(rock.position) < rock.radius + 70.0:
		return false
	if rock.position.distance_to(Vector3(0, 40, -300)) < rock.radius + 430.0:
		return false
	for i in gates.size():
		var a := gates[i].origin
		var b := gates[(i + 1) % gates.size()].origin
		var nearest := Geometry3D.get_closest_point_to_segment(rock.position, a, b)
		if nearest.distance_to(rock.position) < rock.radius + 55.0:
			return false
	for other in rocks:
		if other.position.distance_to(rock.position) < other.radius + rock.radius + 30.0:
			return false
	return true
