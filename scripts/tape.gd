class_name Tape
extends Control
## The worn black box recording that the flight of Jupiter 2011 is played back from. It lies
## under the HUD: a recorder's marks, the voices in the cockpit, and tape that comes off its
## track. Drawn in thin layers, without ever reading the screen.
##
## Whatever strength is asked for, nothing here flashes more than three times a second, or
## over more than a quarter of the view.

signal spoke(who: String, text: String) ## a line starts

const SHIP := "PERSEPHONE"
const DATE := "23 NOV 2011"
const FRAMES := 25.0 ## a second, of the timecode
const TYPED := 75.0 ## letters a second
const SHORTEST := 2.2 ## seconds that a line stays at least, unless told otherwise
const WAITING := 3
const WIDEST := 940.0 ## of a line, between the health and the help for the controls
const GAP := 16.0 ## after the name
const TEARS := 2.2 ## times a second that the bands of static move
const TALLEST := 0.055 ## of one of the four bands: together less than a quarter
const RED := Color("ff5562")
const FRINGE := [Color(1.0, 0.16, 0.24, 0.55), Color(0.1, 0.8, 1.0, 0.5)]
const CORRUPT := "#%/=+*8X"
const CARD := 340.0 ## height of the lettering of a title

var clock := 0.0 ## seconds since midnight
var on := false
var calm := false ## as little flicker as can be, for those who cannot stand it
var decay := 0.0 ## how far gone the tape is, 0 to 1

var _shown := 0.0
var _time := 0.0
var _line := {} ## who, text, color, seconds, age; empty while nobody speaks
var _queue: Array[Dictionary] = []
var _tear := 0.0 ## strength of the tracking error, which follows _tear_goal
var _tear_goal := 0.0
var _tear_left := 0.0
var _card := {} ## seconds, age, full
var _ended := -1.0 ## seconds since the recording stopped
var _last := ""
var _stopped_at := 0.0 ## the clock then
var _film := ShaderMaterial.new()
var _lettering := ShaderMaterial.new()
var _press := SubViewport.new() ## where a title is set, once, before it is played back
var _type := Control.new()
var _title := TextureRect.new()
var _set := {} ## what is written on the title: top, big, size
var _wide := FontVariation.new()
var _wider := FontVariation.new()


func _init() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	visible = false
	_wide.base_font = Ui.STRONG
	_wide.spacing_glyph = 2
	_wider.base_font = Ui.STRONG
	_wider.spacing_glyph = 9
	_film.shader = preload("res://shaders/tape.gdshader")
	var film := ColorRect.new()
	film.set_anchors_preset(PRESET_FULL_RECT)
	film.mouse_filter = MOUSE_FILTER_IGNORE
	film.show_behind_parent = true
	film.material = _film
	add_child(film)
	_press.transparent_bg = true
	_press.disable_3d = true
	_press.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_press.size = Vector2i(2, 2)
	_press.add_child(_type)
	_type.draw.connect(_draw_type)
	add_child(_press)
	_lettering.shader = preload("res://shaders/tape_title.gdshader")
	_title.material = _lettering
	_title.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_title.mouse_filter = MOUSE_FILTER_IGNORE
	_title.visible = false
	add_child(_title)


func _ready() -> void:
	_title.texture = _press.get_texture()


## One line of the cockpit voice recorder. It stays for `seconds` once it is written out, or
## for as long as it takes to read.
func say(who: String, text: String, seconds := 0.0, color := Ui.ICE) -> void:
	_queue.append({"who": who.to_upper(), "text": text, "seconds": seconds, "color": color, "age": 0.0})
	if _line.is_empty():
		_speak()
	elif _queue.size() > WAITING:
		_queue.pop_front()


## The tape loses its track. `strength` is 0 to 1; a stronger one that is under way goes on.
func glitch(strength: float, seconds: float) -> void:
	strength = clampf(strength, 0.0, 1.0)
	if _tear_left <= 0.0 or strength >= _tear_goal:
		_tear_goal = strength
		_tear_left = seconds


## A title across the view: a dark strip above the crosshair, or with `full` the whole view in
## black. The HUD should be hidden while covers() is true.
func title_card(top: String, big: String, seconds: float, full := false) -> void:
	_card = {"seconds": seconds, "age": 0.0, "full": full}
	_compose(top, big, 188 if full else 128)
	if full: # nothing of the game is seen before it
		_shown = 1.0 if on else 0.0


## The recording ends here, until reset(). `last` is written below.
func stop_tape(last: String) -> void:
	_ended = 0.0
	_last = last
	_stopped_at = clock
	_card = {}
	_line = {}
	_queue.clear()
	glitch(1.0, 0.7)
	_compose("", "END OF RECORDING", 104)


## Forgets all that was said and shown. `on`, `calm` and `clock` stay as they are.
func reset() -> void:
	_line = {}
	_queue.clear()
	_card = {}
	_ended = -1.0
	_tear = 0.0
	_tear_goal = 0.0
	_tear_left = 0.0
	decay = 0.0
	_title.visible = false


## Whether the picture is hidden behind black, so that instruments would be in the way.
func covers() -> bool:
	return on and (_ended > 0.4 or not _card.is_empty() and _card.full and _card.age < _card.seconds)


func _process(dt: float) -> void:
	_time = fmod(_time + dt, 3600.0)
	_shown = move_toward(_shown, 1.0 if on else 0.0, dt * 2.5)
	_tear_left -= dt
	# However often it is asked for, it comes fast but goes slowly, so it cannot flicker
	var goal := _tear_goal * (0.35 if calm else 1.0) if _tear_left > 0.0 else 0.0
	_tear = move_toward(_tear, goal, dt * (8.0 if goal > _tear else 1.6))
	if _ended >= 0.0:
		_ended += dt
	if not _card.is_empty():
		_card.age += dt
		if _card.age > _card.seconds + 0.5:
			_card = {}
	if not _line.is_empty():
		_line.age += dt
		if _line.age > _length(_line):
			_line = {}
	if _line.is_empty() and _queue:
		_speak()
	visible = _shown > 0.0
	if visible:
		modulate.a = _shown
		_show_film()
		_show_title()
		queue_redraw()


func _speak() -> void:
	_line = _queue.pop_front()
	spoke.emit(_line.who, _line.text)


## Seconds from its first letter to its end. It gives way sooner when others wait.
func _length(line: Dictionary) -> float:
	var letters: int = line.text.length()
	var stay: float = line.seconds
	if stay <= 0.0:
		stay = maxf(SHORTEST, (0.6 if _queue else 1.2) + letters * (0.03 if _queue else 0.045))
	return letters / TYPED + stay


## A number from 0 to 1 that is always the same for the same two.
static func _chance(a: float, b: float) -> float:
	return fposmod(sin(a * 12.9898 + b * 78.233) * 43758.5453, 1.0)


# The tape ----------------------------------------------------------------------------------

func _show_film() -> void:
	var pixel := maxf(get_viewport().get_final_transform().get_scale().y, 0.1)
	var period := maxf(roundf(4.0 * pixel), 3.0)
	_film.set_shader_parameter("extent", size)
	_film.set_shader_parameter("line", period)
	_lettering.set_shader_parameter("line", period)
	_film.set_shader_parameter("grain", 0.04 if calm else 0.06 + 0.05 * decay)
	_film.set_shader_parameter("seed", floorf(fmod(_time, 60.0) * (1.0 if calm else 12.0)))
	var bands: Array[Vector4] = []
	for i in 4:
		bands.append(_band(i))
	_film.set_shader_parameter("bands", bands)
	var streaks: Array[Vector4] = []
	for i in 3:
		streaks.append(_streak(i))
	_film.set_shader_parameter("streaks", streaks)
	_film.set_shader_parameter("roll", fposmod(_time * (0.1 if calm else 0.42), 1.3) - 0.15)
	_film.set_shader_parameter("roll_strength", 0.2 * _tear)
	var black := 0.0
	var strip := Vector3.ZERO
	if _ended >= 0.0:
		black = 0.93 * smoothstep(0.25, 0.9, _ended)
	elif not _card.is_empty():
		var there := _card_strength()
		if _card.full:
			black = there
		else:
			strip = Vector3(_card_middle() / size.y, 165.0 / size.y, 0.8 * there)
	_film.set_shader_parameter("black", black)
	_film.set_shader_parameter("strip", strip)


## Where the static is. Each band stays in its place for a while and only crawls.
func _band(i: int) -> Vector4:
	if _tear <= 0.01 or calm and i > 1:
		return Vector4.ZERO
	var beat := _time * (0.5 if calm else TEARS) + i * 0.27
	var turn := floorf(beat)
	var since := beat - turn
	if _chance(turn, i) > 0.85:
		return Vector4.ZERO
	var tall := lerpf(0.014, TALLEST, _chance(turn, i + 9.0) * _tear)
	var top := _chance(turn, i + 5.0) * (1.0 - tall) + (0.0 if calm else since * 0.02)
	var strength := _tear * smoothstep(0.0, 0.2, since) * (1.0 - smoothstep(0.75, 1.0, since))
	return Vector4(top, tall, strength * 0.85, turn + i * 31.0)


## A dropout: for a moment a thin bright line where the coating has come off.
func _streak(i: int) -> Vector4:
	if calm:
		return Vector4.ZERO
	var beat := _time * 2.4 + i * 0.37
	var turn := floorf(beat)
	if beat - turn > 0.4 or _chance(turn, i + 20.0) > 0.03 + 0.5 * decay + 0.5 * _tear:
		return Vector4.ZERO
	return Vector4(_chance(turn, i + 21.0) * 0.9, _chance(turn, i + 22.0), 0.04 + 0.2 * _chance(turn, i + 23.0), 0.75)


# Titles ------------------------------------------------------------------------------------

func _compose(top: String, big: String, font_size: int) -> void:
	var pixel := clampf(get_viewport().get_final_transform().get_scale().y, 0.5, 2.0) if is_inside_tree() else 1.0
	_set = {"top": top, "big": big, "size": font_size, "pixel": pixel, "wide": size.x}
	_press.size = Vector2i(Vector2(size.x, CARD) * pixel)
	_press.render_target_update_mode = SubViewport.UPDATE_ONCE
	_type.queue_redraw()
	_lettering.set_shader_parameter("extent", Vector2(size.x, CARD))


func _draw_type() -> void:
	if _set.is_empty():
		return
	_type.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * _set.pixel)
	var middle: float = _set.wide * 0.5
	var big: String = _set.big
	var room: float = _set.wide * 0.84
	var letter: int = _set.size
	var font := FontVariation.new()
	font.base_font = Ui.STRONG
	font.spacing_glyph = roundi(letter * 0.075)
	var wide := _wide_of(font, big, letter)
	if wide > room:
		letter = floori(letter * room / wide)
		font.spacing_glyph = roundi(letter * 0.075)
		wide = _wide_of(font, big, letter)
	wide -= font.spacing_glyph
	var y := CARD * 0.5 + letter * 0.35 + (22.0 if _set.top else 0.0)
	_type.draw_string(font, Vector2(middle - wide * 0.5, y), big, HORIZONTAL_ALIGNMENT_LEFT, -1, letter, Ui.WHITE)
	if _set.top:
		var small := 30
		var length := _wide_of(_wider, _set.top, small) - _wider.spacing_glyph
		var line := y - letter * 0.7 - 34.0
		_type.draw_string(_wider, Vector2(middle - length * 0.5, line), _set.top, HORIZONTAL_ALIGNMENT_LEFT, -1, small, Ui.ICE)
		var reach := maxf(wide * 0.5, length * 0.5 + 90.0)
		for side: float in [-1.0, 1.0]:
			_type.draw_line(Vector2(middle + side * (length * 0.5 + 28.0), line - 10.0), Vector2(middle + side * reach, line - 10.0), Color(Ui.ICE, 0.55), 2.0)


func _card_strength() -> float:
	return smoothstep(0.0, 0.3, _card.age) * (1.0 - smoothstep(_card.seconds, _card.seconds + 0.45, _card.age))


## A strip stays between the giant's health and the crosshair.
func _card_middle() -> float:
	return size.y * 0.5 - (0.0 if _card.full else 278.0)


func _show_title() -> void:
	var age := -1.0
	var there := 0.0
	var leaving := 0.0
	var middle := size.y * 0.5
	if _ended >= 0.0:
		age = _ended - 0.9
		there = smoothstep(0.0, 0.25, age)
		middle -= 40.0
	elif not _card.is_empty():
		age = _card.age - (0.45 if _card.full else 0.1)
		there = minf(smoothstep(0.0, 0.25, age), _card_strength())
		leaving = smoothstep(_card.seconds - 0.1, _card.seconds + 0.45, _card.age)
		middle = _card_middle()
	_title.visible = there > 0.0
	if not _title.visible:
		return
	if _set.wide != size.x: # the window has another shape now
		_compose(_set.top, _set.big, _set.size)
	_title.size = Vector2(size.x, CARD)
	_title.position = Vector2(0.0, middle - CARD * 0.5)
	_title.modulate.a = there
	var loose := maxf(1.0 - smoothstep(0.0, 0.7, age), leaving)
	if _chance(floorf(_time * 1.5), 50.0) < 0.1 + 0.25 * decay: # it slips now and then
		loose = maxf(loose, 0.3)
	_lettering.set_shader_parameter("loose", 0.0 if calm else maxf(loose, _tear * 0.5))
	_lettering.set_shader_parameter("seed", floorf(_time * TEARS))
	_lettering.set_shader_parameter("time", fmod(_time, 100.0))
	_lettering.set_shader_parameter("still", 1.0 if calm else 0.0)


# Lettering ---------------------------------------------------------------------------------

func _draw() -> void:
	_corners()
	_recorder(Vector2(64, size.y - 50))
	if _ended >= 0.0 and _last:
		_draw_last()
	if not _line.is_empty():
		_subtitle()


func _corners() -> void:
	var tone := Color(Ui.WHITE, 0.3)
	for x: float in [0.0, 1.0]:
		for y: float in [0.0, 1.0]:
			var corner := Vector2(lerpf(14.0, size.x - 14.0, x), lerpf(14.0, size.y - 14.0, y))
			draw_line(corner, corner + Vector2(34.0 * (1.0 - 2.0 * x), 0), tone, 2.0)
			draw_line(corner, corner + Vector2(0, 34.0 * (1.0 - 2.0 * y)), tone, 2.0)


## What the recorder writes on its tape: below the health, where the HUD leaves room.
func _recorder(at: Vector2) -> void:
	if _ended >= 0.0:
		draw_rect(Rect2(at + Vector2(0, -17), Vector2(14, 14)), Color(Ui.WHITE, 0.8))
		_print(at + Vector2(24, 0), "STOP", 26, Color(Ui.WHITE, 0.8), _wide)
	else:
		var beat := 0.8 if calm else 0.35 + 0.55 * smoothstep(-0.3, 0.3, sin(_time * TAU * 0.5))
		draw_circle(at + Vector2(7, -9), 7.0, Color(RED, beat), true, -1.0, true)
		_print(at + Vector2(24, 0), "REC", 26, Color(RED, 0.9), _wide)
	var x := at.x + 104.0
	for letter in _timecode(): # each in a cell of its own, so that nothing shivers
		var narrow := letter == ":"
		var cell := 8.0 if narrow else 14.0
		var w := _wide_of(Ui.STRONG, letter, 28)
		_print(Vector2(x + (cell - w) * 0.5, at.y), letter, 28, Color(Ui.WHITE, 0.85), Ui.STRONG)
		x += cell
	_print(at + Vector2(0, 26), "BLACK BOX / %s     %s" % [SHIP, DATE], 19, Color(Ui.ICE, 0.62), _wide)


func _timecode() -> String:
	var seconds := clock if _ended < 0.0 else _stopped_at
	var turn := floorf(_time * 2.5)
	var wrong := not calm and _ended < 0.0 and _chance(turn, 40.0) < 0.22 * decay * decay + 0.4 * _tear
	if wrong: # it reads another part of the tape
		seconds += floorf((_chance(turn, 41.0) - 0.5) * 7000.0)
	seconds = fposmod(seconds, 86400.0)
	var whole := int(seconds)
	var text := "%02d:%02d:%02d:%02d" % [whole / 3600, whole / 60 % 60, whole % 60, int((seconds - whole) * FRAMES)]
	if wrong and _chance(turn, 42.0) < 0.6:
		var spot := int(_chance(turn, 43.0) * text.length())
		if text[spot] != ":":
			text[spot] = CORRUPT[int(_chance(turn, 44.0) * CORRUPT.length())]
	return text


## The line being spoken, between the crosshair and the radar. A long one takes two rows.
func _subtitle() -> void:
	var who: String = _line.who
	var text: String = _line.text
	var room := minf(WIDEST, size.x - 80.0)
	var letter := 36
	if _wide_of(Ui.TITLE, who, letter) + GAP + _wide_of(Ui.STRONG, text, letter) > room:
		letter = 32
	var before := _wide_of(Ui.TITLE, who, letter) + GAP if who else 0.0
	var rows: Array[String] = [text]
	if before + _wide_of(Ui.STRONG, text, letter) > room:
		rows = _in_two(text, before, letter)
	var widest := before + _wide_of(Ui.STRONG, rows[0], letter)
	if rows.size() > 1:
		widest = maxf(widest, _wide_of(Ui.STRONG, rows[1], letter))
	if widest > room: # very long: smaller, so that it still fits
		letter = floori(letter * room / widest)
		before *= room / widest
		widest = room
	var typed := int(_line.age * TYPED)
	var alpha := smoothstep(0.0, 0.12, _length(_line) - float(_line.age))
	var y := size.y - (234.0 if rows.size() == 1 else 227.0 + letter)
	_plate(Rect2(size.x * 0.5 - widest * 0.5, y - letter * 0.86, widest, letter * 1.14 + (rows.size() - 1) * (letter + 1)), alpha)
	for n in rows.size():
		var x := size.x * 0.5 - (before + _wide_of(Ui.STRONG, rows[n], letter)) * 0.5
		if n == 0 and who:
			_print(Vector2(x, y), who, letter, Color(_line.color, alpha), Ui.TITLE, true)
		var part := rows[n].left(maxi(typed, 0))
		_print(Vector2(x + before, y), _worn(part, typed >= rows[n].length()), letter, Color(Ui.WHITE, alpha), Ui.STRONG, true)
		typed -= rows[n].length()
		before = 0.0
		y += letter + 1


static func _wide_of(font: Font, text: String, letter: int) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, letter).x


## Cuts a line where both halves come out about as long, with the name before the first.
static func _in_two(text: String, before: float, letter: int) -> Array[String]:
	var best: Array[String] = [text]
	var least := INF
	for i in text.length():
		if text[i] == " ":
			var first := text.left(i)
			var second := text.substr(i + 1)
			var longest := maxf(before + _wide_of(Ui.STRONG, first, letter), _wide_of(Ui.STRONG, second, letter))
			if longest < least:
				least = longest
				best = [first, second]
	return best


## On a bad tape a letter goes wrong for a blink, only once the line has been written out.
func _worn(text: String, written: bool) -> String:
	if calm or not written or text.length() < 6 or decay + _tear < 0.2:
		return text
	var beat := _time * 1.7
	var turn := floorf(beat)
	if beat - turn > 0.22 or _chance(turn, 60.0) > 0.6 * maxf(decay, _tear):
		return text
	for n in 2:
		var spot := int(_chance(turn, 61.0 + n) * text.length())
		if text[spot] != " ":
			text[spot] = CORRUPT[int(_chance(turn, 63.0 + n) * CORRUPT.length())]
	return text


func _draw_last() -> void:
	var typed := int((_ended - 2.2) * 28.0)
	if typed <= 0:
		return
	var letter := 34
	var wide := _wide_of(_wide, _last, letter)
	if wide > size.x * 0.84:
		letter = floori(letter * size.x * 0.84 / wide)
		wide = _wide_of(_wide, _last, letter)
	_print(Vector2((size.x - wide) * 0.5, size.y * 0.5 + 62.0), _last.left(typed), letter, Color(Ui.ICE, 0.95), _wide)


## Darkness behind a line, without hard ends.
func _plate(box: Rect2, alpha: float) -> void:
	const SOFT := 70.0
	var dark := Color(0.004, 0.01, 0.025, 0.62 * alpha)
	var none := Color(dark, 0.0)
	var low := box.end.y
	draw_rect(box, dark)
	for side: float in [-1.0, 1.0]:
		var near := box.position.x if side < 0.0 else box.end.x
		draw_polygon(PackedVector2Array([Vector2(near, box.position.y), Vector2(near + side * SOFT, box.position.y), Vector2(near + side * SOFT, low), Vector2(near, low)]), PackedColorArray([dark, none, none, dark]))


## Text on a baseline at `at`. The colours of `loose` text come apart with the tracking.
func _print(at: Vector2, text: String, letter: int, color: Color, font: Font, loose := false) -> void:
	if text.is_empty():
		return
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, letter, 6, Color(0.01, 0.02, 0.06, 0.6 * color.a))
	if loose and _tear > 0.05:
		var apart := 1.0 + 4.0 * _tear
		for n in 2:
			var tone: Color = FRINGE[n]
			draw_string(font, at + Vector2(apart * (n * 2 - 1), 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, letter, Color(tone, tone.a * color.a))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, letter, color)
