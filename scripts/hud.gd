class_name Hud
extends Control
## Flight instruments, drawn pixel by pixel at the game's own resolution.

const ICE := Color("8ff0dc")
const DIM := Color("2a8f94")
const WARN := Color("ff8a2b")
const WHITE := Color("f2f9fb")
const BACK := Color(0.02, 0.05, 0.09, 0.6)
const STICK_RADIUS := 62.0

var ship: FlightModel
var input := ShipInput.new()
var pilot: Pilot
var camera: Camera3D
var inside := true
var ship_transform := Transform3D.IDENTITY
var gate_position := Vector3.ZERO
var gate_index := 0
var gate_count := 0
var lap_time := -1.0
var best_lap := 0.0
var show_fps := false
var show_help := true

var _toast := ""
var _toast_left := 0.0


func toast(text: String, seconds := 1.6) -> void:
	_toast = text
	_toast_left = seconds


func _process(delta: float) -> void:
	_toast_left -= delta
	queue_redraw()


func _draw() -> void:
	if ship == null or camera == null:
		return
	var mid := (size * 0.5).floor()
	_gate_marker()
	_velocity_marker()
	_reticle(mid)
	_speed(Vector2(mid.x - 150, mid.y))
	_boost(Vector2(mid.x + 150, mid.y))
	_status(Vector2(mid.x, size.y - 36))
	_lap()
	if ship.position.length() > Arena.RADIUS and fmod(Time.get_ticks_msec() / 1000.0, 0.6) < 0.4:
		_text(Vector2(mid.x, 44), "LEAVING ARENA - TURN BACK", WARN, 0.5)
	if _toast_left > 0.0:
		_text(Vector2(mid.x, mid.y - 86), _toast, WHITE, 0.5)
	if show_fps:
		_text(Vector2(size.x - 6, 6), "%d FPS" % Engine.get_frames_per_second(), DIM, 1.0)
	if show_help:
		_help()


func _text(at: Vector2, text: String, color: Color, align := 0.0, big := 1) -> void:
	PixelFont.draw(self, at + Vector2.ONE * big, text, Color(0.01, 0.02, 0.05, 0.85), align, big)
	PixelFont.draw(self, at, text, color, align, big)


func _bar(x: float, y: float, w: float, h: float, color: Color) -> void:
	draw_rect(Rect2(roundf(x), roundf(y), roundf(w), roundf(h)), color)


func _dots(from: Vector2, to: Vector2, color: Color, gap := 4.0) -> void:
	var length := from.distance_to(to)
	var d := gap
	while d < length:
		var p := from.lerp(to, d / length).round()
		_bar(p.x, p.y, 1, 1, color)
		d += gap


func _reticle(mid: Vector2) -> void:
	# Where the nose points. In chase view that is not the screen centre.
	var nose := mid
	if not inside:
		var ahead := ship_transform.origin - ship_transform.basis.z * 700.0
		if camera.is_position_behind(ahead):
			return
		nose = camera.unproject_position(ahead).round()
	for s: float in [-1.0, 1.0]:
		_bar(nose.x + s * 7 - (3 if s < 0 else 0), nose.y, 4, 1, ICE)
		_bar(nose.x, nose.y + s * 7 - (3 if s < 0 else 0), 1, 4, ICE)
	_bar(nose.x, nose.y, 1, 1, WHITE)
	# The mouse cursor and its circle
	var cursor := (mid + pilot.cursor * STICK_RADIUS).round()
	for i in 24:
		var p := (mid + Vector2.from_angle(TAU * i / 24) * STICK_RADIUS).round()
		_bar(p.x, p.y, 1, 1, DIM)
	if pilot.cursor.length() > Pilot.DEADZONE:
		_dots(mid, cursor, DIM)
	_bar(cursor.x - 2, cursor.y - 2, 5, 1, WHITE)
	_bar(cursor.x - 2, cursor.y + 2, 5, 1, WHITE)
	_bar(cursor.x - 2, cursor.y - 1, 1, 3, WHITE)
	_bar(cursor.x + 2, cursor.y - 1, 1, 3, WHITE)


## Shows which way the ship is really moving, or the way back when it is behind.
func _velocity_marker() -> void:
	if ship.velocity.length() < 4.0:
		return
	var way := ship.velocity.normalized()
	var ahead := way.dot(-camera.global_basis.z) > 0.0
	var p := camera.unproject_position(camera.global_position + (way if ahead else -way) * 1000.0).round()
	if not Rect2(Vector2.ZERO, size).has_point(p):
		return
	var color := ICE if ahead else WARN
	if ahead:
		for q: Vector2 in [Vector2(-1, -4), Vector2(-1, 4), Vector2(-4, -1), Vector2(4, -1)]:
			_bar(p.x + q.x, p.y + q.y, 3 if absf(q.x) == 1 else 1, 3 if absf(q.x) == 4 else 1, color)
		for q: Vector2 in [Vector2(-3, -3), Vector2(2, -3), Vector2(-3, 3), Vector2(3, 3), Vector2(3, -3)]:
			_bar(p.x + q.x, p.y + q.y, 1, 1, color)
		_bar(p.x, p.y, 1, 1, color)
		_bar(p.x - 8, p.y, 4, 1, color)
		_bar(p.x + 5, p.y, 4, 1, color)
		_bar(p.x, p.y - 8, 1, 4, color)
	else:
		for i in range(-4, 5):
			_bar(p.x + i, p.y + i, 1, 1, color)
			_bar(p.x + i, p.y - i, 1, 1, color)


func _speed(at: Vector2) -> void:
	var speed := ship.velocity.length()
	var tall := 96.0
	var top := at.y - tall * 0.5
	_bar(at.x - 1, top - 1, 6, tall + 2, BACK)
	_bar(at.x - 60, at.y - 11, 54, 42, BACK)
	var full := ship.stats.boost_speed
	var fill := clampf(speed / full, 0, 1) * tall
	_bar(at.x, top + tall - fill, 4, fill, WARN if speed > ship.stats.cruise_speed + 1.0 else ICE)
	# Tick where the limiter holds the ship
	var mark := top + tall - pilot.limiter * ship.stats.cruise_speed / full * tall
	_bar(at.x - 4, mark, 12, 1, WHITE)
	_text(Vector2(at.x - 8, at.y - 7), "%d" % roundi(speed), WHITE, 1.0, 2)
	_text(Vector2(at.x - 8, at.y + 11), "M/S", DIM, 1.0)
	_text(Vector2(at.x - 8, at.y + 21), "MAX %d" % roundi(pilot.limiter * ship.stats.cruise_speed), DIM, 1.0)


func _boost(at: Vector2) -> void:
	var tall := 96.0
	var top := at.y - tall * 0.5
	_bar(at.x - 5, top - 1, 6, tall + 2, BACK)
	_bar(at.x + 4, at.y - 7, 42, 39, BACK)
	var cells := 16
	for c in cells:
		if ship.boost_level * cells > c + 0.02:
			_bar(at.x - 4, top + tall - (c + 1) * 6 + 1, 4, 5, WARN if ship.boosting or ship.boost_locked else ICE)
	_text(Vector2(at.x + 8, at.y - 3), "BOOST", WARN if ship.boosting else DIM)
	if ship.boost_locked:
		_text(Vector2(at.x + 8, at.y + 7), "EMPTY", WARN)
	var g := ship.acceleration.length() / 9.81
	_text(Vector2(at.x + 8, at.y + 21), "%.1f G" % g, WHITE if g > 0.1 else DIM)


func _status(at: Vector2) -> void:
	var mode := "COUPLED" if input.coupled else "DECOUPLED"
	var tint := ICE if input.coupled else WARN
	if input.brake:
		mode = "BRAKE"
		tint = WHITE
	var w := PixelFont.width(mode) + 12
	_bar(at.x - floorf(w * 0.5), at.y - 3, w, 13, BACK)
	_bar(at.x - floorf(w * 0.5), at.y + 9, w, 1, tint)
	_text(at, mode, tint, 0.5)


func _gate_marker() -> void:
	var distance := gate_position.distance_to(ship.position)
	var local := camera.global_transform.affine_inverse() * gate_position
	var p := camera.unproject_position(gate_position).round() if local.z < -1.0 else Vector2.INF
	if Rect2(Vector2.ZERO, size).grow(-14).has_point(p):
		var r := 6.0
		for s: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			var c := p + s * r
			_bar(minf(c.x, c.x - s.x * 3), c.y, 4, 1, WARN)
			_bar(c.x, minf(c.y, c.y - s.y * 3), 1, 4, WARN)
		_text(p + Vector2(0, r + 4), "%dM" % roundi(distance), WARN, 0.5)
	else: # an arrow on a circle, pointing toward it
		var way := Vector2(local.x, -local.y).normalized()
		if way == Vector2.ZERO:
			way = Vector2.DOWN
		var tip := size * 0.5 + way * 84.0
		var side := way.orthogonal() * 5.0
		draw_colored_polygon(PackedVector2Array([tip, tip - way * 8.0 + side, tip - way * 8.0 - side]), WARN)
		_text(tip - way * 18.0 - Vector2(0, 3), "%dM" % roundi(distance), WARN, 0.5)


func _lap() -> void:
	_text(Vector2(8, 8), "GATE %d/%d" % [gate_index + 1, gate_count], WARN)
	_text(Vector2(8, 19), "LAP  " + ("--" if lap_time < 0.0 else clock(lap_time)), WHITE)
	_text(Vector2(8, 30), "BEST " + ("--" if best_lap <= 0.0 else clock(best_lap)), DIM)


static func clock(t: float) -> String:
	return "%d:%05.2f" % [int(t / 60.0), fmod(t, 60.0)]


func _help() -> void:
	var lines := ["W S  THRUST", "A D  STRAFE", "SPACE CTRL  UP DOWN", "MOUSE  TURN", "Q E  ROLL", "SHIFT  BOOST",
		"X  BRAKE", "C  COUPLED ON/OFF", "WHEEL  SPEED LIMIT", "V  VIEW", "R  RESET", "H  HIDE THIS"]
	var y := size.y - lines.size() * 10 - 6
	_bar(4, y - 4, 124, lines.size() * 10 + 6, BACK)
	for line: String in lines:
		_text(Vector2(8, y), line, DIM)
		y += 10
