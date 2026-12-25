class_name FlightModel
extends RefCounted
## 6DOF flight with momentum. It has no nodes and reads no globals: the same
## state and inputs give the same result, which network prediction will rely on.

var stats: ShipStats
var position := Vector3.ZERO
var velocity := Vector3.ZERO
var rotation := Quaternion.IDENTITY
var turn_velocity := Vector3.ZERO ## local axes, rad/s
var boost_level := 1.0
var boost_locked := false
var pull := Vector3.ZERO ## m/s^2 from black holes; set before every step

# Results of the last step, for the HUD and effects.
var boosting := false
var acceleration := Vector3.ZERO ## local axes, thrusters only


func _init(ship_stats: ShipStats) -> void:
	stats = ship_stats


func step(input: ShipInput, dt: float) -> void:
	_step_boost(input, dt)
	_step_turn(input, dt)
	_step_thrust(input, dt)
	position += velocity * dt


func speed_limit(input: ShipInput) -> float:
	return stats.boost_speed if boosting else stats.cruise_speed * clampf(input.limiter, 0.0, 1.0)


## Pitch, yaw and roll in degrees per second. Boost speeds all three up alike.
func turn_rate() -> Vector3:
	return stats.turn_rate * (stats.boost_turn_scale if boosting else 1.0)


func turn_accel() -> Vector3:
	return stats.turn_accel * (stats.boost_turn_scale if boosting else 1.0)


func forward() -> Vector3:
	return rotation * Vector3.FORWARD


## How far the hull goes from the ship's middle in a direction of the world.
func extent(way: Vector3) -> float:
	return stats.shape.extent(rotation.inverse() * way)


func _step_boost(input: ShipInput, dt: float) -> void:
	if boost_locked and boost_level >= stats.boost_restart_level:
		boost_locked = false
	var used := input.brake or input.thrust.length_squared() > 0.01 or input.turn.length_squared() > 0.01
	boosting = input.boost and not boost_locked and used
	if boosting:
		boost_level = maxf(boost_level - dt / stats.boost_seconds, 0.0)
		if boost_level <= 0.0:
			boost_locked = true
	else:
		boost_level = minf(boost_level + dt / stats.boost_refill_seconds, 1.0)


func _step_turn(input: ShipInput, dt: float) -> void:
	var command := input.turn.clamp(-Vector3.ONE, Vector3.ONE)
	# Godot's positive rotations are pitch up, yaw left and roll left.
	var target := Vector3(command.x, -command.y, -command.z) * turn_rate() * (PI / 180.0)
	var change := turn_accel() * (PI / 180.0) * dt
	for axis in 3:
		turn_velocity[axis] = move_toward(turn_velocity[axis], target[axis], change[axis])
	var angle := turn_velocity.length() * dt
	if angle > 0.000001:
		rotation = (rotation * Quaternion(turn_velocity.normalized(), angle)).normalized()


func _step_thrust(input: ShipInput, dt: float) -> void:
	var command := input.thrust.limit_length(1.0)
	command.z = -command.z # forward is -Z
	var scale := stats.boost_accel_scale if boosting else 1.0
	var high := Vector3(stats.accel_strafe, stats.accel_up, stats.accel_retro) * scale
	var low := Vector3(-stats.accel_strafe, -stats.accel_down, -stats.accel_forward) * scale
	var limit := speed_limit(input)
	var old_speed := velocity.length()

	if input.brake or input.coupled:
		# A black hole's pull is made up for too, but it takes the same thrusters:
		# close enough, they are not strong enough.
		velocity += pull * dt
		# The flight computer fires whichever thrusters bring the real velocity to
		# the commanded one. They are finite, so hard turns still slide.
		var target := Vector3.ZERO if input.brake else command * limit
		var local := rotation.inverse() * velocity
		acceleration = ((target - local) / dt).clamp(low, high)
		velocity += rotation * acceleration * dt
	else:
		acceleration = Vector3.ZERO
		for axis in 3:
			acceleration[axis] = command[axis] * (high[axis] if command[axis] > 0.0 else -low[axis])
		# Thrust can redirect momentum but cannot add speed past the limit.
		velocity = (velocity + rotation * acceleration * dt).limit_length(maxf(old_speed, limit))
		# Falling can, though. Above, the flight computer holds the ship up by itself.
		velocity += (Vector3.DOWN * stats.gravity + pull) * dt
