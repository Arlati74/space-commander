class_name CanyonPilot
extends RefCounted
## A simple pilot that follows the canyons, for tests and for the AIs in a race. Looks a second and a half ahead
## and picks a way round, under or over what stands there, as a person would.

const ASIDE: Array[float] = [-88.0, -66.0, -44.0, -22.0, 0.0, 22.0, 44.0, 66.0, 88.0]
const UP: Array[float] = [30.0, 50.0, 70.0, 92.0, 115.0, 140.0, 170.0, 205.0]
const LAYERS := 7
const LOOKS := 3 ## places checked between one layer and the next
const EVERY := 6 ## ticks between new plans: nobody thinks faster than 0.1 s

class Plan:
	var points: Array[Vector3] = [] ## the way, in whole-world metres
	var age := 0

static var _plans := {} ## flight model -> its plan


static func think(land: Surface, f: FlightModel, boost: bool) -> ShipInput:
	var speed := f.velocity.length()
	var plan: Plan = _plans.get(f)
	if plan == null or plan.age >= EVERY or f.position.distance_to(plan.points[0] - land.shift()) > 150.0:
		if _plans.size() > 8:
			_plans.clear()
		plan = look_ahead(land, f.position, f.velocity, f.forward(), plan, Solid.clock)
		_plans[f] = plan
	plan.age += 1
	return steer(land, f, plan, boost)


## The command that follows a plan.
static func steer(land: Surface, f: FlightModel, plan: Plan, boost: bool) -> ShipInput:
	var speed := f.velocity.length()
	var goal := _along(plan, f.position + land.shift(), maxf(speed * (0.42 + clampf(speed - 350.0, 0.0, 350.0) * 0.0006), 85.0)) - land.shift()
	var want := (goal - f.position).normalized()
	# Point past it, as the ship slides: its speed follows the nose only slowly.
	want = (want + (want - f.velocity / maxf(speed, 1.0)) * 0.7).normalized()
	var local := f.rotation.inverse() * want
	# Ease off before a sharp bend, as a person would.
	var middle := land.canyon_ahead(f.position, f.forward(), maxf(speed * 0.8, 120.0))
	var later := land.canyon_ahead(middle, middle - f.position, speed * 0.9) - middle
	var bend := absf(Vector2(middle.x - f.position.x, middle.z - f.position.z).angle_to(Vector2(later.x, later.z)))
	var input := ShipInput.new()
	input.thrust.z = 1.0 if bend < 0.55 else 0.45
	input.boost = boost and bend < 0.4 and _straight(plan) > 0.95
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


## The point on the plan that is so far ahead of a place.
static func _along(plan: Plan, from: Vector3, far: float) -> Vector3:
	for n in range(1, plan.points.size()):
		var next := plan.points[n]
		if next.distance_to(from) >= far:
			var last := plan.points[n - 1]
			var a := last.distance_to(from)
			return last.lerp(next, clampf((far - a) / maxf(next.distance_to(from) - a, 1.0), 0.0, 1.0))
	return plan.points[-1]


## Finds the cheapest way through a grid of places across the canyon, layer by layer.
## It takes some milliseconds, and may run on another thread if nobody else uses `land` meanwhile.
static func look_ahead(land: Surface, position: Vector3, velocity: Vector3, forward: Vector3, before: Plan, clock: float) -> Plan:
	var speed := velocity.length()
	var step := clampf(speed * 0.24, 50.0, 150.0)
	var things: Array[Surface.Obstacle] = []
	var middle := land.canyon_ahead(position, velocity if speed > 40.0 else forward, 1.0)
	var heading := velocity if speed > 40.0 else forward
	var count := ASIDE.size() * UP.size()
	var layers: Array[PackedVector3Array] = []
	var came: Array[PackedInt32Array] = []
	var costs := PackedFloat32Array()
	for layer in LAYERS:
		var tight := PackedFloat32Array()
		tight.resize(count)
		tight.fill(60.0)
		var places := PackedVector3Array()
		for look in LOOKS:
			var next := land.canyon_ahead(middle, heading, step / LOOKS)
			heading = next - middle
			middle = next
			# Moving things are judged by where they will be on arrival.
			var time := clock + middle.distance_to(position) / maxf(speed, 100.0)
			for o in land.near(middle):
				if o not in things:
					things.append(o)
			var along := Vector3(heading.x, 0, heading.z).normalized()
			var right := Vector3(-along.z, 0, along.x)
			places.clear()
			var ground := PackedFloat32Array()
			for aside in ASIDE:
				var p := middle + right * aside
				ground.append(land.ground(p.x, p.z).w)
			for up in UP:
				for aside in ASIDE:
					places.append(middle + right * aside + Vector3(0, up, 0))
			for n in count:
				tight[n] = minf(tight[n], land.free_at(places[n], ground[n % ASIDE.size()]))
			for o in things:
				var foot := o.at - land.shift()
				if absf((foot - middle).dot(along)) > o.reach + 40.0:
					continue
				for part in o.parts:
					var size := part.box.length() if part.box != Vector3.ZERO else maxf(part.ra, part.rb)
					var a := (part.a + foot - middle).dot(along)
					var b := (part.b + foot - middle).dot(along)
					if part.hard and minf(a, b) < size + 25.0 and maxf(a, b) > -size - 25.0:
						for n in count:
							if tight[n] > 0.0:
								tight[n] = minf(tight[n], part.gap_at(places[n] - foot, time).w)
		var now := PackedFloat32Array()
		var from := PackedInt32Array()
		var meant := _along(before, position + land.shift(), places[count / 2].distance_to(position)) - land.shift() if before else Vector3.INF
		for n in count:
			var column := n % ASIDE.size()
			var row := n / ASIDE.size()
			var cost := absf(ASIDE[column]) * 0.03 + absf(UP[row] - 70.0) * 0.05 + pow(maxf(30.0 - tight[n], 0.0), 2.0) * 0.15
			if before and layer < LAYERS - 2: # no dithering between left and right
				cost += minf(meant.distance_to(places[n]), 60.0) * 0.8
			if tight[n] < 13.0:
				cost += 1500.0
			var best := INF
			var by := 0
			if layer == 0: # how far off where the ship is going anyway
				var there := position + velocity.normalized() * (places[n] - position).length()
				best = pow(there.distance_to(places[n]) / step, 2.0) * 160.0 * maxf(speed / 320.0, 1.0)
			else:
				for y in range(maxi(row - 2, 0), mini(row + 3, UP.size())):
					for x in range(maxi(column - 2, 0), mini(column + 3, ASIDE.size())):
						var way := Vector2(ASIDE[column] - ASIDE[x], UP[row] - UP[y]) / step
						var total := costs[y * ASIDE.size() + x] + way.length_squared() * 45.0 * maxf(speed / 320.0, 1.0)
						if total < best:
							best = total
							by = y * ASIDE.size() + x
			now.append(best + cost)
			from.append(by)
		costs = now
		layers.append(places.duplicate())
		came.append(from)
	var plan := Plan.new()
	var at := 0
	for n in count:
		if costs[n] < costs[at]:
			at = n
	for layer in range(LAYERS - 1, -1, -1):
		plan.points.push_front(layers[layer][at] + land.shift())
		at = came[layer][at]
	plan.points.push_front(position + land.shift())
	return plan
