shader_type spatial;
// Fire that trails behind something falling from the sky. UV.y is 0 at its head, 1 at the end.
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
uniform float strength = 1.0;

void fragment() {
	float lick = 0.75 + 0.25 * sin(UV.x * 37.7 + UV.y * 9.0 - TIME * 13.0) * sin(UV.x * 62.8 - TIME * 7.0);
	float rim = pow(abs(dot(NORMAL, VIEW)), 1.4); // soft at its sides
	float left = pow(1.0 - UV.y, 1.8) * lick * rim;
	float heat = clamp(left * strength, 0.0, 1.0);
	ALBEDO = mix(vec3(0.85, 0.16, 0.03), vec3(1.0, 0.80, 0.46), heat);
	ALPHA = smoothstep(0.0, 0.7, heat);
}
