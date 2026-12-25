shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// The field that keeps the air in: brighter towards its frame.
uniform vec3 tint : source_color = vec3(0.3, 0.7, 1.0);

void fragment() {
	vec2 e = min(UV, 1.0 - UV);
	float edge = exp(-e.x * 26.0) + exp(-e.y * 13.0);
	float bands = 0.5 + 0.5 * sin(UV.y * 210.0 - TIME * 1.5);
	ALBEDO = tint * (0.010 + edge * 0.22 + bands * 0.004);
}
