shader_type spatial;
// Ash and sparks in the air, in a box that goes along with the camera.
render_mode unshaded, cull_disabled, shadows_disabled;
const float BOX = 170.0;
uniform vec3 eye;
uniform float amount = 1.0; // share of the flakes that are there
uniform float hot = 1.0; // and of those that glow
varying float spark;

void vertex() {
	vec3 seed = COLOR.rgb;
	vec3 drift = vec3(sin(TIME * 0.5 + seed.x * 40.0) * 3.0 + TIME * 5.0, -TIME * (3.0 + seed.y * 4.0), cos(TIME * 0.4 + seed.z * 40.0) * 3.0);
	vec3 at = mod(seed * BOX + drift - eye + BOX * 0.5, BOX) - BOX * 0.5;
	float turn = TIME * (1.0 + seed.x * 3.0) + seed.y * 20.0;
	vec2 corner = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * UV * (0.10 + 0.16 * seed.z);
	corner *= step(fract(COLOR.a * 7.0), amount) * smoothstep(2.0, 12.0, length(at));
	VERTEX = eye + at + (INV_VIEW_MATRIX * vec4(corner, 0.0, 0.0)).xyz;
	spark = step(1.0 - hot * 0.6, COLOR.a);
}

void fragment() {
	ALBEDO = mix(vec3(0.10, 0.09, 0.085), vec3(1.5, 0.45, 0.08), spark);
}
