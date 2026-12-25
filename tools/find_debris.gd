extends SceneTree
## Finds ways for the debris of EVENT HORIZON on which nothing drifts through anything
## else, and prints them for Horizon.CHOSEN.
## godot --headless --path . -s tools/find_debris.gd

const LOOKS := 240 ## one a second
const WANTED := 58


func _initialize() -> void:
	var a := Arena.new("horizon")
	var taken: Array[Array] = [] # places over time, and the radius
	var chosen: Array[int] = []
	for n in WANTED:
		for attempt in 400:
			var fall := Horizon.make_fall(a, n, n * 1000 + attempt)
			var way := PackedVector3Array()
			for k in LOOKS:
				way.append(fall.pose(Horizon.PERIOD * k / LOOKS).origin)
			if _is_free(a, way, fall.reach, taken):
				taken.append([way, fall.reach])
				chosen.append(n * 1000 + attempt)
				break
	print(chosen.size(), " of ", WANTED, "\n", chosen)
	quit()


func _is_free(a: Arena, way: PackedVector3Array, reach: float, taken: Array[Array]) -> bool:
	for k in way.size():
		var p := way[k]
		if p.distance_to(a.wells[0].position) < 170.0:
			continue # so close to the hole that it no longer matters
		if p.distance_to(a.wells[1].position) < 300.0:
			return false
		if p.distance_to(Horizon.half_turn(p)) < reach * 2.0 + 10.0:
			return false # it would meet its own twin
		for q: Vector3 in [p, Horizon.half_turn(p)]:
			if q.distance_to(q.clamp(Vector3(-272, -125, -45), Vector3(272, 125, 45))) < reach + 12.0:
				return false
			for gate in a.gates:
				if q.distance_to(gate.origin) < reach + Arena.GATE_RADIUS + 8.0:
					return false
			if k == 0: # where the course is open when a flight begins
				for g in a.gates.size():
					if Geometry3D.get_closest_point_to_segment(q, a.gates[g].origin, a.gates[(g + 1) % a.gates.size()].origin).distance_to(q) < reach + 20.0:
						return false
		for other in taken:
			var near: float = reach + other[1] + 10.0
			var there: Vector3 = other[0][k]
			if p.distance_squared_to(there) < near * near or p.distance_squared_to(Horizon.half_turn(there)) < near * near:
				return false
	return true
