shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
uniform float power = 0.0;
uniform vec3 tint : source_color = vec3(0.25, 0.70, 1.0);

void vertex() {
	VERTEX.z *= power * (0.88 + 0.12 * sin(TIME * 70.0 + VERTEX.x * 9.0));
}

void fragment() {
	float heat = 1.0 - UV.y;
	ALBEDO = mix(tint, vec3(1.0), smoothstep(0.7, 1.0, heat)) * heat * heat * 1.5 * step(0.02, power);
}
