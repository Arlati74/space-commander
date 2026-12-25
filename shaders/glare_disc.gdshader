shader_type spatial;
// Light around something too bright to look at.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
uniform float strength = 1.0;

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float light = pow(max(1.0 - r, 0.0), 2.4);
	ALBEDO = mix(vec3(1.0, 0.30, 0.07), vec3(1.0, 0.86, 0.62), light) * light * strength;
}
