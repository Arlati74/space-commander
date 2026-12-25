shader_type spatial;
// Painted things on the land, lit like ground.gdshader. UV.x is the light they give off.
render_mode unshaded, cull_disabled;
#include "blast.gdshaderinc"
uniform vec3 sun;
uniform vec3 sun_light : source_color;
uniform vec3 sky_light : source_color;
varying vec3 light;

void vertex() {
	vec3 facing = normalize(MODEL_NORMAL_MATRIX * NORMAL); // some of it turns
	light = sky_light * 2.0 * (0.72 + 0.28 * facing.y) + sun_light * max(dot(facing, sun), 0.0) * COLOR.a;
}

void fragment() {
	vec3 paint = pow(COLOR.rgb, vec3(2.2));
	ALBEDO = mix(paint * light, paint * 1.9 + 0.08, UV.x);
	if (blast.w > 0.0) {
		vec3 embers = vec3(0.0);
		ALBEDO = scorched(ALBEDO, (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, embers) + embers;
	}
}
