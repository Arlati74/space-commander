shader_type spatial;
// Falling snow, in a box that goes along with the camera.
render_mode unshaded, cull_disabled, shadows_disabled, blend_mix, depth_draw_never;
const float BOX = 190.0;
uniform vec3 eye;
varying float near;

void vertex() {
	vec3 seed = COLOR.rgb;
	vec3 drift = vec3(sin(TIME * 0.6 + seed.x * 40.0) * 3.0 + TIME * 4.0, -TIME * (6.0 + seed.y * 6.0), cos(TIME * 0.5 + seed.z * 40.0) * 3.0);
	vec3 at = mod(seed * BOX + drift - eye + BOX * 0.5, BOX) - BOX * 0.5;
	vec2 corner = UV * (0.16 + 0.22 * seed.z) * smoothstep(3.0, 14.0, length(at));
	VERTEX = eye + at + (INV_VIEW_MATRIX * vec4(corner, 0.0, 0.0)).xyz;
	near = 1.0 - smoothstep(0.7, 1.0, length(at) / (BOX * 0.5));
}

void fragment() {
	ALBEDO = vec3(0.95, 0.97, 1.0);
	ALPHA = near * 0.85;
}
