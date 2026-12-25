class_name ScreenPage
extends Instruments
## What one screen in the cockpit shows. Redrawn for every picture.

const BACK := Color(0.03, 0.085, 0.13)
const SHIELD := Color("38b6ff")

static var _shapes := {} ## ship -> its outline from above

var kind := ""
var power := 1.0 ## below 1 while the cockpit wakes up


func _init(owner_session: Session, shows: String, place: Rect2) -> void:
	session = owner_session
	kind = shows
	outlined = false
	position = place.position
	size = place.size
	clip_contents = true
	mouse_filter = MOUSE_FILTER_IGNORE


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BACK)
	if session.duel == null or power <= 0.0:
		return
	if power < 1.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(Ui.ICE, 0.10 * (1.0 - power)))
		if fmod(power * 9.0, 1.0) > 0.55:
			return
	for i in 7: # a faint grid, so that the glass reads as lit
		draw_line(Vector2(0, size.y * i / 7.0), Vector2(size.x, size.y * i / 7.0), Color(Ui.ICE, 0.035), 1.0)
	match kind:
		"ship": _ship_page()
		"goal": _goal_page()
		"speed": _speed_page()
		"radar": _radar_page()
		"power": _power_page()


# Hanging, left: the state of one's own ship -------------------------------------------

func _ship_page() -> void:
	var me := session.mine()
	var health := me.hull / me.stats.hull
	var tint := Ui.RED if health < 0.3 else Ui.ORANGE if health < 0.6 else Ui.ICE
	var charge := me.shield / me.stats.shield
	var mid := Vector2(94, size.y * 0.5)
	_outline(me, mid, 124.0, tint)
	_arc_gauge(mid, 80.0, -90, 270, charge, SHIELD, 7.0)
	_text(Vector2(200, 48), me.stats.display_name, 40, Ui.WHITE, 0.0, Ui.TITLE)
	_reading(Vector2(200, 128), "SHIELD", me.shield, charge, SHIELD if charge > 0.0 else Ui.RED)
	_reading(Vector2(200, 214), "HULL", me.hull, health, Ui.RED if health < 0.3 else Ui.WHITE)


func _reading(at: Vector2, name_of_it: String, value: float, share: float, color: Color) -> void:
	_text(at, name_of_it, 30, color)
	_text(Vector2(size.x - 18, at.y), "%d" % ceili(value), 56, color, 1.0, Ui.TITLE)
	_trough(at.x, at.y + 11, size.x - 18 - at.x, 14, share, color)


# Hanging, right: what the flight is about -----------------------------------------------

func _goal_page() -> void:
	if session.race:
		_race_page()
	elif session.land:
		_run_page()
	elif session.duel.practice:
		_lap_page()
	else:
		_target_page()


func _target_page() -> void:
	var duel := session.duel
	var ours := session.mine().team
	var teams := duel.fighters.size() > 2
	# Rounds won, along the top
	draw_rect(Rect2(0, 0, size.x, 46), Color(Ui.ICE, 0.08))
	_text(Vector2(18, 34), "TEAM" if teams else "YOU", 30, Ui.WHITE)
	_text(Vector2(size.x - 18, 34), "ENEMY" if teams else "RIVAL", 30, Ui.RED, 1.0)
	for i in duel.wins:
		_slab(size.x * 0.5 - 40 - i * 28, 12, 20, 22, Ui.WHITE if duel.score[ours] > i else Color(1, 1, 1, 0.16))
		_slab(size.x * 0.5 + 14 + i * 28, 12, 20, 22, Ui.RED if duel.score[1 - ours] > i else Color(1, 1, 1, 0.16))
	if teams:
		for side in 2:
			var n := 0
			for f in duel.fighters:
				if (f.team == ours) == (side == 0):
					var x := 86.0 + n * 16 if side == 0 else size.x - 100.0 - n * 16
					draw_circle(Vector2(x, 24), 6.0, (FRIEND if side == 0 else Ui.RED) if f.is_alive() else Color(1, 1, 1, 0.16), true, -1.0, true)
					n += 1
	var foe := duel.foe_of(session.me)
	if foe == null:
		_text(Vector2(size.x * 0.5, 158), "NO TARGET", 44, Ui.DIM, 0.5, Ui.TITLE)
		return
	var away := session.places[session.mine().target].origin.distance_to(session.places[session.me].origin)
	_outline(foe, Vector2(72, 152), 124.0, Ui.RED)
	_text(Vector2(152, 88), foe.title.to_upper().left(12), 38, Ui.WHITE, 0.0, Ui.TITLE)
	_text(Vector2(size.x - 18, 88), foe.stats.display_name, 26, Ui.DIM, 1.0)
	_text(Vector2(152, 154), "%d" % roundi(away), 64, Ui.WHITE, 0.0, Ui.TITLE)
	_text(Vector2(160 + Ui.TITLE.get_string_size("%d" % roundi(away), HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x, 154), "M", 30, Ui.DIM)
	var held := session.mine().has_lock()
	_text(Vector2(size.x - 18, 150), "LOCKED" if held else "NO LOCK", 30, Ui.ORANGE if held else Color(Ui.DIM, 0.6), 1.0)
	_trough(152, 176, size.x - 170, 18, foe.shield / foe.stats.shield, SHIELD)
	_trough(152, 208, size.x - 170, 18, foe.hull / foe.stats.hull, Ui.RED)


func _run_page() -> void:
	var low := session.low
	var points := roundi(low.score)
	_text(Vector2(18, 38), "SCORE", 30, Ui.DIM)
	_text(Vector2(size.x - 18, 38), "BEST %d" % maxi(session.settings.best_score_on(session.land.planet), points), 30, Ui.DIM, 1.0)
	_text(Vector2(18, 112), "%d" % points, 84, Ui.WHITE, 0.0, Ui.TITLE)
	_combo(size.x - 18, 104)
	draw_line(Vector2(18, 144), Vector2(size.x - 18, 144), Color(Ui.ICE, 0.25), 2.0)
	_text(Vector2(18, 184), "RUN", 30, Ui.DIM)
	_text(Vector2(18, 238), "%.1f KM" % (session.run / 1000.0), 54, Ui.ORANGE, 0.0, Ui.TITLE)
	_text(Vector2(size.x - 18, 236), "BEST %.1f" % (maxf(session.settings.best_run_on(session.land.planet), session.run) / 1000.0), 30, Ui.DIM, 1.0)


func _combo(right: float, y: float) -> void:
	var low := session.low
	if low.combo > 0:
		_text(Vector2(right, y), "x%d" % low.combo_times(), 64, Ui.ORANGE, 1.0, Ui.TITLE)
		_trough(right - 130, y + 14, 130, 10, low.combo_left / LowRun.COMBO_SECONDS, Ui.ORANGE)
	elif low.skimming:
		_text(Vector2(right, y - 10), "SKIMMING", 32, Ui.ICE, 1.0)


func _race_page() -> void:
	_text(Vector2(18, 38), "SCORE", 30, Ui.DIM)
	_text(Vector2(18, 112), "%d" % roundi(session.low.score), 84, Ui.WHITE, 0.0, Ui.TITLE)
	_combo(size.x - 18, 104)
	var lead := session.race_lead()
	if is_nan(lead):
		return
	var share := clampf(lead / session.race.gap, -1.0, 1.0)
	var color := FRIEND if share >= 0.0 else Ui.RED if share < -Race.LATE else Ui.ORANGE
	var half := size.x * 0.5 - 18
	draw_rect(Rect2(18, 158, half * 2.0, 20), Color(0.5, 0.7, 0.9, 0.16))
	draw_rect(Rect2(size.x * 0.5 - half * maxf(share, 0.0), 158, half * absf(share), 20), color)
	draw_rect(Rect2(size.x * 0.5 - 2, 152, 4, 32), Ui.WHITE)
	var text := "EVEN" if absf(lead) < 0.5 else "%d AHEAD" % roundi(lead) if lead > 0.0 else "%d BEHIND" % roundi(-lead)
	_text(Vector2(18, 234), text, 46, color, 0.0, Ui.TITLE)
	_text(Vector2(size.x - 18, 234), "OUT AT %d" % session.race.gap, 28, Ui.DIM, 1.0)


func _lap_page() -> void:
	var best := session.settings.best_lap(session.world.arena.map)
	_text(Vector2(18, 38), "GATE", 30, Ui.DIM)
	_text(Vector2(18, 112), "%d / %d" % [session.next_gate + 1, session.world.arena.gates.size()], 84, Ui.ORANGE, 0.0, Ui.TITLE)
	draw_line(Vector2(18, 144), Vector2(size.x - 18, 144), Color(Ui.ICE, 0.25), 2.0)
	for row: Array in [[18.0, "LAP", session.lap if session.lap >= 0.0 else 0.0, Ui.WHITE], [220.0, "BEST", best, Ui.DIM]]:
		_text(Vector2(row[0], 184), row[1], 30, Ui.DIM)
		_text(Vector2(row[0], 236), "--" if row[2] <= 0.0 else clock_text(row[2]), 50, row[3], 0.0, Ui.TITLE)


# Dashboard ----------------------------------------------------------------------------

func _speed_page() -> void:
	var me := session.mine()
	var speed := me.flight.velocity.length()
	var full := me.stats.boost_speed
	var color := Ui.ORANGE if speed > me.stats.cruise_speed + 1.0 else Ui.WHITE
	_text(Vector2(size.x - 78, 86), "%d" % roundi(speed), 96, color, 1.0, Ui.TITLE)
	_text(Vector2(size.x - 66, 84), "M/S", 30, Ui.DIM)
	_trough(16, 102, size.x - 32, 20, speed / full, Ui.ORANGE if speed > me.stats.cruise_speed + 1.0 else Ui.ICE)
	var limit := 16 + (size.x - 32) * session.pilot.limiter * me.stats.cruise_speed / full
	draw_rect(Rect2(limit - 2, 96, 4, 32), Ui.WHITE)
	var mode := "BRAKING" if me.input.brake else "COUPLED" if session.pilot.coupled else "DECOUPLED"
	var mode_color := Ui.WHITE if me.input.brake else Ui.ICE if session.pilot.coupled else Ui.ORANGE
	if session.land:
		var above := maxf(session.land.above_ground(me.flight.position) - me.stats.collision_radius, 0.0)
		_text(Vector2(size.x - 78, 206), "%d" % roundi(above), 72, Ui.ORANGE if above < 25.0 else Ui.WHITE, 1.0, Ui.TITLE)
		_text(Vector2(size.x - 66, 204), "M", 30, Ui.DIM)
		_text(Vector2(16, 178), "HEIGHT", 28, Ui.DIM)
		_text(Vector2(16, 210), mode, 26, mode_color)
	else:
		_text(Vector2(size.x * 0.5, 192), mode, 46, mode_color, 0.5, Ui.TITLE)


func _radar_page() -> void:
	_radar(size * Vector2(0.5, 0.52), 176.0, 0.60)


func _power_page() -> void:
	var me := session.mine()
	var ship := me.flight
	var low := me.energy < 0.15
	_text(Vector2(16, 44), "ENERGY", 34, Ui.RED if low else Ui.ORANGE)
	_text(Vector2(size.x - 16, 48), "%d" % roundi(me.energy * 100.0), 52, Ui.RED if low else Ui.WHITE, 1.0, Ui.TITLE)
	_trough(16, 58, size.x - 32, 34, me.energy, Ui.RED if low else Ui.ORANGE)
	var color := Ui.RED if ship.boost_locked else Ui.WHITE if ship.boosting else Ui.ICE
	_text(Vector2(16, 154), "BOOST EMPTY" if ship.boost_locked else "BOOST", 34, color)
	_text(Vector2(size.x - 16, 158), "%d" % roundi(ship.boost_level * 100.0), 52, color, 1.0, Ui.TITLE)
	_trough(16, 168, size.x - 32, 34, ship.boost_level, color)


# Parts --------------------------------------------------------------------------------

func _trough(x: float, y: float, w: float, h: float, value: float, color: Color) -> void:
	draw_rect(Rect2(x, y, w, h), Color(0.5, 0.7, 0.9, 0.16))
	if value > 0.004:
		draw_rect(Rect2(x, y, w * clampf(value, 0.0, 1.0), h), color)


## A ship seen from above, nose up, `tall` from nose to tail.
func _outline(f: Fighter, at: Vector2, tall: float, color: Color) -> void:
	draw_mesh(_shape(f.stats), null, Transform2D(0.0, Vector2.ONE * tall, 0.0, at), color)


static func _shape(stats: ShipStats) -> ArrayMesh:
	if _shapes.has(stats.id):
		return _shapes[stats.id]
	var points: PackedVector3Array = ShipModel.hull_of(stats, Skins.BY_SHIP[stats.id][0]).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var box := AABB(points[0], Vector3.ZERO)
	for p in points:
		box = box.expand(p)
	var faces: Array[Array] = [] # height, then what faces up, drawn from the bottom
	for i in range(0, points.size(), 3):
		var n := (points[i + 2] - points[i]).cross(points[i + 1] - points[i]).normalized()
		if n.y > 0.02:
			faces.append([points[i].y + points[i + 1].y + points[i + 2].y, i, n])
	faces.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var middle := box.get_center()
	var scale_by := 1.0 / maxf(box.size.z, box.size.x)
	var flat := PackedVector3Array()
	var shades := PackedColorArray()
	for f in faces:
		var light: float = 0.28 + 0.72 * clampf(f[2].dot(Vector3(-0.5, 0.75, -0.43)), 0.0, 1.0)
		for k in 3:
			var p := (points[f[1] + k] - middle) * scale_by
			flat.append(Vector3(p.x, p.z, 0))
			shades.append(Color(light, light, light))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = flat
	arrays[Mesh.ARRAY_COLOR] = shades
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_shapes[stats.id] = mesh
	return mesh
