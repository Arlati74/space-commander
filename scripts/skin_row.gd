class_name SkinRow
extends OptionRow
## Picks the decal of one ship, and shows the colours it is painted in.

var ship := "skua"
var _settings: GameSettings


func _init(settings: GameSettings) -> void:
	_settings = settings
	super("Decal", func() -> String: return Look.nice(_settings.skin(ship).name))


func show_ship(id: String) -> void:
	ship = id
	queue_redraw()


func step(way: int) -> void:
	_step(way)


func _step(way: int) -> void:
	_settings.step_skin(ship, way)
	super(way)


func _draw() -> void:
	super()
	var colors: Array = _settings.skin(ship).swatch
	for c in 3:
		draw_style_box(Look.plate(colors[c], 3, Color(1, 1, 1, 0.3), 1), Rect2(110 + c * 32, size.y * 0.5 - 13, 28, 26))
