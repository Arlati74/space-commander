class_name SkinRow
extends OptionRow
## Picks the skin of one ship, with a swatch for each choice.

var ship := "skua"
var _settings: GameSettings


func _init(settings: GameSettings) -> void:
	_settings = settings
	super("SKIN", func() -> String: return _settings.skin(ship).name)


func show_ship(id: String) -> void:
	ship = id
	queue_redraw()


## Further right than usual, clear of the swatches.
func _middle() -> float:
	return size.x - 180.0


func step(way: int) -> void:
	_step(way)


func _step(way: int) -> void:
	_settings.skins[ship] = Skins.step(ship, _settings.skins[ship], way)
	super(way)


func _draw() -> void:
	super()
	var all: Array = Skins.BY_SHIP[ship]
	for i in all.size():
		var x := 130.0 + i * 62.0
		var chosen: bool = all[i].id == Skins.find(ship, _settings.skins[ship]).id
		if chosen:
			_patch(x - 4, 9, 56, 36, Ui.WHITE if not has_focus() else Ui.INK)
		var colors: Array = all[i].swatch
		for c in 3:
			_patch(x + c * 16, 13, 16, 28, colors[c])


func _patch(x: float, y: float, w: float, h: float, color: Color) -> void:
	var lean := h * Ui.SLANT
	draw_colored_polygon(PackedVector2Array([Vector2(x + lean, y), Vector2(x + w + lean, y), Vector2(x + w, y + h), Vector2(x, y + h)]), color)
