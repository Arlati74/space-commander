shader_type spatial;
// Specks that wrap around the camera and stretch with speed.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform vec3 eye;
uniform vec3 streak;
const float SIZE = 160.0;
varying float fade;

void vertex() {
	vec3 p = mod(VERTEX - eye + SIZE * 0.5, SIZE) - SIZE * 0.5;
	fade = 1.0 - smoothstep(0.5, 1.0, length(p) / (SIZE * 0.5));
	VERTEX = p + eye + streak * UV.x;
}

void fragment() {
	ALBEDO = vec3(0.35, 0.50, 0.68) * fade * 0.8;
}
