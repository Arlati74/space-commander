class_name Pilot
extends RefCounted
## Turns keyboard and mouse into ShipInput. The mouse moves a cursor inside a
## circle, and the ship turns toward it: further out is faster.

const DEADZONE := 0.05
const CURVE := 1.35
const PIXELS_TO_EDGE := 420.0 ## mouse travel from centre to full turn

var cursor := Vector2.ZERO ## -1..1, y down
var coupled := true
var limiter := 1.0
var settings: GameSettings


func _init(game_settings: GameSettings) -> void:
	settings = game_settings


func mouse_moved(relative: Vector2) -> void:
	cursor = (cursor + relative * settings.sensitivity / PIXELS_TO_EDGE).limit_length(1.0)


func change_limiter(amount: float) -> void:
	limiter = clampf(snappedf(limiter + amount, 0.05), 0.1, 1.0)


func reset() -> void:
	cursor = Vector2.ZERO


func sample() -> ShipInput:
	var input := ShipInput.new()
	input.thrust = Vector3(_axis(KEY_A, KEY_D), _axis(KEY_CTRL, KEY_SPACE), _axis(KEY_S, KEY_W))
	var stick := Vector2.ZERO
	var reach := cursor.length()
	if reach > DEADZONE:
		stick = cursor / reach * pow((reach - DEADZONE) / (1.0 - DEADZONE), CURVE)
	input.turn = Vector3(stick.y if settings.invert_y else -stick.y, stick.x, _axis(KEY_Q, KEY_E))
	input.boost = Input.is_physical_key_pressed(KEY_SHIFT)
	input.brake = Input.is_physical_key_pressed(KEY_X)
	input.coupled = coupled
	input.fire = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	input.limiter = limiter
	return input


static func _axis(negative: Key, positive: Key) -> float:
	return float(Input.is_physical_key_pressed(positive)) - float(Input.is_physical_key_pressed(negative))
