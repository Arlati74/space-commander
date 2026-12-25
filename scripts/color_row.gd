class_name ColorRow
extends OptionRow
## Picks one of a ship's three colours, all in one row. The first is the decal's own.

const LEFT := 20.0

var ship := "skua"
var _settings: GameSettings
var _part := 0


func _init(settings: GameSettings, ship_id: String, part: int) -> void:
	_settings = settings
	ship = ship_id
	_part = part
	super(["Main color", "Second color", "Third color"][part], func() -> String:
		var at := Paint.place(_settings.colors[ship][_part])
		return Look.nice(Paint.PALETTE[at][1]) if at >= 0 else "Original")
	rapid = true


func _cell() -> float:
	return (size.x - LEFT * 2.0) / (Paint.PALETTE.size() + 1)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var n := floori((event.position.x - LEFT) / _cell())
		if n >= 0 and n <= Paint.PALETTE.size() and not disabled:
			_choose(n - 1, 0)
		accept_event()
		return
	super(event)


func _step(way: int) -> void:
	var count := Paint.PALETTE.size() + 1
	_choose(posmod(Paint.place(_settings.colors[ship][_part]) + 1 + way, count) - 1, way)


func _choose(at: int, way: int) -> void:
	_settings.colors[ship][_part] = Paint.PALETTE[at][0] if at >= 0 else ""
	super._step(way)


func _draw() -> void:
	var on := has_focus()
	Look.write(self, title, Rect2(LEFT, 0, 300, 40), 25, Look.INK if on else Look.MUTE)
	Look.write(self, read.call(), Rect2(size.x - 320, 0, 300, 40), 25, Look.INK if on else Look.TEXT, Look.BOLD, 2)
	var cell := _cell()
	if on: # orange must show on the orange highlight too
		draw_style_box(Look.plate(Look.INK, 4), Rect2(LEFT - 6, 38, size.x - LEFT * 2 + 12, 34))
	var now := Paint.place(_settings.colors[ship][_part]) + 1
	for n in Paint.PALETTE.size() + 1:
		var own: Color = Skins.find(ship, _settings.skins[ship]).swatch[_part]
		var color: Color = own if n == 0 else Color(Paint.PALETTE[n - 1][0])
		var x := LEFT + n * cell
		if n == now:
			draw_rect(Rect2(x - 1, 39, cell, 32), Look.TEXT)
			draw_rect(Rect2(x + 2, 42, cell - 6, 26), color)
		else:
			draw_rect(Rect2(x, 44, cell - 3, 22), color)
			if n == 0: # a corner marks the decal's own
				draw_colored_polygon(PackedVector2Array([Vector2(x, 44), Vector2(x + 9, 44), Vector2(x, 53)]), Look.TEXT)
