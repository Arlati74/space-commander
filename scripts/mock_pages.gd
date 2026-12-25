class_name MockPages
extends Control
## The planned look of the menus, drawn as still pictures.

const TEXT := Color("f3f6fa")
const MUTE := Color("a9b7c9")
const FAINT := Color("7387a0")
const INK := Color("0b1019")
const ORANGE := Color("ff7a1f")
const GOOD := Color("7fe3a1")
const BAD := Color("ff6b78")
const M := 80.0

var LOGO: Font = load("res://fonts/barlow-condensed-latin-800-italic.woff2")
var HEAD: Font = load("res://fonts/barlow-condensed-latin-700-normal.woff2")
var BOLD: Font = load("res://fonts/barlow-latin-600-normal.woff2")
var BODY: Font = load("res://fonts/barlow-latin-500-normal.woff2")

var W := 1920.0
var H := 1280.0
var page := ""
var place: Hangar
var camera: Camera3D
var _ink := Control.new()
var _thumbs := {}
var _kept: Array[Texture2D] = []
var _glass: Array[Rect2] = []


func build(id: String, hangar: Hangar, eye: Camera3D, bare: bool) -> void:
	page = id
	place = hangar
	camera = eye
	var root := (Engine.get_main_loop() as SceneTree).root
	H = root.get_visible_rect().size.y
	W = root.get_visible_rect().size.x
	size = Vector2(W, H)
	call("_place_" + page.get_slice("_", 0))
	if bare:
		return
	if page == "title":
		_shade(Rect2(0, 0, 1100, H), Color(0.01, 0.02, 0.05, 0.86), false)
	else:
		_shade(Rect2(0, 0, W, 320), Color(0.01, 0.02, 0.05, 0.94), true)
	_shade(Rect2(0, H - 170, W, 170), Color(0.01, 0.02, 0.05, 0.85), true, true)
	call("_plan_" + page)
	for r in _glass:
		var pane := ColorRect.new()
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/frost_glass.gdshader")
		m.set_shader_parameter("extent", r.size)
		pane.material = m
		pane.position = r.position
		pane.size = r.size
		add_child(pane)
	_ink.size = size
	_ink.draw.connect(func() -> void: call("_draw_" + page))
	add_child(_ink)


# Scenes ------------------------------------------------------------------------------

func _ship(id: String, decal: String, colors: Array, number: int, guns := ["pulse"]) -> ShipModel:
	var list: Array[String] = []
	list.assign(guns)
	var m := ShipModel.new(ShipStats.by_id(id), list, Skins.RIVAL if decal == "rival" else Skins.look(Skins.find(id, decal), colors, number))
	m.warm_engines(0.0)
	return m


func _key(at: Vector3, to: Vector3, color: Color, power: float, angle := 34.0) -> void:
	var s := SpotLight3D.new()
	place.add_child(s)
	s.look_at_from_position(at, to)
	s.spot_angle = angle
	s.spot_angle_attenuation = 1.4
	s.spot_range = 70.0
	s.spot_attenuation = 0.5
	s.light_color = color
	s.light_energy = power


func _place_title() -> void:
	place.park(_ship("skua", "arctic", ["", "", ""], 7), "skua", Vector3.ZERO, 128)
	_key(Vector3(-22, 9, 16), Vector3(0, 3, 0), Color(1.0, 0.90, 0.78), 4.0, 26)
	camera.fov = 40
	camera.look_at_from_position(Vector3(-12, 2.6, 21), Vector3(-5.6, 4.9, 0))
	place.add_crew(Vector3(-6.9, 0, 5.2), 285, "tablet")
	place.add_crew(Vector3(-5.6, 0, 3.6), 300, "point", Color("ff781f"))
	place.add_crew(Vector3(-9.2, 0, -10.0), 90, "kneel", Color("ff781f"))
	place.add_sparks(Vector3(-9.95, 0.8, -10.0))
	place.add_crew(Vector3(-14.5, 0, -30), 20, "stand")


func _place_hangar() -> void:
	var paint := page == "hangar_paint"
	place.park(_ship("skua", "arctic", ["", "", ""], 7) if not paint else _ship("skua", "ember", ["", "d9202e", ""], 7), "skua", Vector3.ZERO, 140 if not paint else 122)
	_key(Vector3(-20, 11, 18), Vector3(0, 3, 0), Color(1.0, 0.92, 0.82), 5.0, 28)
	camera.fov = 34
	if paint:
		camera.look_at_from_position(Vector3(-10.5, 6.6, 24.5), Vector3(-4.6, 2.6, 0))
	else:
		camera.look_at_from_position(Vector3(-10, 4.6, 26), Vector3(-5.2, 3.4, 0))
	place.add_crew(Vector3(9.0, 0, -5.0), 250, "tablet")
	place.add_crew(Vector3(13.0, 0, -9.0), 200, "point", Color("ff781f"))


const SEATS := [
	["Nova", "skua", "arctic", 7, "Host"], ["Kim", "kestrel", "tiger", 42, ""],
	["Rex", "condor", "gunmetal", 13, "Choosing ship"], ["Pilot AI", "skua", "rival", 0, ""]]
const COLUMNS := [-26.5, -9.5, 10.5, 28.5]


func _place_lobby() -> void:
	for i in 4:
		var s: Array = SEATS[i]
		var team := 1.0 if i < 2 else -1.0
		place.park(_ship(s[1], s[2], ["", "", ""], s[3]), s[1], Vector3(COLUMNS[i], 0, [-2.0, -4.0, -6.0, -2.0][i]), 180 - team * 24)
		_key(Vector3(COLUMNS[i] * 0.8, 17, 26), Vector3(COLUMNS[i], 3, 0), Color(1.0, 0.95, 0.88), 6.0, 24)
	camera.fov = 50
	camera.look_at_from_position(Vector3(0.9, 9.0, 52), Vector3(0.9, -3.4, -4))
	place.add_crew(Vector3(-19.5, 0, 8), 200, "tablet")
	place.add_crew(Vector3(1.6, 0, 6), 160, "stand", Color("ff781f"))
	place.add_crew(Vector3(20.8, 0, 9), 150, "point")


# Drawing -----------------------------------------------------------------------------

func _shade(r: Rect2, color: Color, upright: bool, from_end := false) -> void:
	var g := Gradient.new()
	var clear := Color(color, 0.0)
	g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	g.colors = PackedColorArray([color, Color(color, color.a * 0.62), clear])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = 256
	t.height = 256
	var a := Vector2(0, 0)
	var b := Vector2(0, 1) if upright else Vector2(1, 0)
	t.fill_from = b if from_end else a
	t.fill_to = a if from_end else b
	var n := TextureRect.new()
	n.texture = t
	n.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	n.position = r.position
	n.size = r.size
	add_child(n)


## Text with its baseline at y. `way` -1 starts at x, 0 is centred on it, 1 ends there.
func _say(text: String, x: float, y: float, tall: int, color := TEXT, font := BODY, way := -1) -> float:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, tall).x
	_ink.draw_string(font, Vector2(x - (0.0 if way < 0 else w * 0.5 if way == 0 else w), y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, tall, color)
	return w


func _box(r: Rect2, color: Color, radius := 6, edge := Color.TRANSPARENT, wide := 0) -> void:
	var b := StyleBoxFlat.new()
	b.bg_color = color
	b.set_corner_radius_all(radius)
	b.set_border_width_all(wide)
	b.border_color = edge
	b.anti_aliasing_size = 0.6
	_ink.draw_style_box(b, r)


func _picture(texture: Texture2D, r: Rect2) -> void:
	_kept.append(texture) # drawing alone does not keep it loaded
	var s := texture.get_size()
	var shape := r.size.x / r.size.y
	var part := Vector2(minf(s.x, s.y * shape), minf(s.y, s.x / shape))
	_ink.draw_texture_rect_region(texture, r, Rect2((s - part) * 0.5, part))


## Buttons of the controller with what they do. Returns where the row ends.
func _hints(items: Array, x: float, y: float) -> float:
	for item: Array in items:
		var w := maxf(BOLD.get_string_size(item[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x + 22, 38)
		_box(Rect2(x, y - 28, w, 38), Color(1, 1, 1, 0.14), 19, Color(1, 1, 1, 0.5), 2)
		_say(item[0], x + w * 0.5, y - 1, 22, TEXT, BOLD, 0)
		x += w + 12
		x += _say(item[1], x, y, 26, TEXT, BODY) + 40
	return x


func _arrow(x: float, y: float, way: float, color: Color) -> void:
	_ink.draw_polyline(PackedVector2Array([Vector2(x - way * 4, y - 8), Vector2(x + way * 4, y), Vector2(x - way * 4, y + 8)]), color, 3.0, true)


# The title page ----------------------------------------------------------------------

func _plan_title() -> void:
	_glass.append(Rect2(W - M - 380, 80, 380, 438))
	_glass.append(Rect2(W - M - 600, H - 60 - 168, 600, 168))


func _draw_title() -> void:
	_say("SPACE", M, 186, 150, TEXT, LOGO)
	_say("COMMANDER", M, 312, 150, TEXT, LOGO)
	var y := H * 0.5 - 50
	_box(Rect2(M - 28, y - 78, 470, 112), ORANGE, 6)
	_say("Play", M, y + 5, 76, INK, HEAD)
	for name: String in ["Hangar", "Leaderboards", "Settings"]:
		y += 104 if name == "Hangar" else 86
		_say(name, M, y + 14, 58, TEXT, HEAD)
	_hints([["A", "Select"], ["B", "Quit"]], M, H - 60)
	# Who is online
	var x := W - M - 380 + 32
	y = 80 + 54
	_ink.draw_circle(Vector2(x + 8, y - 10), 8, GOOD, true, -1, true)
	_say("5 online", x + 30, y, 32, TEXT, BOLD)
	for p: Array in [["Nova", "You"], ["Kim", "In an open lobby"], ["Rex", "Duel, Shattered Dome"], ["Zoe", "Low Flying, Atlantis"]]:
		y += 74
		_say(p[0], x, y - 12, 28, TEXT, BOLD)
		_say(p[1], x, y + 17, 23, MUTE)
	_say("and 1 more", x, y + 62, 23, FAINT)
	# Again
	var r := Rect2(W - M - 600, H - 60 - 168, 600, 168)
	_picture(Maps.picture("dome", true), Rect2(r.position + Vector2(14, 14), Vector2(230, 140)))
	x = r.position.x + 270
	_say("Quick play", x, r.position.y + 58, 38, TEXT, BOLD)
	_say("Duel, Shattered Dome", x, r.position.y + 96, 25, MUTE)
	_say("Pilot AI, Skua", x, r.position.y + 128, 25, MUTE)
	_hints([["Y", ""]], r.end.x - 62, r.position.y + 57)


# The hangar --------------------------------------------------------------------------

func _tabs(chosen: String) -> void:
	_say("Hangar", M, 140, 92, TEXT, HEAD)
	var x := M
	_hints([["LB", ""]], x, 226)
	x += 72
	for name: String in ["Ship", "Guns", "Paint"]:
		var on := name == chosen
		var w := _say(name, x, 228, 40, TEXT if on else MUTE, BOLD if on else BODY)
		if on:
			_box(Rect2(x, 244, w, 5), TEXT, 2)
		x += w + 44
	_hints([["RB", ""]], x - 12, 226)


func _plan_hangar_ship() -> void:
	_glass.append(Rect2(M - 28, 284, 600, 850))


func _bar(label: String, value: float, x: float, y: float, wide: float) -> void:
	_say(label, x, y, 26, MUTE)
	_box(Rect2(x + 180, y - 13, wide - 180, 8), Color(1, 1, 1, 0.14), 4)
	_box(Rect2(x + 180, y - 13, (wide - 180) * value, 8), TEXT, 4)


func _draw_hangar_ship() -> void:
	_tabs("Ship")
	var x := M - 28 + 20
	var y := 304.0
	var about := {"skua": ["Skua", "Light duelist, 2 guns"], "kestrel": ["Kestrel", "All-rounder, 3 guns"], "condor": ["Condor", "Heavy gunship, 4 guns"]}
	for id: String in ShipStats.IDS:
		var on := id == "skua"
		var r := Rect2(x, y, 560, 150)
		_box(r, ORANGE if on else Color(1, 1, 1, 0.05), 6)
		if _thumbs.has("ship " + id):
			_ink.draw_texture_rect(_thumbs["ship " + id], Rect2(r.position + Vector2(8, 5), Vector2(224, 140)), false)
		_say(about[id][0], x + 250, y + 70, 48, INK if on else TEXT, HEAD)
		_say(about[id][1], x + 250, y + 108, 25, INK if on else MUTE)
		y += 164
	y += 44
	for b: Array in [["Speed", 0.92], ["Handling", 0.95], ["Toughness", 0.42], ["Firepower", 0.46], ["Size", 0.35]]:
		_bar(b[0], b[1], x + 8, y, 544)
		y += 42
	_say("Tiny, quick and hard to hit.", x + 8, y + 16, 26)
	_say("Two guns, so make every shot count.", x + 8, y + 50, 26)
	_hints([["A", "Choose"], ["LB / RB", "Ship, guns, paint"], ["B", "Back"]], M, H - 60)


func _plan_hangar_paint() -> void:
	_glass.append(Rect2(M - 28, 284, 640, H - 284 - 150))


func _draw_hangar_paint() -> void:
	_tabs("Paint")
	var x := M
	var y := 336.0
	_say("Decal", x, y, 28, MUTE)
	_say("Flames", x + 584, y, 28, TEXT, BOLD, 1)
	y += 20
	var n := 0
	for skin: Dictionary in Skins.all("skua"):
		var r := Rect2(x + (n % 4) * 148, y + (n / 4) * 100, 140, 92)
		var on: bool = skin.id == "ember"
		_box(r, Color(1, 1, 1, 0.16 if on else 0.05), 5, TEXT, 3 if on else 0)
		if _thumbs.has("decal " + skin.id):
			_ink.draw_texture_rect(_thumbs["decal " + skin.id], Rect2(r.position + Vector2(5, 4), Vector2(130, 84)), false, Color(1, 1, 1, 1) if n < 9 else Color(0.35, 0.4, 0.5, 0.8))
		if n >= 9: # still to be won
			_lock(r.get_center())
		n += 1
	y += 3 * 100 + 30
	var skin := Skins.find("skua", "ember")
	for i in 3:
		var r := Rect2(x + i * 196, y, 188, 84)
		var on := i == 1
		_box(r, Color(1, 1, 1, 0.16 if on else 0.05), 5, TEXT, 3 if on else 0)
		_box(Rect2(r.position + Vector2(14, 16), Vector2(52, 52)), Color("d9202e") if i == 1 else skin.swatch[i], 5, Color(1, 1, 1, 0.35), 1)
		_say(["Main", "Second", "Third"][i], r.position.x + 80, y + 52, 27, TEXT if on else MUTE, BOLD if on else BODY)
	y += 106
	n = 0
	for c: Array in Paint.PALETTE:
		var r := Rect2(x + (n % 12) * 49, y + (n / 12) * 49, 43, 43)
		if c[1] == "RED":
			_box(r.grow(6), ORANGE, 8)
			_box(r.grow(1), INK, 5)
		_box(r, Color(c[0]), 4)
		n += 1
	y += 3 * 49 + 26
	_say("Number on the hull", x, y + 34, 28, MUTE)
	_arrow(x + 440, y + 24, -1, MUTE)
	_say("7", x + 506, y + 36, 36, TEXT, BOLD, 0)
	_arrow(x + 572, y + 24, 1, MUTE)
	y += 72
	for i in 2:
		var r := Rect2(x + i * 296, y, 288, 66)
		_box(r, Color(1, 1, 1, 0.09), 5)
		_say(["Random colors", "Original colors"][i], r.get_center().x, y + 43, 27, TEXT, BOLD, 0)
	_hints([["A", "Choose"], ["LB / RB", "Ship, guns, paint"], ["B", "Back"]], M, H - 60)


func _lock(at: Vector2) -> void:
	_box(Rect2(at + Vector2(-13, -4), Vector2(26, 20)), TEXT, 4)
	_ink.draw_arc(at + Vector2(0, -4), 9, PI, TAU, 20, TEXT, 4.0, true)


# The lobby ---------------------------------------------------------------------------

const SHEET := 372.0
const PLATE := 398.0

func _plan_lobby() -> void:
	_glass.append(Rect2(M - 28, H - 124 - SHEET, W - 2 * M + 56, SHEET))
	for i in 4:
		_glass.append(Rect2(_plate_x(i), H - 124 - SHEET - 132, PLATE, 104))


func _plate_x(i: int) -> float:
	var gap := 18.0
	var middle := 84.0 # between the teams
	var left := W * 0.5 - middle * 0.5 - 2 * PLATE - gap
	return left + i * (PLATE + gap) + (middle - gap if i > 1 else 0.0)


func _draw_lobby() -> void:
	_say("Nova's lobby", M, 140, 92, TEXT, HEAD)
	_say("Watching: Zoe.  3 more places", M, 190, 28, MUTE)
	_say("Join code", W - M, 84, 28, MUTE, BODY, 1)
	var w := _say("XHYB9F", W - M, 160, 78, TEXT, HEAD, 1)
	_hints([["X", "Copy"]], W - M - w - 150, 150)
	# Players, under their ships
	var top := H - 124 - SHEET - 132
	for side in 2:
		var x0 := _plate_x(side * 2)
		var color: Color = [GOOD, BAD][side]
		_say(["Your team", "Enemy team"][side], x0, top - 18, 30, color, BOLD)
	_say("VS", W * 0.5, top + 68, 40, MUTE, HEAD, 0)
	for i in 4:
		var s: Array = SEATS[i]
		var x := _plate_x(i)
		var robot := i == 3
		_box(Rect2(x, top, PLATE, 4), GOOD if i < 2 else BAD, 2)
		_say(s[0], x + 24, top + 49, 36, MUTE if robot else TEXT, BOLD)
		_say("Fills an empty seat" if robot else "%s, %s, number %d" % [s[1].capitalize(), Skins.find(s[1], s[2]).name.capitalize(), s[3]], x + 24, top + 83, 24, MUTE)
		if s[4]:
			_say(s[4], x + PLATE - 24, top + 48, 24, MUTE, BODY, 1)
	# Every setting, in plain sight
	var y0 := H - 124 - SHEET
	_picture(Maps.picture("dome", true), Rect2(M - 28 + 18, y0 + 18, 470, SHEET - 36))
	var columns := [
		[["Mode", "Duel"], ["Teams", "2v2"], ["Map", "Shattered Dome"], ["Rounds to win", "3"]],
		[["Empty seats", "Pilot AI"], ["Who can join", "With the code"], ["Password", "None"], ["Local address", "192.0.2.2"]]]
	for c in 2:
		var x := M + 484 + c * 466.0
		for i in 4:
			var y := y0 + 18 + i * 84.0
			var on := c == 0 and i == 2
			var r := Rect2(x, y, 454, 76)
			_box(r, ORANGE if on else Color(1, 1, 1, 0.05), 5)
			_say(columns[c][i][0], x + 20, y + 48, 27, INK if on else MUTE)
			var fixed := c == 1 and i == 3
			_say(columns[c][i][1], r.end.x - (20 if fixed else 46), y + 48, 28, INK if on else TEXT, BOLD, 1)
			if not fixed:
				_arrow(r.end.x - 22, y + 38, 1, INK if on else FAINT)
	var x := M + 484 + 2 * 466.0 + 6
	var wide := W - M + 28 - 18 - x
	_box(Rect2(x, y0 + 18, wide, 120), TEXT, 6)
	_say("Start match", x + wide * 0.5, y0 + 96, 52, INK, HEAD, 0)
	for i in 3:
		var y := y0 + 150 + i * 70.0
		_box(Rect2(x, y, wide, 62), Color(1, 1, 1, 0.10), 5)
		_say(["Change ship", "Switch team", "Spectate"][i], x + wide * 0.5, y + 41, 28, TEXT, BOLD, 0)
	_hints([["A", "Change"], ["LB / RB", "Players, settings, start"], ["B", "Leave"]], M, H - 60)
