extends RefCounted
## A simple pilot that follows the canyons, for tests. Looks for the way through
## obstacles as a person would: straight on if it can, round or under if it must.

const ASIDE: Array[float] = [0.0, 25.0, -25.0, 50.0, -50.0, 75.0, -75.0]
const UP: Array[float] = [65.0, 40.0, 95.0, 130.0, 175.0, 220.0]


static func think(land: Surface, f: FlightModel, boost: bool) -> ShipInput:
	var speed := f.velocity.length()
	var middle := land.canyon_ahead(f.position, f.forward(), maxf(speed * 0.8, 120.0))
	var goal := _way_through(land, f, middle, speed)
	var local := f.rotation.inverse() * (goal - f.position).normalized()
	# Ease off before a sharp bend, as a person would.
	var later := land.canyon_ahead(goal, goal - f.position, speed * 0.9) - goal
	var bend := absf(Vector2(goal.x - f.position.x, goal.z - f.position.z).angle_to(Vector2(later.x, later.z)))
	var input := ShipInput.new()
	input.thrust.z = 1.0 if bend < 0.55 else 0.45
	input.boost = boost and bend < 0.4
	input.turn.y = clampf(atan2(local.x, -local.z) * 3.5, -1, 1)
	input.turn.x = clampf(atan2(local.y, -local.z) * 3.5, -1, 1)
	input.turn.z = clampf((f.rotation * Vector3.RIGHT).y * 2.0, -1, 1)
	return input


static func _way_through(land: Surface, f: FlightModel, middle: Vector3, speed: float) -> Vector3:
	var ahead := middle - f.position
	var right := Vector3(-ahead.z, 0, ahead.x).normalized()
	var things: Array[Surface.Obstacle] = []
	for o in land.near(f.position + ahead * 0.5) + land.near(middle):
		var to := o.at - land.shift() - f.position
		if o not in things and to.length() < speed * 1.7 + o.reach:
			things.append(o)
	var best := middle + Vector3(0, 65, 0)
	var least := INF
	for up in UP:
		for aside in ASIDE:
			var goal := middle + right * aside + Vector3(0, up, 0)
			var cost := absf(aside) * 0.25 + absf(up - 65.0) * 0.3
			var way := (goal - f.position).normalized()
			cost += way.distance_to(f.velocity / maxf(speed, 1.0)) * 40.0
			if things or aside != 0.0:
				var tight := 40.0
				var from := speed * 0.1
				while from < minf(speed * 1.5, ahead.length() * 1.3):
					var p := f.position + way * from
					for o in things:
						var place := p - (o.at - land.shift())
						if place.length() - o.reach < tight:
							for part in o.parts:
								if part.hard:
									tight = minf(tight, part.gap(place).w)
					from += 22.0
				if aside != 0.0:
					tight = minf(tight, land.above_ground(goal))
				cost += maxf(0.0, 32.0 - tight) * 12.0
			if cost < least:
				least = cost
				best = goal
			if things.is_empty():
				return best
	return best
