shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, depth_draw_never;
// Air that darkens upward, with drifting clouds lit from the sun's side.
#include "aurora.gdshaderinc"
uniform float aurora = 0.0; // how strong the northern lights are
uniform vec3 horizon : source_color;
uniform vec3 zenith : source_color;
uniform vec3 sun_light : source_color;
uniform vec3 sun;
uniform vec3 ash : source_color = vec3(0.0); // what hides the sky after an impact
uniform float gloom = 0.0;
uniform float cover = 0.5;
uniform vec2 shift; // metres the world has been moved, so that clouds stay in place
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
varying vec3 way;

void vertex() {
	way = VERTEX;
}

float cloud(vec2 at) {
	float big = texture(noise, at).r;
	float small = texture(noise, at * 4.3 + 0.2).r;
	float fine = texture(noise, at * 15.0).a;
	return smoothstep(1.0 - cover, 1.35 - cover, big * 0.72 + small * 0.36 + fine * 0.10 - 0.09);
}

void fragment() {
	vec3 w = normalize(way);
	float up = max(w.y, 0.0);
	float near_sun = max(dot(w, sun), 0.0);
	vec3 sky = mix(horizon, zenith, pow(smoothstep(-0.02, 0.62, w.y), 0.55));
	sky += sun_light * (pow(near_sun, 6.0) * 0.16 + pow(near_sun, 60.0) * 0.35 + smoothstep(0.99955, 0.99975, near_sun) * 6.0);
	if (w.y > 0.015) {
		vec2 at = (w.xz / (w.y + 0.06) * 2600.0 + shift) / 21000.0 + TIME * 0.0004;
		float c = cloud(at);
		float toward = cloud(at + normalize(sun.xz) * 0.012);
		vec3 lit = mix(vec3(1.0), sun_light, 0.4) * (0.95 + pow(near_sun, 8.0) * 0.9);
		vec3 dark = mix(zenith, horizon, 0.55) * 0.75;
		vec3 color = mix(lit, dark, clamp(toward * 0.85, 0.0, 1.0));
		sky = mix(sky, mix(horizon, color, smoothstep(0.0, 0.30, w.y)), c * smoothstep(0.02, 0.22, w.y) * 0.92);
	}
	if (aurora > 0.0 && w.y > 0.03) {
		sky += northern_lights(w, TIME) * aurora;
	}
	ALBEDO = mix(sky, ash * mix(1.0, 0.35, smoothstep(0.0, 0.8, w.y)), gloom);
}
