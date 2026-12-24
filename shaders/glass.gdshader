shader_type spatial;
// Panes of a dome: frosted enough to see that something is there, bright at a low angle.
render_mode cull_disabled, depth_draw_never, shadows_disabled;

void fragment() {
	vec3 paint = pow(COLOR.rgb, vec3(2.2));
	float edge = pow(1.0 - abs(dot(NORMAL, VIEW)), 2.5);
	ALBEDO = paint;
	ALPHA = clamp(0.24 + edge * 0.5, 0.0, 0.8);
	EMISSION = paint * edge * 0.25;
	ROUGHNESS = 0.15;
	SPECULAR = 0.7;
}
