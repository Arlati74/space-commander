shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
// Light that falls through the water in broad beams. UV.x goes across, UV.y from the top down.
uniform vec3 tone : source_color = vec3(0.55, 0.95, 0.90);

void fragment() {
	float across = smoothstep(0.0, 0.5, UV.x) * (1.0 - smoothstep(0.5, 1.0, UV.x));
	float wander = 0.65 + 0.35 * sin(TIME * 0.8 + UV2.x * 40.0);
	float far = 1.0 - smoothstep(350.0, 900.0, length(VERTEX));
	float near = smoothstep(20.0, 90.0, length(VERTEX));
	ALBEDO = tone * across * (1.0 - UV.y) * wander * far * near * 0.30;
}
