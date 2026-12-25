shader_type spatial;
// The asteroid and, with `cloud` 1, the cloud that rises where it struck. Its own light only.
render_mode unshaded, cull_back, fog_disabled, shadows_disabled;
uniform vec3 toward = vec3(0.0, -1.0, 0.0); // the side that burns, or down
uniform vec3 sun;
uniform vec3 haze : source_color;
uniform float veil = 0.0; // how much of the air is in front of it
uniform float cloud = 0.0;
uniform float smooth_look = 0.0;
varying vec3 place;
varying vec3 facing;

void vertex() {
	place = VERTEX;
	facing = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 n = normalize(facing);
	float grain = sin(place.x * 9.0 + sin(place.y * 7.0) * 2.0) * sin(place.z * 8.0 + sin(place.x * 6.0) * 2.0);
	float lit = max(dot(n, sun), 0.0);
	vec3 rock = vec3(0.10, 0.075, 0.065) * (0.6 + 1.6 * lit) * (1.0 + 0.35 * grain);
	float hot = smoothstep(-0.25, 0.9, dot(n, toward) + 0.18 * grain);
	vec3 body = rock + mix(vec3(1.0, 0.16, 0.02), vec3(1.0, 0.80, 0.45), hot) * hot * 1.5;
	float crack = pow(1.0 - abs(grain), 14.0);
	body += vec3(1.0, 0.25, 0.03) * crack * 0.5;
	float low = 1.0 - smoothstep(0.0, 0.75, place.y);
	vec3 smoke = mix(vec3(0.15, 0.10, 0.085), vec3(0.50, 0.36, 0.28), lit * 0.8 + n.y * 0.2) + vec3(1.0, 0.28, 0.04) * low * (0.55 + 0.45 * max(-n.y, 0.0));
	ALBEDO = mix(mix(body, smoke, cloud), haze, veil);
}
