shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
// Falling water, or molten metal where the vertices have a colour. UV is metres across and up.
uniform vec3 light : source_color = vec3(1.0);

float roll(float n) {
	return fract(sin(n * 91.7) * 4375.5);
}

void fragment() {
	float lane = floor(UV.x / 1.6);
	float speed = 0.9 + roll(lane) * 0.7;
	float run = fract(UV.y / (26.0 + 16.0 * roll(lane + 3.0)) + TIME * speed);
	float streak = smoothstep(0.0, 0.25, run) * (1.0 - smoothstep(0.45, 1.0, run));
	float side = 0.55 + 0.45 * roll(floor(UV.x / 5.0) + 9.0);
	ALBEDO = mix(vec3(0.42, 0.82, 0.88), vec3(0.95, 1.0, 1.0), streak) * light;
	ALPHA = clamp(0.38 * side + streak * 0.45, 0.0, 0.9);
	if (COLOR.b < 0.9) {
		ALBEDO = mix(pow(COLOR.rgb, vec3(2.2)) * 0.9, vec3(1.5, 1.05, 0.45), streak * side);
		ALPHA = 0.96;
	}
}
