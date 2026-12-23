extends RefCounted
## A simple pilot that follows the canyons, for tests.


static func think(land: Surface, f: FlightModel, boost: bool) -> ShipInput:
	var speed := f.velocity.length()
	var goal := land.canyon_ahead(f.position, f.forward(), maxf(speed * 0.8, 120.0)) + Vector3(0, 65, 0)
	var way := (goal - f.position).normalized()
	for o in land.near(f.position + way * 350.0):
		var to := o.at - land.shift() - f.position
		var ahead := to.dot(way)
		if o.radius <= 0.0 or ahead < 0.0 or ahead > speed * 1.6:
			continue
		var side := Vector3(to.x, 0, to.z) - Vector3(way.x, 0, way.z) * ahead
		var room := o.radius + 26.0
		if side.length() < room:
			goal -= side.normalized() * (room - side.length() + 10.0) * 1.5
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
