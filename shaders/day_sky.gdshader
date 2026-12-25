shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, depth_draw_never;
#include "aurora.gdshaderinc"
uniform float aurora = 0.0; // how strong the northern lights are
uniform vec3 horizon : source_color;
uniform vec3 zenith : source_color;
uniform vec3 sun_light : source_color;
uniform vec3 sun;
uniform vec3 ash : source_color = vec3(0.0); // what hides the sky after an impact
uniform float gloom = 0.0;
varying vec3 way;

void vertex() {
	way = VERTEX;
}

void fragment() {
	vec3 w = normalize(way);
	float near_sun = max(dot(w, sun), 0.0);
	vec3 sky = mix(horizon, zenith, pow(smoothstep(0.0, 0.75, w.y), 0.65));
	sky += sun_light * (pow(near_sun, 14.0) * 0.18 * smoothstep(-0.02, 0.2, w.y) + smoothstep(0.9992, 0.9995, near_sun));
	if (aurora > 0.0 && w.y > 0.03) {
		sky += northern_lights(w, TIME) * aurora;
	}
	ALBEDO = mix(sky, ash * mix(1.0, 0.35, smoothstep(0.0, 0.8, w.y)), gloom);
}
