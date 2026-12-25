class_name Instruments
extends Control
## What the HUD and the screens in the cockpit draw with: text, bars and the radar.

const LINE := 3.0
const RADAR_RANGE := 1600.0
const MAP_RANGE := 1800.0 ## metres
const FRIEND := Color("7be08f")

var session: Session
var outlined := true ## text has a dark edge, for reading it over the world
var _map_spots := PackedVector2Array() ## canyon floor on the little map
var _feet := {} ## chunk -> where obstacles stand, in whole-world metres
var _feet_land: Surface


## Text on a baseline at `at`; align is 0 left, 0.5 centred, 1 right.
func _text(at: Vector2, text: String, font_size: int, color: Color, align := 0.0, font: Font = Ui.STRONG) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var p := Vector2(at.x - w * align, at.y)
	if outlined:
		draw_string_outline(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 9 if session.land else 6, Color(0.01, 0.02, 0.06, (0.8 if session.land else 0.55) * color.a))
	draw_string(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)


func _line(a: Vector2, b: Vector2, color: Color, width := LINE) -> void:
	draw_line(a, b, Color(0.01, 0.02, 0.06, 0.45 * color.a), width + 2.5, true)
	draw_line(a, b, color, width, true)


## A gauge along part of a circle. Angles in degrees, clockwise from the right.
func _arc_gauge(mid: Vector2, radius: float, from: float, to: float, value: float, color: Color, width := 9.0) -> void:
	draw_arc(mid, radius, deg_to_rad(from), deg_to_rad(to), 40, Color(0.03, 0.06, 0.13, 0.55), width + 5.0, true)
	draw_arc(mid, radius, deg_to_rad(from), deg_to_rad(to), 40, Color(0.5, 0.7, 0.9, 0.16), width, true)
	if value > 0.005:
		draw_arc(mid, radius, deg_to_rad(from), deg_to_rad(lerpf(from, to, clampf(value, 0, 1))), 40, color, width, true)


func _slab(x: float, y: float, w: float, h: float, color: Color) -> void:
	var lean := h * 0.3
	draw_colored_polygon(PackedVector2Array([Vector2(x + lean, y), Vector2(x + w + lean, y), Vector2(x + w, y + h), Vector2(x, y + h)]), color)


func _bar(x: float, y: float, w: float, h: float, value: float, color: Color) -> void:
	_slab(x, y, w, h, Color(0.03, 0.06, 0.13, 0.7))
	if value > 0.004:
		_slab(x, y, w * clampf(value, 0, 1), h, color)


## The canyons around the ship, seen from above with the nose pointing up.
func _canyon_map(at: Vector2, w: float, tilt: float) -> void:
	const ACROSS := 10
	var land := session.land
	var place := session.places[session.me]
	var ahead := Vector2(-place.basis.z.x, -place.basis.z.z).normalized()
	var right := Vector2(-ahead.y, ahead.x)
	var cell := w / (ACROSS + 0.5)
	if Engine.get_process_frames() % 6 == 0 or _map_spots.is_empty():
		_map_spots.clear()
		for y in range(-ACROSS, ACROSS + 1):
			for x in range(-ACROSS, ACROSS + 1):
				if x * x + y * y <= ACROSS * ACROSS:
					var spot := (right * x + ahead * y) * MAP_RANGE / ACROSS
					if land.is_floor(place.origin.x + spot.x, place.origin.z + spot.y):
						_map_spots.append(Vector2(x, -y))
	for spot in _map_spots:
		draw_rect(Rect2(at + (spot - Vector2(0.5, 0.5)) * Vector2(cell, cell * tilt), Vector2(cell, cell * tilt)), Color(Ui.ORANGE, 0.55))
	_map_obstacles(at, w, tilt, Vector2(place.origin.x, place.origin.z), right, ahead)
	if session.race: # the others, at the edge if they are farther off
		for i in session.places.size():
			var f := session.duel.fighters[i]
			if i != session.me and f.is_alive():
				var off := session.places[i].origin - place.origin
				var spot := (Vector2(off.x, off.z) / MAP_RANGE).limit_length(0.94)
				var p := at + Vector2(spot.dot(right), -spot.dot(ahead) * tilt) * w
				draw_circle(p, 7.0, Ui.INK, true, -1.0, true)
				draw_circle(p, 5.0, FRIEND if f.team == session.mine().team else Ui.RED, true, -1.0, true)
	draw_colored_polygon(PackedVector2Array([at + Vector2(0, -8), at + Vector2(7, 6), at + Vector2(-7, 6)]), Ui.WHITE)


## Obstacles as dots. Making a chunk's obstacles takes a moment, so only one new
## chunk is looked at each frame.
func _map_obstacles(at: Vector2, w: float, tilt: float, ship: Vector2, right: Vector2, ahead: Vector2) -> void:
	var land := session.land
	if land != _feet_land or _feet.size() > 300:
		_feet_land = land
		_feet.clear()
	var side := Surface.CHUNK * Surface.CELL
	var moved := Vector2(land.shift().x, land.shift().z)
	var here := ship + moved
	var middle := land.chunk_at(Vector3(ship.x, 0, ship.y))
	var span := ceili(MAP_RANGE / side)
	var wanted: Variant = null
	var closest := INF
	for x in range(-span, span + 1):
		for z in range(-span, span + 1):
			var chunk := middle + Vector2i(x, z)
			var off := land.middle_of(chunk).distance_to(here)
			if off > MAP_RANGE + side * 0.7:
				continue
			if not _feet.has(chunk):
				if off < closest:
					closest = off
					wanted = chunk
				continue
			for foot: Vector2 in _feet[chunk]:
				var spot := (foot - here) / MAP_RANGE
				if spot.length() < 0.96:
					var p := at + Vector2(spot.dot(right), -spot.dot(ahead) * tilt) * w
					draw_circle(p, 3.6, Color(Ui.INK, 0.85), true, -1.0, true)
					draw_circle(p, 2.4, Ui.ICE, true, -1.0, true)
	if wanted != null:
		var feet := PackedVector2Array()
		for o in land.obstacles(wanted):
			feet.append(Vector2(o.at.x, o.at.z))
		_feet[wanted] = feet


## A flat disc seen at an angle. Stalks show how far above or below things are.
func _radar(at: Vector2, w := 128.0, tilt := 0.42) -> void:
	draw_set_transform(at, 0.0, Vector2(1.0, tilt))
	draw_circle(Vector2.ZERO, w, Color(0.03, 0.07, 0.15, 0.6), true, -1.0, true)
	draw_arc(Vector2.ZERO, w, 0, TAU, 56, Color(Ui.ICE, 0.7), 3.0, true)
	draw_arc(Vector2.ZERO, w * 0.5, 0, TAU, 40, Color(Ui.ICE, 0.25), 2.0, true)
	draw_line(Vector2.ZERO, Vector2(-w * 0.62, -w * 0.78), Color(Ui.ICE, 0.25), 2.0, true)
	draw_line(Vector2.ZERO, Vector2(w * 0.62, -w * 0.78), Color(Ui.ICE, 0.25), 2.0, true)
	draw_set_transform(Vector2.ZERO)
	draw_colored_polygon(PackedVector2Array([at + Vector2(0, -6), at + Vector2(6, 5), at + Vector2(-6, 5)]), Ui.WHITE)
	if session.land:
		_canyon_map(at, w, tilt)
		return
	var inverse := session.places[session.me].affine_inverse()
	if session.duel.practice:
		_blip(at, w, tilt, inverse * session.gate_position(), Ui.ORANGE)
		return
	for i in session.duel.fighters.size():
		var f := session.duel.fighters[i]
		if i != session.me and f.is_alive():
			var color := FRIEND if f.team == session.mine().team else Ui.RED
			_blip(at, w, tilt, inverse * session.places[i].origin, color, 6.0 if f.team == session.mine().team or i == session.mine().target or session.duel.fighters.size() < 3 else 4.5)


func _blip(at: Vector2, w: float, tilt: float, local: Vector3, color: Color, dot := 6.0) -> void:
	var scaled := local / RADAR_RANGE
	if scaled.length() > 1.0:
		scaled = scaled.normalized()
	# Square root spacing gives the close, busy part more room.
	scaled *= 1.0 / sqrt(maxf(scaled.length(), 0.02))
	var foot := at + Vector2(scaled.x * w, scaled.z * w * tilt)
	var top := foot - Vector2(0, scaled.y * w * 0.6)
	_line(foot, top, Color(color, 0.7), 2.0)
	draw_circle(top, dot, color, true, -1.0, true)


static func clock_text(t: float) -> String:
	return "%d:%05.2f" % [int(t / 60.0), fmod(t, 60.0)]
