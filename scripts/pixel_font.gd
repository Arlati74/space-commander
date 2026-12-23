class_name PixelFont
extends RefCounted
## A 5x7 bitmap font drawn straight onto a CanvasItem. Capitals only.

const ADVANCE := 6
const HEIGHT := 7
const COLUMNS := "0000000000 00005F0000 0007000700 147F147F14 242A7F2A12 2313086462 3649562050 0008070300 001C224100 0041221C00 2A1C7F1C2A 08083E0808 0080703000 0808080808 0000606000 2010080402 3E5149453E 00427F4000 7249494946 2141494D33 1814127F10 2745454539 3C4A494931 4121110907 3649494936 464949291E 0000140000 0040340000 0008142241 1414141414 0041221408 0201590906 3E415D594E 7C1211127C 7F49494936 3E41414122 7F4141413E 7F49494941 7F09090901 3E41415173 7F0808087F 00417F4100 2040413F01 7F08142241 7F40404040 7F021C027F 7F0408107F 3E4141413E 7F09090906 3E4151215E 7F09192946 2649494932 03017F0103 3F4040403F 1F2040201F 3F4038403F 6314081463 0304780403 6159494D43 007F414141 0204081020 004141417F 0402010204 4040404040"

static var _atlas: ImageTexture


static func width(text: String, size := 1) -> int:
	return (text.length() * ADVANCE - 1) * size


## align: 0 left, 0.5 centred, 1 right
static func draw(on: CanvasItem, at: Vector2, text: String, color: Color, align := 0.0, size := 1) -> void:
	if _atlas == null:
		_build()
	at = Vector2(roundf(at.x - width(text, size) * align), roundf(at.y))
	for i in text.length():
		var code := text.to_upper().unicode_at(i) - 32
		if code > 0 and code < 64:
			on.draw_texture_rect_region(_atlas, Rect2(at.x + i * ADVANCE * size, at.y, 5 * size, 8 * size), Rect2(code * 5, 0, 5, 8), color)


static func _build() -> void:
	var image := Image.create_empty(320, 8, false, Image.FORMAT_RGBA8)
	var glyphs := COLUMNS.split(" ")
	for g in glyphs.size():
		for x in 5:
			var bits := glyphs[g].substr(x * 2, 2).hex_to_int()
			for y in 8:
				if bits >> y & 1:
					image.set_pixel(g * 5 + x, y, Color.WHITE)
	_atlas = ImageTexture.create_from_image(image)
