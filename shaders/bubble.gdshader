shader_type spatial;
// The shield, seen only for a moment after a hit.
render_mode unshaded, blend_add, depth_draw_never;
uniform float strength = 0.0;
uniform vec3 tint : source_color = vec3(0.25, 0.75, 1.0);

void fragment() {
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.6);
	ALBEDO = tint * (0.12 + edge) * strength;
}
