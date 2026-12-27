shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, fog_disabled, shadows_disabled;
// Where a turret shoots: a box of red light, striped on every side. UV is metres across the
// face, UV2 the size of the face. `alarm` rises while the turret takes aim.
uniform float alarm = 0.0;
uniform float shown = 1.0;

void fragment() {
	float blur = max(length(vec2(dFdx(UV.x), dFdy(UV.x))), length(vec2(dFdx(UV.y), dFdy(UV.y))));
	float band = fract((UV.x + UV.y) / 48.0 - TIME * 0.35);
	float soft = clamp(blur / 48.0 * 1.5, 0.01, 0.5);
	float stripe = smoothstep(0.5 - soft, 0.5, band) * (1.0 - smoothstep(1.0 - soft, 1.0, band));
	stripe = mix(stripe, 0.5, smoothstep(12.0, 40.0, blur));
	float pulse = 0.75 + 0.25 * sin(TIME * mix(4.0, 22.0, alarm));
	float outside = FRONT_FACING ? 1.0 : 0.0; // fainter from within, to see where to fly
	float strength = 0.03 + 0.05 * outside + stripe * (0.02 + 0.15 * outside);
	// A bright line along the edges
	vec2 near = min(UV, UV2 - UV);
	float rim = 1.0 - smoothstep(1.2, 1.2 + max(blur, 0.4) * 1.5, min(near.x, near.y));
	strength += rim * 0.8;
	ALBEDO = mix(vec3(1.0, 0.13, 0.06), vec3(1.0, 0.45, 0.10), alarm * 0.5) * strength * pulse * (1.0 + alarm) * shown;
}
