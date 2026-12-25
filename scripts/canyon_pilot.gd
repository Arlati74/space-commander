class_name CanyonPilot
extends RefCounted
## A simple pilot that follows the canyons, for tests and for the AIs in a race. Looks a second and a half ahead
## and picks a way round, under or over what stands there, as a person would.

const LAYERS := 7
const EVERY := 6 ## ticks between new plans: nobody thinks faster than 0.1 s

class Plan:
	var points: Array[Vector3] = [] ## the way, in whole-world metres
	var way := Vector3.FORWARD ## where to go next, as of the last `steer`
	var middles: Array[Vector3] = [] ## the canyon itself, and somewhat further
	var tight := 0.0 ## metres of air at its tightest point
	var bend := 0.0 ## the most the canyon turns in there, in radians
	var age := 0

static var _plans := {} ## flight model -> its plan
static var _road: CanyonRoad ## that `think` used last
static var _apart := PackedFloat32Array() ## what flying in each column costs: the middle is safest
static var _by := PackedInt32Array() ## for each place in turn, those it can be reached from, always 25
static var _turn := PackedFloat32Array() ## and the square of how far aside each is


static func think(land: Surface, f: FlightModel, boost: bool) -> ShipInput:
	var plan: Plan = _plans.get(f)
	if _road == null or _road.land != land:
		_road = CanyonRoad.new(land)
	if plan == null or plan.age >= EVERY or f.position.distance_to(plan.points[0] - land.shift()) > 150.0:
		if _plans.size() > 8:
			_plans.clear()
		plan = look_ahead(_road, f.position + land.shift(), f.velocity, f.forward(), plan, Solid.clock)
		_plans[f] = plan
	plan.age += 1
	return steer(land, f, plan, boost)


## The command that follows a plan. Someone `careful` only goes faster than usual where there is room for it.
static func steer(land: Surface, f: FlightModel, plan: Plan, boost: bool, careful := false) -> ShipInput:
	var speed := f.velocity.length()
	var here := f.position + land.shift()
	var goal := _along(plan.points, here, maxf(speed * (0.42 + clampf(speed - 350.0, 0.0, 350.0) * 0.0006), 85.0))
	var want := (goal - here).normalized()
	plan.way = want
	# Point past it, as the ship slides: its speed follows the nose only slowly.
	want = (want + (want - f.velocity / maxf(speed, 1.0)) * 0.7).normalized()
	var local := f.rotation.inverse() * want
	# Ease off before a sharp bend, as a person would.
	var middle := _along(plan.middles, here, maxf(speed * 0.8, 120.0))
	var later := _along(plan.middles, middle, maxf(speed * 0.9, 60.0)) - middle
	var bend := absf(Vector2(middle.x - here.x, middle.z - here.z).angle_to(Vector2(later.x, later.z)))
	var input := ShipInput.new()
	input.thrust.z = 1.0 if bend < 0.55 else 0.45
	input.boost = boost and bend < 0.4 and _straight(plan) > 0.95
	if careful:
		input.boost = input.boost and plan.bend < 0.5 and plan.tight > 30.0
		if plan.tight < 9.0: # no way through yet: gain time to find one
			input.limiter = 0.5
		var safe := 1.1 + 0.9 * smoothstep(22.0, 42.0, plan.tight) * (1.0 - smoothstep(0.3, 0.7, plan.bend))
		if speed > f.stats.cruise_speed * safe: # too fast for what comes
			input.thrust.z = 0.4
			input.boost = false
	input.turn.y = clampf(atan2(local.x, -local.z) * 3.5, -1, 1)
	input.turn.x = clampf(atan2(local.y, -local.z) * 3.5, -1, 1)
	input.turn.z = clampf((f.rotation * Vector3.RIGHT).y * 2.0, -1, 1)
	return input


## How straight the plan is, 1 for a line.
static func _straight(plan: Plan) -> float:
	var least := 1.0
	for n in range(1, 5):
		least = minf(least, (plan.points[n] - plan.points[n - 1]).normalized().dot((plan.points[n + 1] - plan.points[n]).normalized()))
	return least


## The first point on a way that is so far from a place, seen from the part nearest to it.
static func _along(way: Array[Vector3], from: Vector3, far: float) -> Vector3:
	for n in range(1, way.size()):
		var next := way[n]
		if next.distance_to(from) >= far and (next - from).dot(next - way[n - 1]) > 0.0:
			var last := way[n - 1]
			var a := last.distance_to(from)
			return last.lerp(next, clampf((far - a) / maxf(next.distance_to(from) - a, 1.0), 0.0, 1.0))
	return way[-1]


## Finds the cheapest way through the places along the road, layer by layer. It takes some
## milliseconds, and may run on another thread if nobody else uses the road and its land meanwhile.
static func look_ahead(road: CanyonRoad, position: Vector3, velocity: Vector3, forward: Vector3, before: Plan, clock: float) -> Plan:
	const WIDE := 9
	const COUNT := CanyonRoad.PLACES
	if _by.is_empty():
		_learn()
	var speed := velocity.length()
	var stops := clampi(roundi(speed * 0.24 / CanyonRoad.APART), 3, 8) # from one layer to the next
	var step := stops * CanyonRoad.APART
	var stop := road.find(position, velocity if speed > 40.0 else forward)
	var hard := maxf(speed / 320.0, 1.0)
	var turning := 45.0 * hard / (step * step)
	var layers: Array[CanyonRoad.Stop] = []
	var came: Array[PackedInt32Array] = []
	var rooms: Array[PackedFloat32Array] = []
	var costs := PackedFloat32Array()
	var plan := Plan.new()
	plan.middles.append(stop.at)
	for layer in LAYERS:
		var room := PackedFloat32Array()
		room.resize(COUNT)
		room.fill(CanyonRoad.ROOMY)
		var early := room # the same, but only for the first half of the way to this layer
		var cars: Array[Surface.Obstacle] = []
		for look in stops:
			stop = road.after(stop)
			for n in COUNT:
				room[n] = minf(room[n], stop.room[n])
			# Moving things are judged by where they will be on arrival.
			var time := clock + stop.at.distance_to(position) / maxf(speed, 100.0)
			if look == 0:
				cars = road.land.passing(stop.at - road.land.shift(), clock)
			road.crowd(stop, room, time, cars)
			if look == (stops - 1) / 2:
				early = room.duplicate()
		plan.middles.append(stop.at)
		var now := PackedFloat32Array()
		now.resize(COUNT)
		var from := PackedInt32Array()
		from.resize(COUNT)
		var places := stop.places
		var steady := before != null and layer < LAYERS - 2 # no dithering between left and right
		var meant := _along(before.points, position, places[COUNT / 2].distance_to(position)) if steady else Vector3.ZERO
		if layer > 0: # going aside, one still has to get past what stands there
			for n in COUNT:
				if early[n] < 30.0:
					costs[n] += (30.0 - early[n]) * (30.0 - early[n]) * 0.15 + (1500.0 if early[n] < 13.0 else 0.0)
		for n in COUNT:
			var tight := room[n]
			var cost := _apart[n % WIDE] + absf(CanyonRoad.UP[n / WIDE] - 70.0) * 0.05
			if tight < 30.0:
				cost += (30.0 - tight) * (30.0 - tight) * 0.15
			if steady:
				cost += minf(meant.distance_to(places[n]), 60.0) * 0.8
			var best := INF
			var by := n
			if tight < 13.0:
				cost += 1500.0
			if layer == 0: # how far off where the ship is going anyway
				var there := position + velocity.normalized() * (places[n] - position).length()
				best = pow(there.distance_to(places[n]) / step, 2.0) * 160.0 * hard
			elif tight < 0.0: # inside something: how one got there makes no difference
				best = costs[n]
			else:
				for k in range(n * 25, n * 25 + 25):
					var total := costs[_by[k]] + _turn[k] * turning
					if total < best:
						best = total
						by = _by[k]
			now[n] = best + cost
			from[n] = by
		costs = now
		layers.append(stop)
		came.append(from)
		rooms.append(room)
	var at := 0
	for n in COUNT:
		if costs[n] < costs[at]:
			at = n
	plan.tight = CanyonRoad.ROOMY
	for layer in range(LAYERS - 1, -1, -1):
		plan.points.push_front(layers[layer].places[at])
		plan.tight = minf(plan.tight, rooms[layer][at])
		at = came[layer][at]
	plan.points.push_front(position)
	for n in 4: # for bends further on
		for look in stops:
			stop = road.after(stop)
		plan.middles.append(stop.at)
	for n in range(2, plan.middles.size()):
		plan.bend = maxf(plan.bend, (plan.middles[n] - plan.middles[n - 1]).angle_to(plan.middles[1] - plan.middles[0]))
	return plan


## Which places lead to which: up to two steps aside and up or down.
static func _learn() -> void:
	var by := PackedInt32Array()
	var turn := PackedFloat32Array()
	for row in CanyonRoad.UP.size():
		for column in CanyonRoad.ASIDE.size():
			for y in range(row - 2, row + 3):
				for x in range(column - 2, column + 3):
					var from_row := clampi(y, 0, CanyonRoad.UP.size() - 1)
					var from_column := clampi(x, 0, CanyonRoad.ASIDE.size() - 1)
					by.append(from_row * CanyonRoad.ASIDE.size() + from_column)
					turn.append(Vector2(CanyonRoad.ASIDE[column] - CanyonRoad.ASIDE[from_column], CanyonRoad.UP[row] - CanyonRoad.UP[from_row]).length_squared())
	_turn = turn
	var apart := PackedFloat32Array()
	for aside in CanyonRoad.ASIDE:
		apart.append(pow(aside / 88.0, 2.0) * 12.0)
	_apart = apart
	_by = by # last, so that nobody finds it half done
