shader_type spatial;
// Flat-shaded land. Vertex alpha is how much sun reaches the place.
render_mode unshaded, cull_disabled;
#include "blast.gdshaderinc"
uniform vec3 sun;
uniform vec3 sun_light : source_color;
uniform vec3 sky_light : source_color;
uniform float depth = 250.0;
varying vec3 light;

void vertex() {
	float open = mix(0.72, 1.0, clamp(VERTEX.y / depth, 0.0, 1.0)); // less sky deep down
	light = sky_light * 2.1 * open * (0.72 + 0.28 * NORMAL.y) + sun_light * max(dot(NORMAL, sun), 0.0) * COLOR.a;
}

void fragment() {
	ALBEDO = pow(COLOR.rgb, vec3(2.2)) * light;
	if (blast.w > 0.0) {
		vec3 embers = vec3(0.0);
		ALBEDO = scorched(ALBEDO, (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, embers) + embers;
	}
}
