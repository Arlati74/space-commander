class_name SkinRow
extends OptionRow
## Picks the decal of one ship, and shows the colours it is painted in.

var ship := "skua"
var _settings: GameSettings


func _init(settings: GameSettings) -> void:
	_settings = settings
	super("DECAL", func() -> String: return _settings.skin(ship).name)


func show_ship(id: String) -> void:
	ship = id
	queue_redraw()


func step(way: int) -> void:
	_step(way)


func _step(way: int) -> void:
	_settings.skins[ship] = Skins.step(ship, _settings.skins[ship], way)
	super(way)


## Clear of the colours.
func _middle() -> float:
	return size.x - 190.0


func _draw() -> void:
	super()
	var colors: Array = _settings.skin(ship).swatch
	for c in 3:
		_patch(140.0 + c * 34, 14, 34, 26, colors[c])


func _patch(x: float, y: float, w: float, h: float, color: Color) -> void:
	var lean := h * Ui.SLANT
	draw_colored_polygon(PackedVector2Array([Vector2(x + lean, y), Vector2(x + w + lean, y), Vector2(x + w, y + h), Vector2(x, y + h)]), color)
