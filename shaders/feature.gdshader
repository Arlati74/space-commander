shader_type spatial;
// Painted things on the land, lit like ground.gdshader. UV.x is the light they give off.
render_mode unshaded, cull_disabled;
uniform vec3 sun;
uniform vec3 sun_light : source_color;
uniform vec3 sky_light : source_color;
varying vec3 light;

void vertex() {
	light = sky_light * 2.0 * (0.72 + 0.28 * NORMAL.y) + sun_light * max(dot(NORMAL, sun), 0.0) * COLOR.a;
}

void fragment() {
	vec3 paint = pow(COLOR.rgb, vec3(2.2));
	ALBEDO = mix(paint * light, paint * 1.9 + 0.08, UV.x);
}
