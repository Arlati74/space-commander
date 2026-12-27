shader_type spatial;
// Points of light that always face the camera. UV2: size in metres, and blinks each
// second (0 is steady, below 0 flickers like a broken lamp).
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
varying float power;

void vertex() {
	float t = TIME + dot(VERTEX, vec3(0.13, 0.29, 0.07));
	float blink = UV2.y > 0.0 ? pow(0.5 + 0.5 * sin(t * UV2.y * 6.2832), 6.0) : 1.0;
	float broken = step(0.35, fract(sin(floor(t * 14.0) * 12.9898) * 43758.5)) * (0.6 + 0.4 * sin(t * 40.0));
	power = UV2.y < 0.0 ? broken : 0.12 + 0.88 * blink;
	vec4 eye = VIEW_MATRIX * MODEL_MATRIX * vec4(VERTEX, 1.0);
	if (UV2.x > 200.0) // a big one would blind whoever flies into it
		power *= smoothstep(0.35, 2.4, -eye.z / UV2.x);
	eye.xy += UV * UV2.x;
	eye.z += min(UV2.x * 0.5, max(-eye.z - 1.0, 0.0)); // in front of what it sits on
	POSITION = PROJECTION_MATRIX * eye;
}

void fragment() {
	float d = length(UV);
	float halo = pow(max(1.0 - d, 0.0), 2.5);
	ALBEDO = pow(COLOR.rgb, vec3(2.2)) * (halo * 0.7 + smoothstep(0.16, 0.04, d) * 2.0) * power;
}
