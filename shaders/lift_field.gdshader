shader_type spatial;
// The turning light inside each of the alien carrier's lift engines.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 tint : source_color = vec3(0.16, 0.95, 0.75);
uniform float power = 1.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float turn = atan(p.y, p.x);
	float blades = 0.5 + 0.5 * cos(turn * 6.0 - r * 7.0 + TIME * 7.0);
	float fine = 0.5 + 0.5 * cos(turn * 18.0 + r * 11.0 - TIME * 4.0);
	float inside = smoothstep(1.0, 0.94, r);
	float light = (0.05 + 0.22 * pow(blades, 3.0) + 0.05 * fine) * smoothstep(0.05, 0.9, r) + 0.35 * smoothstep(0.80, 0.98, r) + 0.5 * exp(-r * 14.0);
	ALBEDO = tint * light * inside * power;
}
