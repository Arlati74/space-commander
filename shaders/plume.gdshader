shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
uniform float power = 0.0;
uniform vec3 tint : source_color = vec3(0.35, 0.85, 1.0);

void vertex() {
	VERTEX.z *= power * (0.85 + 0.15 * sin(TIME * 70.0 + VERTEX.x * 9.0));
}

void fragment() {
	float heat = 1.0 - UV.y;
	vec3 c = mix(tint, vec3(1.0), step(0.75, heat));
	ALBEDO = c * floor(heat * 4.0 + 0.5) / 4.0 * step(0.02, power);
}
