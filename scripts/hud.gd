class_name Hud
extends Instruments
## Flight instruments, drawn on a canvas that is always 1080 units tall or more.

const RING := 330.0 ## radius of the curved gauges
const STICK_RADIUS := 170.0
const RUSH: Array[String] = ["", "BOOSTED ", "SUPER "] ## before the name of a trick, by how fast it was

var _toast := ""
var _toast_color := Ui.WHITE
var _toast_left := 0.0
var _big := ""
var _big_color := Ui.WHITE
var _big_left := 0.0
var _hit_left := 0.0
var _hit_kill := false
var _tricks: Array[Dictionary] = [] ## callouts for daring flying, newest first
var _score_bump := 0.0 ## the score swells when points arrive
var _lock := 0.0 ## eases to 1 while the guns hold the target
var _feed: Array[Dictionary] = [] ## who shot down whom, for a few seconds
var _hurt: Array[Dictionary] = [] ## {"from": world direction, "left": seconds}


func _init(owner_session: Session) -> void:
	session = owner_session
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE


func toast(text: String, color := Ui.WHITE, seconds := 1.8) -> void:
	_toast = text
	_toast_color = color
	_toast_left = seconds


func shout(text: String, color := Ui.WHITE, seconds := 0.9) -> void:
	_big = text
	_big_color = color
	_big_left = seconds


func feed(text: String, color: Color) -> void:
	_feed.append({"text": text, "color": color, "left": 5.0})
	if _feed.size() > 5:
		_feed.pop_front()


func lock_changed(on: bool) -> void:
	if on:
		_lock = maxf(_lock, 0.05)


func hit_marker(kill: bool) -> void:
	_hit_left = 0.5 if kill else 0.14
	_hit_kill = kill


## Points earned by flying low.
func trick(kind: String, points: int, times: int, rush := 0) -> void:
	var name: String = {"close": "CLOSE CALL", "thread": "THREADED", "wall": "WALL KISS", "ground": "GROUND KISS", "turret": "TURRET DESTROYED", "port": "EXHAUST PORT HIT", "crystal": "SUN CRYSTAL SHATTERED", "dive": "DEEP DIVE"}[kind]
	_tricks.push_front({"text": "%s%s  +%d" % [RUSH[rush], name, points], "big": kind in ["thread", "turret", "port", "crystal", "dive"] or rush == 2, "times": times, "age": 0.0})
	if _tricks.size() > 3:
		_tricks.pop_back()
	_score_bump = 1.0


func hurt(toward_source: Vector3) -> void:
	_hurt.append({"from": toward_source, "left": 0.8})


func reset() -> void:
	_tricks.clear()
	_score_bump = 0.0
	_hurt.clear()
	_feed.clear()
	_toast_left = 0.0
	_big_left = 0.0
	_hit_left = 0.0
	_lock = 0.0


func _process(dt: float) -> void:
	_toast_left -= dt
	_big_left -= dt
	_hit_left -= dt
	var holding := session.duel != null and session.mine().has_lock()
	_lock = move_toward(_lock, 1.0 if holding else 0.0, dt * 7.0)
	for h: Dictionary in _hurt.duplicate():
		h.left -= dt
		if h.left <= 0.0:
			_hurt.erase(h)
	for line: Dictionary in _feed.duplicate():
		line.left -= dt
		if line.left <= 0.0:
			_feed.erase(line)
	for t: Dictionary in _tricks.duplicate():
		t.age += dt
		if t.age > 1.8:
			_tricks.erase(t)
	_score_bump = move_toward(_score_bump, 0.0, dt * 4.0)
	queue_redraw()


func _draw() -> void:
	if session.duel == null:
		return
	var mid := (size * 0.5).floor()
	var me := session.mine()
	var scene := session.boarding
	if scene:
		_film(scene)
		if scene.power <= 0.0 or not _start_up(mid, me, scene.power):
			return
	var screens := session.on_screens() # they carry every gauge; the glass keeps what lines up with the world
	if me.is_alive():
		if session.land:
			if session.race:
				_others()
			_height(mid, not screens)
			_turret_warning(mid)
			_callouts(mid)
		elif session.duel.practice:
			_gate_marker(mid)
		else:
			_others()
			_target(mid)
		_velocity_marker()
		if not session.controls.using_pad: # a real stick needs no picture of one
			_stick(mid)
		_reticle(mid)
		if not screens:
			_gauges(mid, me)
			_health(Vector2(64, size.y - 150), me)
			_radar(Vector2(mid.x, size.y - 118))
		_damage_arcs(mid)
		if not session.land and me.flight.position.length() > Arena.RADIUS and fmod(Time.get_ticks_msec() / 1000.0, 0.6) < 0.4:
			_text(Vector2(mid.x, 230), "LEAVING ARENA - TURN BACK", 44, Ui.RED, 0.5, Ui.STRONG)
	elif session.filming():
		_crash(session.crash_age)
	elif session.watching >= 0:
		_text(Vector2(mid.x, size.y - 90), "WATCHING " + session.duel.fighters[session.watching].title.to_upper(), 40, FRIEND if session.duel.fighters[session.watching].team == session.mine().team else Ui.RED, 0.5, Ui.TITLE)
		if session.duel.fighters.size() > 2:
			_text(Vector2(mid.x, size.y - 54), "%s  NEXT" % session.controls.hint("target"), 26, Ui.DIM, 0.5)
	if session.online and scene == null and session.duel.phase == Duel.Phase.COUNTDOWN and session.duel.phase_left > Duel.COUNTDOWN + 0.3:
		_text(Vector2(mid.x, mid.y - 200), "WAITING FOR THE OTHER PILOTS", 34, Ui.ICE, 0.5)
	if not screens:
		_scoreboard(mid)
	for i in _feed.size():
		_text(Vector2(size.x - 40, (size.y * 0.29 if screens else 86.0) + i * 34), _feed[i].text, 28, Color(_feed[i].color, minf(_feed[i].left, 1.0)), 1.0)
	if _toast_left > 0.0:
		_text(Vector2(mid.x, mid.y - 260), _toast, 38, Color(_toast_color, minf(_toast_left * 3.0, 1.0)), 0.5, Ui.STRONG)
	if _big_left > 0.0:
		_text(Vector2(mid.x, mid.y - 130), _big, 150, Color(_big_color, minf(_big_left * 3.0, 1.0)), 0.5, Ui.TITLE)
	if session.settings.show_fps:
		var lag := "   %d MS" % roundi(session.net.ping * 1000.0) if session.online and not session.net.is_host() else ""
		_text(Vector2(size.x - 24, 40), "%d FPS%s" % [Engine.get_frames_per_second(), lag], 26, Ui.DIM, 1.0)
	if session.settings.show_help and not (session.land and session.filming()):
		_help()


## Black bars, and how to skip.
func _film(scene: Boarding) -> void:
	var bar := 84.0 * smoothstep(0.0, 0.4, scene.time) * (1.0 - smoothstep(Boarding.INSIDE, Boarding.INSIDE + 0.7, scene.time))
	_bars(bar, true)


func _bars(bar: float, skippable: bool) -> void:
	if bar < 0.5:
		return
	draw_rect(Rect2(0, 0, size.x, bar), Color.BLACK)
	draw_rect(Rect2(0, size.y - bar, size.x, bar), Color.BLACK)
	if skippable:
		_text(Vector2(size.x - 48, size.y - bar + 54), "%s  SKIP" % session.controls.hint("fire"), 28, Color(Ui.WHITE, minf(0.75 * bar / 84.0, 0.75)), 1.0)


## The flash as one's own ship blows up, then a film of the wreck.
func _crash(age: float) -> void:
	var glare := 1.0 - smoothstep(0.0, 0.28, age)
	if glare > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1.0, lerpf(0.55, 0.97, glare), lerpf(0.25, 0.88, glare), glare * 0.95))
	if session.land:
		_bars(126.0 * smoothstep(0.05, 0.3, age), session.race == null)


## The instruments come on one after another. True once they all work as usual.
func _start_up(mid: Vector2, me: Fighter, power: float) -> bool:
	if power >= 0.92:
		return true
	var on := func(from: float) -> bool: # each part flickers for a moment
		return power > from and (power > from + 0.1 or fmod(power * 47.0, 1.0) < 0.55)
	if session.on_screens(): # the screens light up by themselves
		if on.call(0.62):
			_reticle(mid)
		return false
	var sweep := smoothstep(0.05, 0.5, power)
	for side: float in [180.0, 0.0]:
		draw_arc(mid, RING, deg_to_rad(side - 35.0 * sweep), deg_to_rad(side + 35.0 * sweep), 40, Color(Ui.ICE, 0.8), 3.0, true)
	if on.call(0.2):
		_health(Vector2(64, size.y - 150), me)
	if on.call(0.35):
		_radar(Vector2(mid.x, size.y - 118))
	if on.call(0.5):
		_gauges(mid, me)
	if on.call(0.62):
		_reticle(mid)
	var checks := ["ENGINES", "SHIELD", "WEAPONS"]
	for i in checks.size():
		if power > 0.12 + i * 0.16:
			var good := power > 0.24 + i * 0.16
			_text(Vector2(mid.x - 110, mid.y - 210 + i * 34), checks[i], 28, Color(Ui.WHITE, 0.85))
			_text(Vector2(mid.x + 110, mid.y - 210 + i * 34), "READY" if good else "...", 28, Ui.ICE if good else Ui.DIM, 1.0)
	return false


func _on_screen(world: Vector3) -> Variant:
	var camera := session.camera
	if (camera.global_transform.affine_inverse() * world).z > -1.0:
		return null
	return camera.unproject_position(world)


func _reticle(mid: Vector2) -> void:
	var nose: Variant = mid
	if not session.settings.cockpit_view:
		nose = _on_screen(session.places[session.me].origin - session.places[session.me].basis.z * 700.0)
		if nose == null:
			return
	var tint := Ui.ORANGE if _lock > 0.6 else Ui.ICE
	draw_circle(nose, 3.0, Ui.WHITE, true, -1.0, true)
	for angle: float in [0.0, 90.0, 180.0, 270.0]:
		var d := Vector2.from_angle(deg_to_rad(angle))
		_line(nose + d * 14, nose + d * 27, tint)
	if _hit_left > 0.0:
		var color := Ui.RED if _hit_kill else Ui.ORANGE
		for angle: float in [45.0, 135.0, 225.0, 315.0]:
			var d := Vector2.from_angle(deg_to_rad(angle))
			_line(nose + d * 14, nose + d * (34 if _hit_kill else 27), color, 4.0)


func _stick(mid: Vector2) -> void:
	var cursor := mid + session.pilot.cursor * STICK_RADIUS
	draw_arc(mid, STICK_RADIUS, 0, TAU, 64, Color(Ui.ICE, 0.13), 2.0, true)
	var dead := session.settings.mouse_deadzone
	if dead > 0.03:
		draw_arc(mid, STICK_RADIUS * dead, 0, TAU, 32, Color(Ui.ICE, 0.2), 2.0, true)
	if session.pilot.cursor.length() > dead:
		draw_line(mid, cursor, Color(Ui.ICE, 0.22), 2.0, true)
	draw_arc(cursor, 8.0, 0, TAU, 20, Color(Ui.WHITE, 0.9), 2.5, true)


## Which way the ship is really moving, or the way back when that is behind.
func _velocity_marker() -> void:
	var velocity := session.mine().flight.velocity
	if velocity.length() < 4.0:
		return
	var way := velocity.normalized()
	var camera := session.camera
	var ahead := way.dot(-camera.global_basis.z) > 0.0
	var p := camera.unproject_position(camera.global_position + (way if ahead else -way) * 1000.0)
	if not Rect2(Vector2.ZERO, size).has_point(p):
		return
	if ahead:
		draw_arc(p, 10.0, 0, TAU, 24, Ui.ICE, 2.5, true)
		for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP]:
			_line(p + d * 10, p + d * 20, Ui.ICE, 2.5)
	else:
		_line(p + Vector2(-9, -9), p + Vector2(9, 9), Color(Ui.ORANGE, 0.8), 2.5)
		_line(p + Vector2(-9, 9), p + Vector2(9, -9), Color(Ui.ORANGE, 0.8), 2.5)


func _gauges(mid: Vector2, me: Fighter) -> void:
	var ship := me.flight
	var speed := ship.velocity.length()
	# Left: speed
	var full := me.stats.boost_speed
	_arc_gauge(mid, RING, 215, 145, 0, Ui.ICE)
	_arc_gauge(mid, RING, 145, 215, speed / full, Ui.ORANGE if speed > me.stats.cruise_speed + 1.0 else Ui.ICE)
	var limit := deg_to_rad(lerpf(145, 215, session.pilot.limiter * me.stats.cruise_speed / full))
	_line(mid + Vector2.from_angle(limit) * (RING - 12), mid + Vector2.from_angle(limit) * (RING + 12), Ui.WHITE, 3.0)
	_text(Vector2(mid.x - RING - 26, mid.y + 12), "%d" % roundi(speed), 60, Ui.WHITE, 1.0, Ui.TITLE)
	_text(Vector2(mid.x - RING - 26, mid.y + 40), "M/S", 24, Ui.DIM, 1.0)
	var mode := "BRAKING" if me.input.brake else "COUPLED" if session.pilot.coupled else "DECOUPLED"
	_text(Vector2(mid.x - RING - 26, mid.y + 72), mode, 28, Ui.WHITE if me.input.brake else Ui.ICE if session.pilot.coupled else Ui.ORANGE, 1.0)
	# Right: weapon energy inside, boost outside
	_arc_gauge(mid, RING, 35, -35, me.energy, Ui.RED if me.energy < 0.15 else Ui.ORANGE)
	_arc_gauge(mid, RING + 20, 35, -35, ship.boost_level, Ui.RED if ship.boost_locked else Ui.WHITE if ship.boosting else Ui.ICE, 6.0)
	_text(Vector2(mid.x + RING + 40, mid.y - 8), "ENERGY", 24, Ui.ORANGE)
	_text(Vector2(mid.x + RING + 40, mid.y + 22), "BOOST EMPTY" if ship.boost_locked else "BOOST", 24, Ui.RED if ship.boost_locked else Ui.ICE)


func _health(at: Vector2, me: Fighter) -> void:
	_text(at + Vector2(6, -14), me.stats.display_name, 38, Ui.WHITE, 0.0, Ui.TITLE)
	var recharging := me.shield < me.stats.shield and me.since_hit > Fighter.SHIELD_DELAY
	_bar(at.x, at.y, 330, 24, me.shield / me.stats.shield, Color("38b6ff") if not recharging else Color("8fe0ff"))
	_text(at + Vector2(352, 22), "SHIELD %d" % ceili(me.shield), 26, Ui.ICE)
	var health := me.hull / me.stats.hull
	_bar(at.x - 10, at.y + 34, 330, 24, health, Ui.RED if health < 0.3 else Ui.WHITE)
	_text(at + Vector2(342, 56), "HULL %d" % ceili(me.hull), 26, Ui.RED if health < 0.3 else Ui.WHITE)


## Small tags on everyone but the target.
func _others() -> void:
	for i in session.duel.fighters.size():
		var f := session.duel.fighters[i]
		if i == session.me or i == session.mine().target or not f.is_alive():
			continue
		var spot: Variant = _on_screen(session.places[i].origin)
		if spot == null or not Rect2(Vector2.ZERO, size).has_point(spot):
			continue
		var friendly := f.team == session.mine().team
		var color := Color(FRIEND if friendly else Ui.RED, 0.85)
		var p: Vector2 = spot + Vector2(0, -26)
		draw_colored_polygon(PackedVector2Array([p, p + Vector2(-8, -11), p + Vector2(8, -11)]), color)
		var away := "  %d M" % roundi(session.places[i].origin.distance_to(session.places[session.me].origin)) if session.race else ""
		_text(p + Vector2(0, -18), f.title.to_upper() + away, 22, color, 0.5)


func _target(mid: Vector2) -> void:
	var foe := session.duel.foe_of(session.me)
	if foe == null:
		return
	var place := session.places[session.mine().target].origin
	var distance := place.distance_to(session.places[session.me].origin)
	var spot: Variant = _on_screen(place)
	if spot == null or not Rect2(Vector2.ZERO, size).grow(-40).has_point(spot):
		_pointer(mid, place, Ui.RED, "%d M" % roundi(distance))
		return
	var p: Vector2 = spot
	var lens := size.y / (2.0 * tan(deg_to_rad(session.camera.fov * 0.5)))
	var r := clampf(foe.stats.collision_radius * 1.3 / distance * lens, 20.0, 260.0)
	for s: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var c := p + s * r
		var arm := minf(r * 0.5, 22.0)
		_line(c, c - Vector2(s.x * arm, 0), Ui.RED)
		_line(c, c - Vector2(0, s.y * arm), Ui.RED)
	if session.on_screens(): # one of them has the rest
		_text(p + Vector2(0, -r - 16), "%d M" % roundi(distance), 26, Ui.WHITE, 0.5)
	else:
		_text(p + Vector2(0, -r - 40), "%s  %d M" % [foe.title.to_upper(), roundi(distance)], 26, Ui.WHITE, 0.5)
		_bar(p.x - 52, p.y - r - 30, 104, 7, foe.shield / foe.stats.shield, Color("38b6ff"))
		_bar(p.x - 55, p.y - r - 20, 104, 7, foe.hull / foe.stats.hull, Ui.RED)
	_lock_mark(p, r)
	_pips(p, distance)


## Brackets that close onto the target when the guns take hold.
func _lock_mark(p: Vector2, r: float) -> void:
	if _lock <= 0.01:
		return
	var reach := (r + 8.0) * lerpf(2.2, 1.0, _lock)
	var color := Color(Ui.ORANGE, _lock)
	for i in 4:
		var angle := TAU * i / 4 + (1.0 - _lock) * 1.2
		var tip := p + Vector2.from_angle(angle) * reach
		var out := Vector2.from_angle(angle) * 14.0
		var side := out.orthogonal() * 0.65
		draw_colored_polygon(PackedVector2Array([tip, tip + out + side, tip + out - side]), color)
	if _lock > 0.6:
		_text(p + Vector2(0, reach + 44), "LOCKED", 24, color, 0.5)


## Aiming marks, one for each bolt speed on board.
## Lag: where shots would pass the target. Put the mark on the ship.
## Lead: where the target will be. Put the nose on the mark.
func _pips(p: Vector2, distance: float) -> void:
	var me := session.mine()
	var seen := {}
	for slot in me.guns.size():
		var spec: Dictionary = Blaster.ALL[me.guns[slot]]
		if seen.has(spec.speed):
			continue
		seen[spec.speed] = true
		var point: Variant = session.aim_point(spec.speed)
		var at: Variant = _on_screen(point) if point != null else null
		if at == null:
			continue
		var in_range: bool = distance < spec.range
		var color := Color(spec.color, 1.0 if in_range else 0.35)
		draw_line(p, at, Color(color, 0.3), 2.0, true)
		if me.locked[slot]:
			_locked_pip(at, color, rad_to_deg(me.gimbals[slot].angle_to(Vector3.FORWARD)) / (Duel.GIMBAL_HOLD * me.input.gimbal))
			continue
		draw_arc(at, 13.0, 0, TAU, 28, color, 3.0, true)
		if in_range:
			draw_circle(at, 2.5, color, true, -1.0, true)


## An open X that stays on the pilot's own aim while the guns track the target.
## `strain` is 0 with the nose dead on and 1 where the lock breaks; near the
## limit the arms spread and turn red.
func _locked_pip(at: Vector2, color: Color, strain: float) -> void:
	var warning := smoothstep(0.55, 0.9, strain)
	var gap := lerpf(8.0, 14.0, warning)
	for i in 4:
		var way := Vector2.from_angle(TAU * (i + 0.5) / 4)
		_line(at + way * gap, at + way * (gap + 13.0), color.lerp(Ui.RED, warning), 4.0)


## An arrow on a ring around the centre, for things out of view.
func _pointer(mid: Vector2, world: Vector3, color: Color, note: String) -> void:
	var local := session.camera.global_transform.affine_inverse() * world
	var way := Vector2(local.x, -local.y).normalized()
	if way == Vector2.ZERO:
		way = Vector2.DOWN
	var tip := mid + way * 250.0
	var side := way.orthogonal() * 15.0
	draw_colored_polygon(PackedVector2Array([tip, tip - way * 26 + side, tip - way * 18, tip - way * 26 - side]), color)
	_text(tip - way * 58 + Vector2(0, 9), note, 26, color, 0.5)


func _gate_marker(mid: Vector2) -> void:
	var at := session.gate_position()
	var note := "%d M" % roundi(at.distance_to(session.places[session.me].origin))
	var spot: Variant = _on_screen(at)
	if spot == null or not Rect2(Vector2.ZERO, size).grow(-40).has_point(spot):
		_pointer(mid, at, Ui.ORANGE, note)
		return
	var p: Vector2 = spot
	draw_polyline(PackedVector2Array([p + Vector2(0, -16), p + Vector2(16, 0), p + Vector2(0, 16), p + Vector2(-16, 0), p + Vector2(0, -16)]), Ui.ORANGE, 3.0, true)
	_text(p + Vector2(0, 44), note, 26, Ui.ORANGE, 0.5)


## Height above the ground, and a warning when the way ahead is solid.
func _height(mid: Vector2, gauge := true) -> void:
	var ship := session.mine().flight
	var above := maxf(session.land.above_ground(ship.position) - ship.stats.collision_radius, 0.0)
	var low := above < 25.0
	if gauge:
		_text(Vector2(mid.x, mid.y + 292), "%d M" % roundi(above), 40, Ui.ORANGE if low else Ui.WHITE, 0.5, Ui.TITLE)
		_text(Vector2(mid.x, mid.y + 318), "ABOVE GROUND", 22, Ui.DIM, 0.5)
	var speed := ship.velocity.length()
	if speed > 80.0 and session.land.ray(ship.position, ship.velocity / speed, speed * 0.75) < speed * 0.74 and fmod(Time.get_ticks_msec() / 1000.0, 0.24) < 0.15:
		_text(Vector2(mid.x, mid.y - 190), "TURN AWAY", 44, Ui.RED, 0.5, Ui.STRONG)


## How close the turret that watches the ship is to having its aim, and where it stands.
func _turret_warning(mid: Vector2) -> void:
	if session.land is Station:
		for port in session.land.ports_near(session.mine().flight.position):
			var place: Vector3 = port.turret - session.land.shift()
			var spot: Variant = _on_screen(place)
			var away := place.distance_to(session.camera.position)
			if spot != null and away < 1600.0 and not session.land.broken.has(port.id):
				var seen := Color(Ui.ICE, smoothstep(1600.0, 1200.0, away))
				draw_arc(spot, 18.0, 0, TAU, 24, seen, 3.0, true)
				_text(spot + Vector2(0, -30), session.land.port_name, 24, seen, 0.5)
	var guard := session.turrets
	if guard.zone == null and guard.lock <= 0.0:
		return
	var locked := guard.lock >= 1.0 and guard.zone != null
	var blink := fmod(Time.get_ticks_msec() / 1000.0, 0.16) < 0.09
	var color := Ui.RED if locked else Ui.ORANGE
	# Brackets close in on the aim while it locks
	var wide := lerpf(330.0, 215.0, guard.lock)
	for side: float in [-1.0, 1.0]:
		for up: float in [-1.0, 1.0]:
			var corner := mid + Vector2(side * wide * 1.25, up * wide * 0.72)
			if not locked or blink:
				_line(corner, corner - Vector2(side * 70, 0), color, 6.0)
				_line(corner, corner - Vector2(0, up * 46), color, 6.0)
	var at := Vector2(mid.x, mid.y - 136) # below TURN AWAY
	if locked:
		if blink:
			_text(at, "LOCKED ON - GET OUT", 48, Ui.RED, 0.5, Ui.STRONG)
	elif guard.zone:
		_text(at, "TURRET LOCKING", 40, Ui.ORANGE, 0.5, Ui.STRONG)
	_bar(mid.x - 150, at.y + 14, 300, 12, guard.lock, color)
	if guard.zone:
		var spot: Variant = _on_screen(guard.zone.turret - session.land.shift())
		if spot != null:
			draw_arc(spot, 26.0, 0, TAU, 28, color, 4.0, true)
			for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
				_line(spot + d * 20, spot + d * 38, color)


## Names each trick high above the aim, clear of the warnings.
func _callouts(mid: Vector2) -> void:
	for i in _tricks.size():
		var t: Dictionary = _tricks[i]
		var arrive := 1.0 - clampf(t.age / 0.15, 0.0, 1.0)
		var seen := clampf((1.8 - t.age) * 2.5, 0.0, 1.0) * (1.0 - 0.35 * i)
		var font_size := roundi((58 if t.big else 46) * (1.0 if i == 0 else 0.7) * (1.0 + 0.35 * arrive))
		var color := Ui.ORANGE if t.big else Ui.WHITE if i == 0 else Ui.ICE
		_text(Vector2(mid.x, mid.y - (274 if session.race or session.on_screens() else 334) - i * 46), t.text, font_size, Color(color, seen), 0.5, Ui.TITLE)


## Score, best score, and the combo with its time running out.
func _score() -> void:
	var low := session.low
	var x := 64.0 if session.race else 390.0
	var points := roundi(low.score)
	_text(Vector2(x, 76), "SCORE  %d" % points, roundi(44 + 8 * _score_bump), Ui.WHITE.lerp(Ui.ORANGE, _score_bump), 0.0, Ui.TITLE)
	if session.race == null:
		_text(Vector2(x, 116), "BEST  %d" % maxi(session.settings.best_score_on(session.land.planet), points), 32, Ui.DIM)
	if low.combo > 0:
		_text(Vector2(x, 164), "COMBO x%d" % low.combo_times(), 36, Ui.ORANGE, 0.0, Ui.TITLE)
		_bar(x, 174, 150, 8, low.combo_left / LowRun.COMBO_SECONDS, Ui.ORANGE)
	elif low.skimming:
		_text(Vector2(x, 158), RUSH[low.rush] + "SKIMMING", 28, Ui.ICE)


func _damage_arcs(mid: Vector2) -> void:
	for h in _hurt:
		var local: Vector3 = session.camera.global_basis.inverse() * h.from
		var flat := Vector2(local.x, -local.y)
		if flat.length() < 0.12:
			flat = Vector2.DOWN if local.z > 0.0 else Vector2.UP
		var angle := flat.angle()
		draw_arc(mid, 215.0, angle - 0.32, angle + 0.32, 20, Color(Ui.RED, minf(h.left * 1.6, 0.9)), 10.0, true)


## Who is ahead in a race, as a bar between both sides. Full to one end, and that side is out.
func _tug(mid: Vector2) -> void:
	var race := session.race
	var lead := session.race_lead()
	if is_nan(lead):
		return
	var share := clampf(lead / race.gap, -1.0, 1.0)
	const HALF := 260.0
	var y := 104.0
	var danger := share < -Race.LATE
	var blink := danger and fmod(Time.get_ticks_msec() / 1000.0, 0.4) < 0.2
	var color := FRIEND if share >= 0.0 else Ui.WHITE if blink else Ui.RED if danger else Ui.ORANGE
	_slab(mid.x - HALF, y, HALF * 2.0, 16, Color(0.03, 0.06, 0.13, 0.7))
	if absf(share) > 0.004:
		# It grows from the middle towards the side that is winning
		_slab(mid.x - HALF * maxf(share, 0.0), y, HALF * absf(share), 16, color)
	_slab(mid.x - 2, y - 5, 4, 26, Ui.WHITE)
	var text := "EVEN" if absf(lead) < 0.5 else "%d AHEAD" % roundi(lead) if lead > 0.0 else "%d BEHIND" % roundi(-lead)
	_text(Vector2(mid.x, y + 50), ("CATCH UP!  " if danger else "") + text, 34 if danger else 30, color, 0.5, Ui.TITLE)
	_text(Vector2(mid.x + HALF + 18, y + 16), "OUT AT %d" % race.gap, 22, Ui.DIM)


func _scoreboard(mid: Vector2) -> void:
	if session.race:
		_score()
		_tug(mid)
	elif session.land:
		_text(Vector2(64, 76), "LOW RUN  %.1f KM" % (session.run / 1000.0), 44, Ui.ORANGE, 0.0, Ui.TITLE)
		_text(Vector2(64, 116), "BEST  %.1f KM" % (maxf(session.settings.best_run_on(session.land.planet), session.run) / 1000.0), 32, Ui.DIM)
		_score()
		return
	if session.duel.practice:
		var best := session.settings.best_lap(session.world.arena.map)
		var gates := session.world.arena.gates.size()
		_text(Vector2(64, 76), "GATE %d / %d" % [session.next_gate + 1, gates], 44, Ui.ORANGE, 0.0, Ui.TITLE)
		_text(Vector2(64, 116), "LAP   " + ("--" if session.lap < 0.0 else clock_text(session.lap)), 32, Ui.WHITE)
		_text(Vector2(64, 150), "BEST  " + ("--" if best <= 0.0 else clock_text(best)), 32, Ui.DIM)
		return
	var duel := session.duel
	var ours := session.mine().team
	var teams := duel.fighters.size() > 2
	var names := ["YOUR TEAM", "ENEMY TEAM"]
	if not teams:
		names = [session.mine().title.to_upper(), duel.fighters[1 - session.me].title.to_upper()]
	var reach := 14 + duel.wins * 26 + 26
	for side in 2:
		var team := ours if side == 0 else 1 - ours
		var way := -1.0 if side == 0 else 1.0
		var color := Ui.WHITE if side == 0 else Ui.RED
		_text(Vector2(mid.x + way * reach, 62), names[side], 38, color, 1.0 if side == 0 else 0.0, Ui.TITLE)
		for i in duel.wins:
			_slab(mid.x + (14 + i * 26 if side else -38 - i * 26), 38, 18, 24, color if duel.score[team] > i else Color(1, 1, 1, 0.16))
		if teams: # one mark for each ship still flying
			var n := 0
			for f in duel.fighters:
				if f.team == team:
					var at := Vector2(mid.x + way * (reach + 8 + n * 24), 84)
					draw_circle(at, 7.0, (FRIEND if side == 0 else Ui.RED) if f.is_alive() else Color(1, 1, 1, 0.16), true, -1.0, true)
					n += 1


## The controls of whichever device is in use.
func _help() -> void:
	var c := session.controls
	var lines := [["FIRE", c.hint("fire")], ["TURN", c.turn_hint()], ["FORWARD / BACK", c.pair_hint("forward", "back")],
		["STRAFE", c.pair_hint("left", "right")], ["UP / DOWN", c.pair_hint("up", "down")], ["ROLL", c.pair_hint("roll_left", "roll_right")],
		["BOOST", c.hint("boost")], ["BRAKE", c.hint("brake")], ["COUPLED ON / OFF", c.hint("couple")],
		["SPEED LIMIT", c.pair_hint("limit_up", "limit_down")], ["VIEW", c.hint("view")]]
	if not c.using_pad or c.pad_binding("look") != "" and c.pad_binding("look_left") != "":
		lines.append(["LOOK AROUND", c.look_hint()])
	if session.duel.fighters.size() > 2:
		lines.append(["NEXT TARGET", c.hint("target")])
	if session.duel.practice:
		lines.append(["RESET", c.hint("reset")])
	lines.append(["HIDE THIS", c.hint("help")])
	var widest := 0.0
	for line: Array in lines:
		widest = maxf(widest, Ui.STRONG.get_string_size(line[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 23).x)
	var y := size.y - 34.0 - lines.size() * 29.0
	var split := size.x - 48.0 - widest
	draw_rect(Rect2(split - 186, y - 34, widest + 208, lines.size() * 29.0 + 22), Color(0.03, 0.06, 0.13, 0.55))
	for line: Array in lines:
		_text(Vector2(split - 14, y), line[0], 23, Ui.DIM, 1.0)
		_text(Vector2(split, y), line[1], 23, Ui.WHITE)
		y += 29.0
