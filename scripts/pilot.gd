class_name Pilot
extends RefCounted
## Turns the player's controls into ShipInput. The mouse moves a cursor inside
## a circle, and the ship turns toward it: further out is faster. A controller
## stick is that cursor directly.

const MOUSE_CURVE := 1.1
const STICK_CURVE := 1.5
const MOUSE_GIMBAL := 0.707 ## a mouse aims finely, so its guns lock within half the area
const PIXELS_TO_EDGE := 420.0 ## mouse travel from centre to full turn
const THROTTLE_SPEED := 1.3 ## how fast a set throttle moves, per second

var cursor := Vector2.ZERO ## -1..1, y down
var coupled := true
var limiter := 1.0
var target := -1 ## the enemy picked by hand, or -1
var throttle := 0.0 ## only used when the throttle stays where it is put
var settings: GameSettings
var controls: Controls


func _init(game_settings: GameSettings, game_controls: Controls) -> void:
	settings = game_settings
	controls = game_controls


func mouse_moved(relative: Vector2) -> void:
	cursor = (cursor + relative * settings.sensitivity / PIXELS_TO_EDGE).limit_length(1.0)


func change_limiter(amount: float) -> void:
	limiter = clampf(snappedf(limiter + amount, 0.05), 0.1, 1.0)


func reset() -> void:
	cursor = Vector2.ZERO
	throttle = 0.0
	target = -1


func throttle_stays() -> bool:
	return settings.set_throttle if controls.using_pad else settings.key_throttle


func sample(dt: float) -> ShipInput:
	var input := ShipInput.new()
	input.brake = controls.held("brake")
	var ahead := controls.axis("back", "forward")
	if throttle_stays():
		throttle = 0.0 if input.brake else clampf(throttle + ahead * THROTTLE_SPEED * dt, -0.5, 1.0)
		ahead = 0.0 if absf(throttle) < 0.04 else throttle
	input.thrust = Vector3(controls.axis("left", "right"), controls.axis("down", "up"), ahead)
	var turn: Vector2
	var inverted := settings.invert_y
	if controls.using_pad:
		cursor = controls.stick("yaw_left", "yaw_right", "pitch_up", "pitch_down")
		inverted = settings.invert_stick
		turn = _curve(cursor, 0.0, STICK_CURVE) * settings.stick_sensitivity
	else:
		turn = _curve(cursor, settings.mouse_deadzone, MOUSE_CURVE)
	var roll := controls.axis("roll_left", "roll_right")
	if not controls.using_pad:
		if settings.mouse_rolls:
			roll += turn.x
			turn.x = 0.0
		turn.x += controls.keys("yaw_left", "yaw_right")
	input.turn = Vector3(turn.y if inverted else -turn.y, turn.x, roll)
	input.turn = input.turn.clamp(-Vector3.ONE, Vector3.ONE)
	input.gimbal = 1.0 if controls.using_pad else MOUSE_GIMBAL
	input.boost = controls.held("boost")
	input.coupled = coupled
	input.fire = controls.held("fire")
	input.limiter = limiter
	return input


static func _curve(at: Vector2, deadzone: float, power: float) -> Vector2:
	var reach := at.length()
	if reach <= deadzone or reach == 0.0:
		return Vector2.ZERO
	return at / reach * pow((reach - deadzone) / (1.0 - deadzone), power)
