shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never;
uniform vec3 tint : source_color = vec3(0.1, 0.5, 0.6);
uniform float pulse = 0.0;
void fragment() {
	ALBEDO = tint * (0.75 + 0.25 * pulse * step(0.5, fract(TIME * 1.5)));
}
