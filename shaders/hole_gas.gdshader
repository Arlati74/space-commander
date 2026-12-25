shader_type spatial;
// The half of the disc of gas that lies in front of a black hole.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
#include "res://shaders/gas.gdshaderinc"
varying vec3 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 way = normalize(place - CAMERA_POSITION_WORLD);
	vec3 q = (place - center) / radius;
	if (dot(q, way) > 0.0) {
		discard; // hole_light shows this half
	}
	vec4 g = gas(q, way, distance(place, CAMERA_POSITION_WORLD) / radius);
	ALBEDO = g.rgb;
	ALPHA = g.a;
}
