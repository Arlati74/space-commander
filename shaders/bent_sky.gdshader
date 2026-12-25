shader_type spatial;
// The painted backdrop near black holes: its corners move to where their light is seen.
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
#include "res://shaders/bend.gdshaderinc"

void vertex() {
	float far = length(VERTEX);
	VERTEX = bent(VERTEX / far) * far;
}

void fragment() {
	ALBEDO = COLOR.rgb;
}
