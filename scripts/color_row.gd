class_name ColorRow
extends OptionRow
## Picks one of a ship's three colours. The first swatch is the decal's own.

const CELL := 21.0
const LEFT := 26.0

var ship := "skua"
var _settings: GameSettings
var _part := 0


func _init(settings: GameSettings, ship_id: String, part: int) -> void:
	_settings = settings
	ship = ship_id
	_part = part
	super(["MAIN COLOR", "SECOND COLOR", "THIRD COLOR"][part], func() -> String:
		var at := Paint.place(_settings.colors[ship][_part])
		return Paint.PALETTE[at][1] if at >= 0 else "ORIGINAL")
	rapid = true


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var n := floori((event.position.x - LEFT) / CELL)
		if n >= 0 and n <= Paint.PALETTE.size():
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
	var ink := Ui.INK if has_focus() else Ui.WHITE
	draw_string(Ui.STRONG, Vector2(28, 34), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, ink)
	draw_string(Ui.STRONG, Vector2(size.x - 330, 34), read.call(), HORIZONTAL_ALIGNMENT_RIGHT, 300, 30, ink)
	if has_focus(): # orange must show on the orange highlight too
		draw_rect(Rect2(LEFT - 5, 42, CELL * (Paint.PALETTE.size() + 1) + 8, 36), Ui.INK)
	var now := Paint.place(_settings.colors[ship][_part]) + 1
	for n in Paint.PALETTE.size() + 1:
		var own: Color = Skins.find(ship, _settings.trying if _settings.trying else _settings.skins[ship]).swatch[_part]
		var color: Color = own if n == 0 else Color(Paint.PALETTE[n - 1][0])
		var x := LEFT + n * CELL
		if n == now:
			draw_rect(Rect2(x - 2, 42, CELL + 1, 36), Ui.WHITE)
			draw_rect(Rect2(x + 1, 45, CELL - 5, 30), color)
		else:
			draw_rect(Rect2(x, 48, CELL - 3, 24), color)
			if n == 0: # a corner marks the decal's own
				draw_colored_polygon(PackedVector2Array([Vector2(x, 48), Vector2(x + 9, 48), Vector2(x, 57)]), Ui.WHITE)
