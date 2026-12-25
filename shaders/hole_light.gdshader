shader_type spatial;
// Light bent around a black hole: the far half of its gas, lifted over the top and
// pulled up from below, and the thin ring where light circles. Drawn on the inside
// of a ball around the hole, so that it also works from close by.
render_mode unshaded, cull_front, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://shaders/gas.gdshaderinc"
uniform float bend = 0.85; // how strongly light turns
varying vec3 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 eye = CAMERA_POSITION_WORLD;
	vec3 way = normalize(place - eye);
	vec3 from = (eye - center) / radius;
	float along = -dot(from, way);
	vec3 off = from + way * along; // where the straight line passes closest
	float b = max(length(off), 0.001);
	vec3 side = off / b;
	float up = dot(side, axis);
	// How far behind the hole the light left the gas. Light from right beside the hole
	// is bent less, so that this half meets the front one without a kink.
	float past = b * up / (bend * up / b - dot(way, axis));
	float turned = bend;
	for (int i = 0; i < 4; i++) {
		turned = bend * past / (past + 0.7);
		past = past > 0.0 ? b * up / (turned * up / b - dot(way, axis)) : past;
	}
	vec4 g = vec4(0.0);
	float depth_at = along;
	if (past > 0.0) {
		vec3 q = side * (b - turned * past / b) + way * past;
		g = gas(q, way, along + past);
		if (g.a > 0.0) {
			depth_at = along + past;
		}
	}
	float ring = facets ? step(1.03, b) * step(b, 1.09) * 0.9 : exp(-pow((b - 1.05) / 0.035, 2.0)) + 0.22 * exp(-max(b - 1.05, 0.0) * 5.0) * step(1.0, b);
	ring *= step(0.0, along);
	vec3 glow = mix(tint, vec3(1.0), 0.45) * ring * 1.6;
	float hide = max(g.a, clamp(ring, 0.0, 1.0));
	if (hide < 0.004 || depth_at < 0.0) {
		discard;
	}
	ALBEDO = (g.rgb * g.a + glow) / hide;
	ALPHA = hide;
	vec4 clip = PROJECTION_MATRIX * VIEW_MATRIX * vec4(eye + way * depth_at * radius, 1.0);
	DEPTH = clip.z / clip.w * 0.5 + 0.5;
}
