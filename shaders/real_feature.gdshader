shader_type spatial;
render_mode cull_disabled;
// Painted things on the land in the realistic style. UV.x is the light they give
// off, UV.y how rough they are: 1 for stone, 0 for metal.
uniform sampler2D stone : repeat_enable, filter_linear_mipmap;
uniform sampler2D plate : repeat_enable, filter_linear_mipmap;
varying vec3 place;
varying vec3 facing;
varying float sun;

void vertex() {
	place = VERTEX;
	facing = NORMAL;
	sun = COLOR.a;
}

void fragment() {
	vec3 w = pow(abs(normalize(facing)), vec3(4.0));
	w /= w.x + w.y + w.z;
	vec3 at = place / 12.0;
	vec4 s = texture(stone, at.zy) * w.x + texture(stone, at.xz) * w.y + texture(stone, at.xy) * w.z;
	vec4 m = texture(plate, at.zy) * w.x + texture(plate, at.xz) * w.y + texture(plate, at.xy) * w.z;
	vec4 t = mix(m, s, step(0.3, UV.y));
	vec3 paint = pow(COLOR.rgb, vec3(2.2));
	ALBEDO = paint * (0.45 + t.b * 0.75) * (1.0 - UV.x);
	ROUGHNESS = mix(0.55, 0.95, UV.y);
	SPECULAR = 0.4;
	EMISSION = paint * UV.x * 2.2;
}

void light() {
	DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION * LIGHT_COLOR * sun / PI;
}
