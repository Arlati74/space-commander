class_name Hud
extends Control
## Flight instruments, drawn on a canvas that is always 1080 units tall or more.

const RING := 330.0 ## radius of the curved gauges
const STICK_RADIUS := 170.0
const RADAR_RANGE := 1600.0
const LINE := 3.0
const RUSH: Array[String] = ["", "BOOSTED ", "SUPER "] ## before the name of a trick, by how fast it was
const FRIEND := Color("7be08f")

var session: Session
var _toast := ""
var _toast_color := Ui.WHITE
var _toast_left := 0.0
var _big := ""
var _big_color := Ui.WHITE
var _big_left := 0.0
var _hit_left := 0.0
var _hit_kill := false
var _blocked_left := 0.0
var _map_spots := PackedVector2Array() ## canyon floor on the little map
var _feet := {} ## chunk -> where obstacles stand, in whole-world metres
var _feet_land: Surface
var _tricks: Array[Dictionary] = [] ## callouts for daring flying, newest first
var _score_bump := 0.0 ## the score swells when points arrive
var _lock := 0.0 ## eases to 1 while the guns hold the target
var _feed: Array[Dictionary] = [] ## who shot down whom, for a few seconds
var _hurt: Array[Dictionary] = [] ## {"from": world direction, "left": seconds}


const MAP_RANGE := 1800.0 ## metres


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


## A shot of the pilot's was stopped by the bubble around the alien carrier.
func blocked() -> void:
	_blocked_left = 1.2


func hit_marker(kill: bool) -> void:
	_hit_left = 0.5 if kill else 0.14
	_hit_kill = kill


## Points earned by flying low.
func trick(kind: String, points: int, times: int, rush := 0) -> void:
	var name: String = {"close": "CLOSE CALL", "thread": "THREADED", "wall": "WALL KISS", "ground": "GROUND KISS", "turret": "TURRET DESTROYED", "port": "EXHAUST PORT HIT", "crystal": "SUN CRYSTAL SHATTERED", "dive": "DEEP DIVE",
		"rex": "JAWS DODGED", "rex_down": "T. REX DOWN", "flock": "FLOCK SCATTERED", "geyser": "GEYSER RIDE", "outrun": "BLAST OUTRUN",
		"roll": "BARREL ROLL", "trick_roll": "TRICK ROLL", "traffic": "RUSH HOUR", "alley": "BACK ALLEY", "getaway": "GETAWAY CAR STOPPED",
		"drill": "UNDER THE DRILL", "digger": "THROUGH THE DIGGER", "breach": "BLASTED THROUGH", "maw": "TENTACLES DODGED", "maw_down": "THE MAW SLAIN",
		"workshop": "THROUGH THE WORKSHOP", "ice_cave": "OUT OF THE ICE", "bear": "UNDER THE PAW", "walrus": "WALRUSES DODGED", "gift": "PRESENT UNWRAPPED", "gift_by": "PRESENT DODGED"}[kind]
	var worth := "+%d" % points if session.chase == null else "+BOOST"
	_tricks.push_front({"text": "%s%s  %s" % [RUSH[rush], name, worth], "big": kind in ["thread", "trick_roll", "turret", "port", "crystal", "dive", "alley", "getaway", "rex", "rex_down", "outrun", "drill", "digger", "breach", "maw", "maw_down", "workshop", "ice_cave", "bear", "walrus", "gift"] or rush == 2, "times": times, "age": 0.0})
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
	_blocked_left = 0.0
	_lock = 0.0


func _process(dt: float) -> void:
	_toast_left -= dt
	_big_left -= dt
	_hit_left -= dt
	_blocked_left -= dt
	var holding := session.duel != null and session.flying() and session.mine().has_lock()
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
	if session.duel == null or session.tape and session.tape.covers():
		return
	var mid := (size * 0.5).floor()
	var me := session.mine()
	var scene := session.boarding
	if scene:
		_film(scene)
		if scene.power <= 0.0 or not _start_up(mid, me, scene.power):
			return
	if session.spectating():
		_spectate(mid)
	elif me.is_alive():
		if session.land:
			if session.race:
				_others()
			if session.chase and session.chase.phase == Duel.Phase.FIGHT:
				_target(mid)
			_height(mid)
			_turret_warning(mid)
			if session.land is Cretaceous:
				_asteroid(mid, session.land.impact)
				_predator(session.wilds.warned, session.wilds.hunter, "T. REX")
			elif session.land is Mine and not session.perils.gripped:
				_predator(session.perils.warned, session.perils.lair + Vector3(0, 60, 0), "THE MAW", session.perils.health)
			elif session.land is NorthPole:
				_paw_print(session.yule.warned, session.yule.beast)
				_gifts()
			_callouts(mid)
		elif session.duel.practice:
			_gate_marker(mid)
		elif session.mission:
			_giant_parts(mid)
			_others()
			_target(mid)
			if session.mission is Breach:
				BreachHud.warn(self, mid, session.mission)
			elif session.mission is Hunt:
				_hunger_warning(mid)
			else:
				_rail_warning(mid)
		else:
			_others()
			_target(mid)
		_velocity_marker()
		if not session.controls.using_pad: # a real stick needs no picture of one
			_stick(mid)
		_reticle(mid)
		_gauges(mid, me)
		_health(Vector2(64, size.y - 150), me)
		_radar(Vector2(mid.x, size.y - 118))
		_damage_arcs(mid)
		if not session.land and me.flight.position.length() > Arena.RADIUS and fmod(Time.get_ticks_msec() / 1000.0, 0.6) < 0.4:
			_text(Vector2(mid.x, 230), "LEAVING ARENA - TURN BACK", 44, Ui.RED, 0.5, Ui.STRONG)
		_pull_warning(mid)
	elif session.filming():
		_crash(session.crash_age)
	elif session.story and session.story.is_filming():
		pass
	elif session.watching >= 0:
		_text(Vector2(mid.x, size.y - 90), "WATCHING " + session.duel.fighters[session.watching].title.to_upper(), 40, _racer_color(session.watching) if session.duel.solo else FRIEND if session.duel.fighters[session.watching].team == session.mine().team else Ui.RED, 0.5, Ui.TITLE)
		if session.duel.fighters.size() > 2:
			_text(Vector2(mid.x, size.y - 54), "%s  NEXT" % session.controls.hint("target"), 26, Ui.DIM, 0.5)
	if session.online and scene == null and session.duel.phase == Duel.Phase.COUNTDOWN and session.duel.phase_left > Duel.COUNTDOWN + 0.3:
		_text(Vector2(mid.x, mid.y - 200), "WAITING FOR THE OTHER PILOTS", 34, Ui.ICE, 0.5)
	_scoreboard(mid)
	for i in _feed.size():
		_text(Vector2(size.x - 40, 86 + i * 34), _feed[i].text, 28, Color(_feed[i].color, minf(_feed[i].left, 1.0)), 1.0)
	if _toast_left > 0.0:
		_text(Vector2(mid.x, mid.y - 260), _toast, 38, Color(_toast_color, minf(_toast_left * 3.0, 1.0)), 0.5, Ui.STRONG)
	if _big_left > 0.0:
		_text(Vector2(mid.x, mid.y - 130), _big, 150, Color(_big_color, minf(_big_left * 3.0, 1.0)), 0.5, Ui.TITLE)
	if session.settings.show_fps:
		var lag := "   %d MS" % roundi(session.net.ping * 1000.0) if session.online and not session.net.is_host() else ""
		_text(Vector2(size.x - 24, 40), "%d FPS%s" % [Engine.get_frames_per_second(), lag], 26, Ui.DIM, 1.0)
	if session.settings.show_help and not session.spectating() and not (session.land and session.filming()) and not (session.story and session.story.is_filming()):
		_help()


## How much of the thrust it takes to stay clear of a black hole.
func _pull_warning(mid: Vector2) -> void:
	var strain := session.mine().flight.pull.length() / session.mine().stats.accel_down
	if strain < 0.45:
		return
	var late := strain >= 1.0
	if late and fmod(Time.get_ticks_msec() / 1000.0, 0.5) > 0.36:
		return
	_text(Vector2(mid.x, 230), "IT IS SUCKING YOU IN" if session.mission else "TOO CLOSE - BOOST AWAY" if late else "STRONG GRAVITY  %d%%" % roundi(strain * 100.0), 44 if late else 34, Ui.RED if late else Ui.ORANGE, 0.5, Ui.STRONG)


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


## Text on a baseline at `at`; align is 0 left, 0.5 centred, 1 right.
func _text(at: Vector2, text: String, font_size: int, color: Color, align := 0.0, font: Font = Ui.STRONG) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var p := Vector2(at.x - w * align, at.y)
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


func _on_screen(world: Vector3) -> Variant:
	var camera := session.camera
	if (camera.global_transform.affine_inverse() * world).z > -1.0:
		return null
	return camera.unproject_position(world)


## Where the ship's nose points, or null if that is out of view.
func _nose() -> Variant:
	var place := session.places[session.eye()]
	var eye := session.camera.position if session.settings.cockpit_view else place.origin
	return _on_screen(eye - place.basis.z * 700.0)


func _reticle(mid: Vector2) -> void:
	var nose: Variant = mid if session.settings.cockpit_view else _nose()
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
	if session.pilot.throttle_stays():
		_text(Vector2(mid.x - RING - 26, mid.y + 100), "THROTTLE %d%%" % roundi(session.pilot.throttle * 100), 24, Ui.ICE, 1.0)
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
## For someone who only watches: names over all ships, and how the one they follow is doing.
func _spectate(mid: Vector2) -> void:
	for i in session.duel.fighters.size():
		var f := session.duel.fighters[i]
		var spot: Variant = _on_screen(session.places[i].origin) if f.is_alive() and i != session.watching else null
		if spot == null or not Rect2(Vector2.ZERO, size).has_point(spot):
			continue
		var color := Color(Ui.ICE if session.duel.solo or f.team == 0 else Ui.RED, 0.9)
		var p: Vector2 = spot + Vector2(0, -26)
		draw_colored_polygon(PackedVector2Array([p, p + Vector2(-8, -11), p + Vector2(8, -11)]), color)
		_text(p + Vector2(0, -18), f.title.to_upper(), 24, color, 0.5)
	_text(Vector2(size.x - 40, 56), "SPECTATING", 30, Ui.DIM, 1.0)
	if session.watching < 0:
		return
	var seen := session.mine()
	if seen.is_alive():
		_health(Vector2(64, size.y - 150), seen)
	_text(Vector2(mid.x, size.y - 90), "WATCHING " + seen.title.to_upper(), 40, Ui.WHITE, 0.5, Ui.TITLE)
	if session.duel.fighters.size() > 1:
		_text(Vector2(mid.x, size.y - 54), "%s  NEXT" % session.controls.hint("target"), 26, Ui.DIM, 0.5)


func _others() -> void:
	for i in session.duel.fighters.size():
		var f := session.duel.fighters[i]
		if i == session.eye() or i == session.mine().target or not f.is_alive() or f.kind == Fighter.PART:
			continue
		var spot: Variant = _on_screen(session.places[i].origin)
		if spot == null or not Rect2(Vector2.ZERO, size).has_point(spot):
			continue
		var friendly := f.team == session.mine().team
		var color := Color(_racer_color(i) if session.duel.solo else FRIEND if friendly else Ui.RED, 0.85)
		var p: Vector2 = spot + Vector2(0, -26)
		draw_colored_polygon(PackedVector2Array([p, p + Vector2(-8, -11), p + Vector2(8, -11)]), color)
		if f.kind == Fighter.ALIEN: # too many for names
			continue
		var away := "  %d M" % roundi(session.places[i].origin.distance_to(session.places[session.eye()].origin)) if session.race else ""
		_text(p + Vector2(0, -18), f.title.to_upper() + away, 22, color, 0.5)


func _target(mid: Vector2) -> void:
	var foe := session.duel.foe_of(session.eye())
	if foe == null:
		return
	var place := session.places[session.mine().target].origin
	var distance := place.distance_to(session.places[session.eye()].origin)
	var spot: Variant = _on_screen(place)
	if spot == null or not Rect2(Vector2.ZERO, size).grow(-40).has_point(spot):
		_pointer(mid, place, Ui.RED, "%d M" % roundi(distance))
		_pips(null, distance)
		return
	var p: Vector2 = spot
	var lens := size.y / (2.0 * tan(deg_to_rad(session.camera.fov * 0.5)))
	var r := clampf(foe.stats.collision_radius * 1.3 / distance * lens, 20.0, 260.0)
	for s: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var c := p + s * r
		var arm := minf(r * 0.5, 22.0)
		_line(c, c - Vector2(s.x * arm, 0), Ui.RED)
		_line(c, c - Vector2(0, s.y * arm), Ui.RED)
	_text(p + Vector2(0, -r - 40), "%s  %d M" % [foe.title.to_upper(), roundi(distance)], 26, Ui.WHITE, 0.5)
	if foe.guard > 0.0:
		_text(p + Vector2(0, -r - 72), "JUST BACK - CANNOT BE HURT YET", 22, Ui.ICE, 0.5)
	if foe.stats.shield > 0.0:
		_bar(p.x - 52, p.y - r - 30, 104, 7, foe.shield / foe.stats.shield, Color("38b6ff"))
	var health := foe.hull / foe.stats.hull
	if foe.kind == Fighter.PART and (foe as Part).weak and session.mission is Siege: # behind it is the whole ship
		health = session.mission.hull / session.mission.hull_full
	_bar(p.x - 55, p.y - r - 20, 104, 7, health, Ui.RED)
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


## Aiming marks, one for each bolt speed on board. `p` is the target, or null
## while it is out of view.
## Lag: where shots are going, trailing the crosshair. Put the mark on the ship.
## Lead: where the target will be. Put the nose on the mark.
func _pips(p: Variant, distance: float) -> void:
	var me := session.mine()
	var trailing := session.settings.pip == "lag"
	var from: Variant = _nose() if trailing else p # what the mark belongs to
	if from == null:
		return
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
		var in_range: bool = p != null and distance < spec.range
		var color := Color(spec.color, 1.0 if in_range else 0.35)
		_trail(from, at, color)
		if me.locked[slot]:
			_locked_pip(at, color, rad_to_deg(me.gimbals[slot].angle_to(Vector3.FORWARD)) / (Duel.GIMBAL_HOLD * me.input.gimbal))
			continue
		draw_arc(at, 13.0, 0, TAU, 28, color, 3.0, true)
		if in_range:
			draw_circle(at, 2.5, color, true, -1.0, true)


## Ties an aiming mark to what it belongs to, stopping short of both.
func _trail(from: Vector2, at: Vector2, color: Color) -> void:
	var way := at - from
	if way.length() > 48.0:
		way = way.normalized()
		draw_line(from + way * 30.0, at - way * 16.0, Color(color, color.a * 0.45), 2.0, true)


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
	var note := "%d M" % roundi(at.distance_to(session.places[session.eye()].origin))
	var spot: Variant = _on_screen(at)
	if spot == null or not Rect2(Vector2.ZERO, size).grow(-40).has_point(spot):
		_pointer(mid, at, Ui.ORANGE, note)
		return
	var p: Vector2 = spot
	draw_polyline(PackedVector2Array([p + Vector2(0, -16), p + Vector2(16, 0), p + Vector2(0, 16), p + Vector2(-16, 0), p + Vector2(0, -16)]), Ui.ORANGE, 3.0, true)
	_text(p + Vector2(0, 44), note, 26, Ui.ORANGE, 0.5)


## Height above the ground, and a warning when the way ahead is solid.
func _height(mid: Vector2) -> void:
	var ship := session.mine().flight
	var above := maxf(session.land.above_ground(ship.position) - ship.extent(Vector3.DOWN), 0.0)
	var low := above < 25.0
	_text(Vector2(mid.x, mid.y + 292), "%d M" % roundi(above), 40, Ui.ORANGE if low else Ui.WHITE, 0.5, Ui.TITLE)
	_text(Vector2(mid.x, mid.y + 318), "ABOVE GROUND", 22, Ui.DIM, 0.5)
	var speed := ship.velocity.length()
	var free := session.land.ray(ship.position, ship.velocity / speed, speed * 0.75) if speed > 80.0 else INF
	if free < speed * 0.74 and session.land is Mine and session.perils.opens(ship.position + ship.velocity / speed * free, session.land as Mine):
		free = INF
	if free < speed * 0.74 and fmod(Time.get_ticks_msec() / 1000.0, 0.24) < 0.15:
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


## When the asteroid strikes, and then how close behind the blast is.
func _asteroid(mid: Vector2, impact: Impact) -> void:
	var y := 196.0 if session.race else 72.0
	var left := impact.countdown()
	if left >= 0.0:
		var soon := left < 6.0
		_text(Vector2(mid.x, y), "IMPACT IN %d" % ceili(left), 44 if soon else 34, Ui.RED if soon else Ui.ORANGE, 0.5, Ui.TITLE)
		_bar(mid.x - 130, y + 12, 260, 9, 1.0 - left / Impact.SECONDS[Impact.Phase.COMING], Ui.RED if soon else Ui.ORANGE)
		return
	if impact.phase != Impact.Phase.CHASE or impact.caught:
		return
	var close := impact.gap < Impact.DANGER
	var blink := close and fmod(Time.get_ticks_msec() / 1000.0, 0.22) < 0.1
	# The light of it reaches in from behind
	var glow := (1.0 - smoothstep(100.0, 1500.0, impact.gap)) * 0.42
	var low := size.y * 0.72
	draw_polygon(PackedVector2Array([Vector2(0, low), Vector2(size.x, low), size, Vector2(0, size.y)]), PackedColorArray([Color(1.0, 0.42, 0.1, 0.0), Color(1.0, 0.42, 0.1, 0.0), Color(1.0, 0.42, 0.1, glow), Color(1.0, 0.42, 0.1, glow)]))
	if impact.time > Impact.RACE_THERE:
		_text(Vector2(mid.x, y), "BLAST %d M BEHIND" % maxi(roundi(impact.gap), 0), 48 if close else 40, Ui.WHITE if blink else Ui.RED if close else Ui.ORANGE, 0.5, Ui.TITLE)
		_bar(mid.x - 200, y + 14, 400, 12, clampf(impact.gap / 1600.0, 0.0, 1.0), Ui.RED if close else Ui.ORANGE)
		_text(Vector2(mid.x, y + 54), "%s  BOOST     SAFE IN %d" % [session.controls.hint("boost"), ceili(Impact.SECONDS[Impact.Phase.CHASE] - impact.time)], 26, Ui.WHITE, 0.5)


## Where something with teeth is waiting: `whole` in whole-world metres, `left` seconds before one is there.
func _predator(left: float, whole: Vector3, title: String, health := -1.0) -> void:
	if left <= 0.0:
		return
	var at := whole - session.land.shift()
	var spot: Variant = _on_screen(at)
	if spot == null:
		return
	var blink := fmod(Time.get_ticks_msec() / 1000.0, 0.2) < 0.12
	var wide := 54.0 + 60.0 * left
	for turn: float in [0.25, 1.75, 3.35, 4.9]:
		draw_arc(spot, wide, turn, turn + 1.0, 16, Color(Ui.RED, 0.95 if blink else 0.55), 6.0, true)
	_text(spot + Vector2(0, -wide - (22 if health >= 0.0 else 16)), title, 34, Ui.RED, 0.5, Ui.TITLE)
	if health >= 0.0: # it can be shot
		var bar := Rect2(spot + Vector2(-60, -wide - 12), Vector2(120, 9))
		draw_rect(bar, Color(Ui.RED, 0.3))
		draw_rect(Rect2(bar.position, Vector2(120.0 * health, 9)), Ui.RED)
		_text(spot + Vector2(0, -wide - 58), "SHOOT IT OR GO ROUND", 28, Ui.RED, 0.5, Ui.STRONG)


## Where a bear or a walrus is about to move: a small mark over it, as there are many of them.
func _paw_print(left: float, whole: Vector3) -> void:
	if left <= 0.0:
		return
	var spot: Variant = _on_screen(whole - session.land.shift() + Vector3(0, 45, 0))
	if spot == null:
		return
	var tone := Color(Ui.ORANGE, 0.8 * minf(left * 3.0, 1.0))
	draw_colored_polygon(PackedVector2Array([spot + Vector2(-13, -20), spot + Vector2(13, -20), spot + Vector2(0, 0)]), tone)


## Presents in the way, which can be shot.
func _gifts() -> void:
	var ship := session.mine().flight
	for gift in session.yule.gifts:
		var at := gift.at - session.land.shift()
		var away := at.distance_to(ship.position)
		var spot: Variant = _on_screen(at)
		if spot == null or away > 1900.0 or (at - ship.position).dot(ship.velocity) < 0.0:
			continue
		var wide := clampf(16000.0 / away, 18.0, 120.0)
		var tone := Color(Ui.ORANGE, 0.85 * smoothstep(1900.0, 1500.0, away))
		for x: float in [-1.0, 1.0]:
			for y: float in [-1.0, 1.0]:
				var corner: Vector2 = spot + Vector2(x, y) * wide
				draw_polyline(PackedVector2Array([corner - Vector2(x * wide * 0.4, 0), corner, corner - Vector2(0, y * wide * 0.4)]), tone, 3.0, true)


## Names each trick high above the aim, clear of the warnings.
func _callouts(mid: Vector2) -> void:
	for i in _tricks.size():
		var t: Dictionary = _tricks[i]
		var arrive := 1.0 - clampf(t.age / 0.15, 0.0, 1.0)
		var seen := clampf((1.8 - t.age) * 2.5, 0.0, 1.0) * (1.0 - 0.35 * i)
		var font_size := roundi((58 if t.big else 46) * (1.0 if i == 0 else 0.7) * (1.0 + 0.35 * arrive))
		var color := Ui.ORANGE if t.big else Ui.WHITE if i == 0 else Ui.ICE
		_text(Vector2(mid.x, mid.y - (274 if session.race else 334) - i * 46), t.text, font_size, Color(color, seen), 0.5, Ui.TITLE)


## Score, best score, and the combo with its time running out.
func _score() -> void:
	if session.spectating(): # only the points are known of someone else
		_text(Vector2(64, 76), "SCORE  %d" % roundi(session.race.points[session.eye()]), 44, Ui.WHITE, 0.0, Ui.TITLE)
		return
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


## The canyons around the ship, seen from above with the nose pointing up.
func _canyon_map(at: Vector2, w: float, tilt: float) -> void:
	const ACROSS := 10
	var land := session.land
	var place := session.places[session.eye()]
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
			if i != session.eye() and f.is_alive():
				var off := session.places[i].origin - place.origin
				var spot := (Vector2(off.x, off.z) / MAP_RANGE).limit_length(0.94)
				var p := at + Vector2(spot.dot(right), -spot.dot(ahead) * tilt) * w
				draw_circle(p, 7.0, Ui.INK, true, -1.0, true)
				draw_circle(p, 5.0, _racer_color(session.duel.fighters.find(f)) if session.duel.solo else FRIEND if f.team == session.mine().team else Ui.RED, true, -1.0, true)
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
			# What stands on roofs is not in the way, and the lanes between the giant trees show as such.
			if o.kind != "conifer" and (o.kind != "" or not land is Megacity):
				feet.append(Vector2(o.at.x, o.at.z))
		_feet[wanted] = feet


## A flat disc seen at an angle. Stalks show how far above or below things are.
func _radar(at: Vector2) -> void:
	var w := 128.0
	var tilt := 0.42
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
	var inverse := session.places[session.eye()].affine_inverse()
	if session.duel.practice:
		_blip(at, w, tilt, inverse * session.gate_position(), Ui.ORANGE)
		return
	for i in session.duel.fighters.size():
		var f := session.duel.fighters[i]
		if f.kind == Fighter.PART:
			if f.is_alive():
				_blip(at, w, tilt, inverse * session.places[i].origin, _part_color(f), 5.0)
			continue
		if i != session.eye() and f.is_alive():
			var color := _racer_color(i) if session.duel.solo else FRIEND if f.team == session.mine().team else Ui.RED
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


func _damage_arcs(mid: Vector2) -> void:
	for h in _hurt:
		var local: Vector3 = session.camera.global_basis.inverse() * h.from
		var flat := Vector2(local.x, -local.y)
		if flat.length() < 0.12:
			flat = Vector2.DOWN if local.z > 0.0 else Vector2.UP
		var angle := flat.angle()
		draw_arc(mid, 215.0, angle - 0.32, angle + 0.32, 20, Color(Ui.RED, minf(h.left * 1.6, 0.9)), 10.0, true)


## Everyone for themselves: the one to catch stands out.
func _racer_color(who: int) -> Color:
	if session.chase: # the one on the run, those after you, and those who hunt with you
		return Ui.ORANGE if who == session.chase.runner else Ui.RED if session.eye() == session.chase.runner else FRIEND
	if session.brawl: # all are enemies, and one of them leads
		return Ui.ORANGE if who == session.brawl.leader() else Ui.RED
	return Ui.ORANGE if session.race.ahead[session.eye()] == who else Ui.ICE


static func nth(n: int) -> String:
	return "%d%s" % [n, {1: "ST", 2: "ND", 3: "RD"}.get(n, "TH")]


## The place in a race of everyone for themselves, and how far it is to the racer right
## ahead. A full bar means out. After that, those of whoever is being watched.
func _chase(mid: Vector2) -> void:
	var race := session.race
	var who := session.eye() if session.flying() else session.watching
	if who < 0 or race.flying() < 2:
		return
	var late := race.behind(who)
	var share := clampf(late / race.limit[who], 0.0, 1.0)
	const HALF := 260.0
	var y := 104.0
	var danger := share > Race.LATE
	var blink := danger and fmod(Time.get_ticks_msec() / 1000.0, 0.4) < 0.2
	var color := FRIEND if late <= 0.0 else Ui.WHITE if blink else Ui.RED if danger else Ui.ORANGE
	_slab(mid.x - HALF, y, HALF * 2.0, 16, Color(0.03, 0.06, 0.13, 0.7))
	if share > 0.004:
		_slab(mid.x - HALF, y, HALF * 2.0 * share, 16, color)
	_text(Vector2(mid.x - HALF - 18, y + 18), nth(race.place_of(who)), 52, Ui.WHITE, 1.0, Ui.TITLE)
	_text(Vector2(mid.x - HALF - 18, y + 46), "OF %d" % race.flying(), 24, Ui.DIM, 1.0)
	var text := "EVEN"
	if race.ahead[who] >= 0:
		text = "%d BEHIND %s" % [ceili(late), race.fighters[race.ahead[who]].title.to_upper()]
	elif late < 0.0:
		text = "%d AHEAD" % roundi(-late)
	_text(Vector2(mid.x, y + 50), ("CATCH UP!  " if danger else "") + text, 34 if danger else 30, color, 0.5, Ui.TITLE)
	if race.ahead[who] >= 0:
		_text(Vector2(mid.x + HALF + 18, y + 16), "OUT AT %d" % race.limit[who], 22, Ui.DIM)


## Who is on the run and for how long, and how long there is to go.
func _hunt(mid: Vector2) -> void:
	var chase := session.chase
	var flight := chase.phase == Duel.Phase.FIGHT
	var soon := flight and chase.left < 10.5
	_text(Vector2(mid.x, 74), short_time(ceili(chase.left)), 60, Ui.RED if soon else Ui.WHITE, 0.5, Ui.TITLE)
	var order := chase.standings()
	for n in order.size():
		var i: int = order[n]
		var f := chase.fighters[i]
		if f.gone:
			continue
		var y := 70.0 + n * 38.0
		var mine := i == session.me
		var running := i == chase.runner
		if mine:
			_slab(52, y - 28, 372, 36, Color(0.03, 0.06, 0.13, 0.6))
		var color := Ui.ORANGE if running else Ui.WHITE if mine else Ui.ICE if f.is_alive() else Ui.DIM
		_text(Vector2(64, y), "%d" % (n + 1), 28, color, 0.0, Ui.TITLE)
		_text(Vector2(96, y), f.title.to_upper(), 30, color)
		_text(Vector2(410, y), short_time(floori(chase.points[i])), 30, color, 1.0, Ui.TITLE)
		if running:
			draw_colored_polygon(PackedVector2Array([Vector2(434, y - 21), Vector2(450, y - 11), Vector2(434, y - 1)]), Ui.ORANGE)
	if not flight or session.spectating() and chase.runner < 0:
		return
	var on_run := session.eye() == chase.runner and not session.spectating()
	var at := Vector2(mid.x, 116)
	if chase.runner < 0:
		_text(at, "NOBODY IS ON THE RUN", 34, Ui.WHITE, 0.5, Ui.TITLE)
	elif on_run and session.flying():
		var blink := fmod(Time.get_ticks_msec() / 1000.0, 0.5) < 0.3
		if not chase.on_the_clock():
			_text(at, "TOO HIGH - YOUR TIME HAS STOPPED", 38, Ui.RED if blink else Ui.WHITE, 0.5, Ui.TITLE)
		else:
			_text(at, "YOU ARE ON THE RUN  %s" % short_time(floori(chase.stint)), 38, Ui.ORANGE, 0.5, Ui.TITLE)
		var least := INF
		for i in chase.fighters.size():
			if i != chase.runner and chase.fighters[i].is_alive():
				least = minf(least, session.places[i].origin.distance_to(session.places[session.eye()].origin))
		if chase.guard > 0.0:
			_text(at + Vector2(0, 40), "THEY CANNOT HIT YOU YET  %d" % ceili(chase.guard), 28, Ui.ICE, 0.5)
		elif chase.held(0 if chase.runner != 0 else 1):
			_text(at + Vector2(0, 40), "THEY START IN %d" % ceili(Chase.HOLD - chase.clock), 28, Ui.ICE, 0.5)
		elif least < INF:
			_text(at + Vector2(0, 40), "NEAREST HUNTER  %d M" % roundi(least), 28, Ui.RED if least < 500.0 and blink else Ui.WHITE, 0.5)
	else:
		var name := chase.fighters[chase.runner].title.to_upper()
		_text(at, "%s %s" % ["ON THE RUN:" if session.spectating() else "HUNT", name], 38, Ui.ORANGE, 0.5, Ui.TITLE)
		if chase.held(session.eye()) and not session.spectating():
			_text(at + Vector2(0, 40), "YOU START IN %d" % ceili(Chase.HOLD - chase.clock), 28, Ui.ICE, 0.5)
		elif chase.guard > 0.0:
			_text(at + Vector2(0, 40), "CANNOT BE HIT YET  %d" % ceili(chase.guard), 28, Ui.ICE, 0.5)


## Minutes and seconds.
static func short_time(seconds: int) -> String:
	return "%d:%02d" % [seconds / 60, seconds % 60]


## Who is ahead in a race, as a bar between both sides. Full to one end, and that side is out.
func _tug(mid: Vector2) -> void:
	var race := session.race
	var ours := [-INF, -INF] # best points still flying on each side
	for i in race.points.size():
		if race.fighters[i].is_alive():
			var side := int(race.fighters[i].team != session.mine().team)
			ours[side] = maxf(ours[side], race.points[i])
	var flying := session.flying()
	var mine: float = race.points[session.eye()] if flying else ours[0]
	if mine == -INF or ours[1] == -INF:
		return
	var lead: float = mine - ours[1]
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


## The kills of everyone in a free for all, and how many win it.
func _tally(mid: Vector2) -> void:
	var brawl := session.brawl
	var order := brawl.standings()
	for n in order.size():
		var i: int = order[n]
		var f := brawl.fighters[i]
		if f.gone:
			continue
		var y := 70.0 + n * 38.0
		var mine := i == session.eye()
		if mine:
			_slab(52, y - 28, 372, 36, Color(0.03, 0.06, 0.13, 0.6))
		var color := Ui.WHITE if mine else Ui.ORANGE if i == brawl.leader() else Ui.ICE if f.is_alive() else Ui.DIM
		_text(Vector2(64, y), "%d" % (n + 1), 28, color, 0.0, Ui.TITLE)
		_text(Vector2(96, y), f.title.to_upper(), 30, color)
		_text(Vector2(410, y), "%d" % brawl.score[i], 32, color, 1.0, Ui.TITLE)
	var who := session.eye()
	var most := 0 # among the others
	for i in brawl.score.size():
		if i != who:
			most = maxi(most, brawl.score[i])
	var ours := brawl.score[who]
	_text(Vector2(mid.x, 66), "%d / %d" % [ours, brawl.wins], 56, Ui.WHITE, 0.5, Ui.TITLE)
	var close := maxi(ours, most) >= brawl.wins - 1 and brawl.phase == Duel.Phase.FIGHT
	var note := "ONE MORE KILL WINS" if close and ours >= most else "%s NEEDS ONE MORE KILL" % brawl.fighters[brawl.score.find(most)].title.to_upper() if close else "KILLS"
	_text(Vector2(mid.x, 98), note, 26, Ui.ORANGE if close else Ui.DIM, 0.5)
	if brawl.phase != Duel.Phase.FIGHT or session.spectating():
		return
	if not session.flying():
		_text(Vector2(mid.x, size.y - 120), "BACK IN %d" % clampi(ceili(Brawl.AWAY - session.crash_age), 1, 9), 44, Ui.WHITE, 0.5, Ui.TITLE)
	elif session.mine().guard > 0.0:
		_text(Vector2(mid.x, 146), "NOBODY CAN HURT YOU UNTIL YOU FIRE  %d" % ceili(session.mine().guard), 28, Ui.ICE, 0.5)


# The mission -------------------------------------------------------------------------------

static func _part_color(f: Fighter) -> Color:
	if f.title in ["SWARM", "THE KEY", "TOOTH", "GIANT KEY"]:
		return VaultView.GOLD
	if (f as Part).stats.collision_radius > Part.CORE: # of the Leviathan
		return LeviathanView.HEART if (f as Part).weak else LeviathanView.SORE
	return CarrierView.WEAK if (f as Part).weak else CarrierView.POWER


## A diamond on everything on the giant that has to be shot, seen through walls, and the way
## to the giant when it is out of view.
func _giant_parts(mid: Vector2) -> void:
	var m := session.mission
	if m is Breach:
		BreachHud.mark(self, mid, m)
		return
	if m.phase != Duel.Phase.FIGHT and m.phase != Duel.Phase.COUNTDOWN:
		return
	if m is Hunt and _way_in(mid, m):
		return
	var here := session.places[session.eye()].origin
	var seen := false
	for i in range(m.pilots + m.slots, m.fighters.size()):
		if not m.fighters[i].is_alive():
			continue
		var place := session.places[i].origin
		var spot: Variant = _on_screen(place)
		if spot == null or not Rect2(Vector2.ZERO, size).grow(-20).has_point(spot):
			continue
		seen = true
		if i == session.mine().target:
			continue
		var far := place.distance_to(here)
		var color := Color(_part_color(m.fighters[i]), 0.95)
		var r := clampf(4200.0 / far, 8.0, 15.0)
		var p: Vector2 = spot
		draw_polyline(PackedVector2Array([p + Vector2(0, -r), p + Vector2(r, 0), p + Vector2(0, r), p + Vector2(-r, 0), p + Vector2(0, -r)]), color, 3.0, true)
		if far < 900.0:
			_text(p + Vector2(0, r + 24), "%d M" % roundi(far), 22, color, 0.5)
	if m is Hunt:
		if not seen and m.prey != session.me:
			_pointer(mid, m.giant_place(), LeviathanView.SORE, "LEVIATHAN")
		if _blocked_left > 0.0:
			_text(Vector2(mid.x, mid.y + 250), "ITS HIDE IS TOO THICK - SHOOT THE GLOWING SORES", 32, Color(LeviathanView.SORE, minf(_blocked_left * 2.0, 1.0)), 0.5, Ui.STRONG)
		return
	if not seen:
		_pointer(mid, Carrier.PLACE, CarrierView.POWER if m.shield_up else CarrierView.WEAK, "CARRIER")
	if _blocked_left > 0.0 and m.shield_up and not m.is_inside(session.eye()):
		_text(Vector2(mid.x, mid.y + 250), "THE SHIELD STOPS YOUR SHOTS - FLY INSIDE", 32, Color(CarrierView.POWER, minf(_blocked_left * 2.0, 1.0)), 0.5, Ui.STRONG)


## Once all sores are gone: where the mouth is, or the heart, or the way out. True if so.
func _way_in(mid: Vector2, m: Hunt) -> bool:
	if m.sores_left() > 0 or m.mood == Hunt.Mood.DEAD:
		return m.mood == Hunt.Mood.DEAD
	var here := session.places[session.eye()].origin
	var mouth := m.beast.frame(Leviathan.NECK, m.arena.time)
	var inside := m.is_inside(session.eye())
	var closing := m.mood == Hunt.Mood.GAPE and m.mood_left < Hunt.WARNING
	var goal := mouth * Vector3(0, -16, -190)
	var word := "MOUTH"
	var color := LeviathanView.HEART
	if inside and closing:
		word = "OUT"
		goal = mouth * Vector3(0, -30, -330)
		color = Ui.WHITE
	elif inside:
		word = "HEART"
		goal = session.places[m.fighters.size() - 1].origin
	elif m.mood != Hunt.Mood.GAPE:
		color = Color(color, 0.6)
	var spot: Variant = _on_screen(goal)
	if spot == null or not Rect2(Vector2.ZERO, size).grow(-20).has_point(spot):
		_pointer(mid, goal, color, word)
	elif session.mine().target < 0 or session.duel.fighters[session.mine().target].kind != Fighter.PART:
		var p: Vector2 = spot
		draw_arc(p, 34.0, 0.0, TAU, 40, color, 4.0, true)
		_text(p + Vector2(0, 62), "%s  %d M" % [word, roundi(goal.distance_to(here))], 24, color, 0.5)
	if closing and (inside or here.distance_to(goal) < 500.0) and fmod(Time.get_ticks_msec() / 1000.0, 0.4) < 0.28:
		_text(Vector2(mid.x, mid.y - 310), "GET OUT  -  %d" % ceili(m.mood_left) if inside else "ITS JAWS ARE CLOSING  -  %d" % ceili(m.mood_left), 50, Ui.RED, 0.5, Ui.STRONG)
	elif _blocked_left > 0.0 and not inside:
		_text(Vector2(mid.x, mid.y + 250), "ITS HEART CAN ONLY BE HIT FROM INSIDE", 32, Color(LeviathanView.HEART, minf(_blocked_left * 2.0, 1.0)), 0.5, Ui.STRONG)
	return true


## It has picked someone to eat.
func _hunger_warning(mid: Vector2) -> void:
	var m := session.mission as Hunt
	var lunging := m.mood == Hunt.Mood.LUNGE
	if m.phase != Duel.Phase.FIGHT or not lunging and m.mood != Hunt.Mood.STALK:
		return
	var mouth := m.beast.frame(0.0, m.arena.time)
	var at_me := m.prey == session.me
	var local := mouth.affine_inverse() * session.mine().flight.position
	if not at_me and (local.z > 80.0 or local.z < -800.0 or Vector2(local.x, local.y).length() > 260.0):
		return
	var blink := fmod(Time.get_ticks_msec() / 1000.0, 0.14 if lunging else 0.4) < (0.08 if lunging else 0.26)
	var color := Ui.RED if lunging else Ui.ORANGE
	var at := Vector2(mid.x, mid.y - 310)
	if blink:
		_text(at, "BREAK AWAY TO THE SIDE" if lunging else "IT IS COMING FOR YOU" if at_me else "YOU ARE IN ITS WAY", 50 if lunging else 40, color, 0.5, Ui.STRONG)
	var share := 1.0 if lunging else clampf(1.0 - m.mood_left / float(m.level.stalk), 0.0, 1.0)
	_bar(mid.x - 190, at.y + 14, 380, 13, share, color)
	var there := mouth * Vector3(0, 0, 170) # the middle of its head
	var spot: Variant = _on_screen(there)
	if spot == null or not Rect2(Vector2.ZERO, size).has_point(spot):
		_pointer(mid, there, color, "JAWS")


## Someone is about to be shot at with the one gun that needs a single hit.
func _rail_warning(mid: Vector2) -> void:
	var m := session.mission as Siege
	if m.rail == Siege.Rail.COOLING or m.phase != Duel.Phase.FIGHT:
		return
	var locked := m.rail == Siege.Rail.LOCKED
	var line := m.rail_line()
	var here := session.mine().flight.position
	var near := Geometry3D.get_closest_point_to_segment(here, line[0], line[1]).distance_to(here)
	if m.rail_target != session.me and near > 90.0:
		return
	var blink := fmod(Time.get_ticks_msec() / 1000.0, 0.14 if locked else 0.4) < (0.08 if locked else 0.26)
	var left := m.rail_left + (0.0 if locked else float(m.level.lock))
	var full: float = m.level.charge
	var at := Vector2(mid.x, mid.y - 200)
	if blink:
		_text(at, "RAILGUN LOCKED - BREAK AWAY" if locked else "RAILGUN AIMING AT YOU" if m.rail_target == session.me else "YOU ARE IN THE LINE OF FIRE", 50 if locked else 40, Ui.RED if locked else Ui.ORANGE, 0.5, Ui.STRONG)
	_bar(mid.x - 190, at.y + 14, 380, 13, clampf(1.0 - left / full, 0.0, 1.0), Ui.RED if locked else Ui.ORANGE)
	var wide := lerpf(360.0, 225.0, clampf(1.0 - left / full, 0.0, 1.0))
	for side: float in [-1.0, 1.0]:
		for up: float in [-1.0, 1.0]:
			var corner := mid + Vector2(side * wide * 1.3, up * wide * 0.74)
			if not locked or blink:
				_line(corner, corner - Vector2(side * 80, 0), Ui.RED if locked else Ui.ORANGE, 6.0)
				_line(corner, corner - Vector2(0, up * 52), Ui.RED if locked else Ui.ORANGE, 6.0)


## What is left of the giant, what to do next, and how the squad is doing.
func _operation(mid: Vector2) -> void:
	var m := session.mission
	if m is Breach:
		BreachHud.state(self, mid, m)
	elif m is Hunt:
		_hunt_state(mid, m)
	else:
		_siege_state(mid, m)
	for i in m.pilots:
		var f := m.fighters[i]
		if f.gone:
			continue
		var y := 70.0 + i * 38.0
		var color := Ui.WHITE if i == session.eye() else FRIEND if f.is_alive() else Ui.DIM
		_text(Vector2(64, y), f.title.to_upper(), 30, color)
		if f.is_alive():
			_bar(280, y - 19, 110, 14, f.hull / f.stats.hull, Ui.RED if f.hull < f.stats.hull * 0.3 else color)
		else:
			var holds: bool = m is Breach and session.story and session.story.is_empty_ship(i) and not (m as Breach).gone
			_text(Vector2(394, y), "AT THE LOCK" if holds else "LOST", 26, Ui.ORANGE if holds else Ui.DIM, 1.0)
	var y := 70.0 + m.pilots * 38.0
	_text(Vector2(64, y + 6), "SPARE SHIPS", 26, Ui.DIM)
	_text(Vector2(394, y + 8), "%d" % m.lives, 38, Ui.RED if m.lives == 0 else Ui.ORANGE, 1.0, Ui.TITLE)
	_text(Vector2(64, y + 42), "WAVE", 26, Ui.DIM)
	_text(Vector2(394, y + 44), "%d" % m.wave, 34, Ui.WHITE, 1.0, Ui.TITLE)
	if m.phase != Duel.Phase.FIGHT or session.spectating() or session.boarding:
		return
	if session.story and session.story.is_empty_ship(session.me):
		return
	if not session.flying():
		if session.stranded:
			_text(Vector2(mid.x, size.y - 130), "NO SPARE SHIPS LEFT - YOUR SQUAD FIGHTS ON" if m.pilots > 1 else "NO SPARE SHIPS LEFT", 40, Ui.RED, 0.5, Ui.TITLE)
		else:
			_text(Vector2(mid.x, size.y - 130), "BACK IN %d" % clampi(ceili(Mission.AWAY - session.crash_age), 1, 9), 44, Ui.WHITE, 0.5, Ui.TITLE)
	elif session.mine().guard > 0.0:
		_text(Vector2(mid.x, mid.y - 215), "NOBODY CAN HURT YOU UNTIL YOU FIRE  %d" % ceili(session.mine().guard), 28, Ui.ICE, 0.5)


func _siege_state(mid: Vector2, m: Siege) -> void:
	const HALF := 280.0
	if m.shield_up:
		_text(Vector2(mid.x, 58), "ALIEN CARRIER  -  SHIELD", 34, Ui.WHITE, 0.5, Ui.TITLE)
		for n in Carrier.GENERATORS.size():
			var f := m.fighters[m.pilots + m.slots + n]
			var x := mid.x + (n - 2.5) * 88.0 - 40.0
			_bar(x, 74, 76, 17, f.hull / f.stats.hull if f.is_alive() else 0.0, CarrierView.POWER)
	else:
		_text(Vector2(mid.x, 58), "ALIEN CARRIER  -  HULL", 34, Ui.WHITE, 0.5, Ui.TITLE)
		_bar(mid.x - HALF, 74, HALF * 2.0, 17, m.hull / m.hull_full, CarrierView.WEAK)
		for share in Siege.STAGES: # where pieces come off
			_slab(mid.x - HALF + HALF * 2.0 * share, 70, 4, 25, Ui.WHITE)
	if m.phase == Duel.Phase.FIGHT:
		var inside := not session.spectating() and session.flying() and m.is_inside(session.eye())
		var left := m.generators_left()
		var note := "DESTROY THE HULL - WEAK SPOTS GLOW ORANGE" if not m.shield_up else "SHOOT THE %d BRIGHT GENERATORS" % left if inside and left > 1 else "SHOOT THE LAST GENERATOR" if inside else "FLY INTO THE BUBBLE"
		_text(Vector2(mid.x, 122), note, 26, Ui.ORANGE, 0.5)


func _hunt_state(mid: Vector2, m: Hunt) -> void:
	const HALF := 280.0
	var left := m.sores_left()
	if left > 0:
		_text(Vector2(mid.x, 58), "LEVIATHAN  -  SORES", 34, Ui.WHITE, 0.5, Ui.TITLE)
		for n in Leviathan.SORES.size():
			var f := m.fighters[m.first_part() + n]
			_bar(mid.x + (n - 3.5) * 74.0 - 32.0, 74, 64, 17, f.hull / f.stats.hull if f.is_alive() else 0.0, LeviathanView.SORE)
	else:
		_text(Vector2(mid.x, 58), "LEVIATHAN  -  HEART", 34, Ui.WHITE, 0.5, Ui.TITLE)
		_bar(mid.x - HALF, 74, HALF * 2.0, 17, m.heart().hull / m.heart().stats.hull, LeviathanView.HEART)
	if m.phase != Duel.Phase.FIGHT:
		return
	var inside := not session.spectating() and session.flying() and m.is_inside(session.eye())
	var note := "SHOOT THE GLOWING SORES, AND STAY AWAY FROM ITS MOUTH" if left > 1 else "SHOOT THE LAST SORE" if left == 1 else ""
	if left == 0:
		match m.mood:
			Hunt.Mood.THROES: note = "ITS MOUTH OPENS IN %d" % ceili(m.mood_left)
			Hunt.Mood.SHUT: note = "ITS MOUTH OPENS AGAIN IN %d" % ceili(m.mood_left)
			_: note = ("SHOOT THE HEART" if inside else "FLY INTO ITS MOUTH AND SHOOT THE HEART") + "  -  JAWS CLOSE IN %d" % ceili(m.mood_left)
	_text(Vector2(mid.x, 122), note, 26, Ui.RED if m.mood == Hunt.Mood.GAPE and m.mood_left < Hunt.WARNING else Ui.ORANGE, 0.5)


func _scoreboard(mid: Vector2) -> void:
	if session.mission:
		_operation(mid)
		return
	if session.brawl:
		_tally(mid)
		return
	if session.chase:
		_hunt(mid)
		return
	if session.race:
		_score()
		if session.duel.solo:
			_chase(mid)
		else:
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
	var watched := session.spectating()
	var ours := 0 if watched and not session.duel.solo else session.mine().team
	var teams := duel.fighters.size() > 2
	var names := ["YOUR TEAM", "ENEMY TEAM"] if not watched else [session.side_name(0), session.side_name(1)] if duel.score.size() == 2 and not session.duel.solo else []
	var rival := 1 - ours
	var solo := session.duel.solo
	if solo: # against whoever has won the most rounds
		rival = -1
		for i in duel.score.size():
			if i != ours and (rival < 0 or duel.score[i] > duel.score[rival]):
				rival = i
		names = [session.mine().title.to_upper() if watched else "YOU", duel.fighters[rival].title.to_upper() if duel.score[rival] > 0 else "THE OTHERS"]
		teams = false
	elif not teams and not watched:
		names = [session.mine().title.to_upper(), duel.fighters[1 - session.eye()].title.to_upper()]
	var reach := 14 + duel.wins * 26 + 26
	for side in 2:
		var team := ours if side == 0 else rival
		var way := -1.0 if side == 0 else 1.0
		var color := Ui.WHITE if side == 0 else Ui.ICE if solo else Ui.RED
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


static func clock_text(t: float) -> String:
	return "%d:%05.2f" % [int(t / 60.0), fmod(t, 60.0)]


## The controls of whichever device is in use.
func _help() -> void:
	var c := session.controls
	var lines := [["FIRE", c.hint("fire")], ["TURN", c.turn_hint()], ["FORWARD / BACK", c.pair_hint("forward", "back")],
		["STRAFE", c.pair_hint("left", "right")], ["UP / DOWN", c.pair_hint("up", "down")], ["ROLL", c.roll_hint()],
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
