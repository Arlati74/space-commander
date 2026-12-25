shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Dusty air lit by a lamp. UV.y runs from the lamp (0) down to the end of the light (1).
uniform vec3 tint : source_color = vec3(1.0);
uniform float power = 0.1;

void fragment() {
	float facing = abs(dot(normalize(NORMAL), VIEW));
	float body = pow(facing, 2.4);
	float fade = pow(1.0 - UV.y, 1.7) * smoothstep(0.0, 0.02, UV.y);
	ALBEDO = tint * power * body * fade;
}
