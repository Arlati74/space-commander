shader_type spatial;
// The ring of pressure that runs out from an explosion, on a flat square.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
uniform float age = 0.0; // 0 to 1
uniform vec3 tint : source_color = vec3(1.0, 0.78, 0.5);

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float ring = smoothstep(0.62, 0.94, r) * smoothstep(1.0, 0.95, r);
	ALBEDO = tint * ring * ring * (1.0 - age) * (1.0 - age) * 0.9;
}
