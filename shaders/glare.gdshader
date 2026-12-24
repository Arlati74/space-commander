shader_type spatial;
// The blinding light at the heart of an explosion, always facing the eye.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform float strength = 1.0;

void vertex() {
	float size = length(MODEL_MATRIX[0].xyz);
	vec4 middle = VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0);
	middle.xy += VERTEX.xy * size;
	middle.z += size * 0.3;
	POSITION = PROJECTION_MATRIX * middle;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float turn = atan(p.y, p.x);
	float beams = pow(abs(cos(turn * 3.5 + 0.6)), 10.0) * (0.55 + 0.45 * sin(turn * 2.0 + 1.0));
	float light = pow(max(1.0 - r, 0.0), 3.2) * (1.0 + beams * 1.4);
	ALBEDO = mix(vec3(1.0, 0.45, 0.12), vec3(1.0, 0.92, 0.72), clamp(light * 1.5, 0.0, 1.0)) * light * 2.2 * strength;
}
