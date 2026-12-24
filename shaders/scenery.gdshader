shader_type spatial;
// Small things on the land, many at once, lit like ground.gdshader. UV.x is the light
// they give off, the alpha of the instance how much sun reaches it.
render_mode unshaded, cull_disabled;
uniform vec3 sun;
uniform vec3 sun_light : source_color;
uniform vec3 sky_light : source_color;
varying vec3 light;

void vertex() {
	vec3 n = normalize(mat3(MODEL_MATRIX) * NORMAL);
	light = sky_light * 2.0 * (0.72 + 0.28 * n.y) + sun_light * max(dot(n, sun), 0.0) * COLOR.a;
}

void fragment() {
	vec3 paint = pow(COLOR.rgb, vec3(2.2));
	ALBEDO = mix(paint * light, paint * 1.5 + 0.04, UV.x);
}
