shader_type spatial;
render_mode unshaded, fog_disabled, depth_draw_never, cull_disabled, blend_add;
// Light in thin air along the horizon, and the faint ring.
#include "backdrop.gdshaderinc"
uniform float away = 8000.0;

void vertex() {
	COLOR.rgb = pow(COLOR.rgb, vec3(2.2));
	POSITION = behind(PROJECTION_MATRIX, (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, away);
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ALPHA = COLOR.a;
}
