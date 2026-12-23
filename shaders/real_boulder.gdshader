shader_type spatial;
uniform vec3 dark_tone : source_color;
uniform vec3 light_tone : source_color;
uniform sampler2D surface : repeat_enable, filter_linear_mipmap;
varying vec3 place;
varying vec3 facing;
varying float sun;
varying float low;

void vertex() {
	place = VERTEX * length(MODEL_MATRIX[0].xyz);
	facing = NORMAL;
	sun = COLOR.a;
	low = VERTEX.y;
}

void fragment() {
	vec3 w = pow(abs(normalize(facing)), vec3(4.0));
	w /= w.x + w.y + w.z;
	vec4 s = texture(surface, place.zy / 9.0) * w.x + texture(surface, place.xz / 9.0) * w.y + texture(surface, place.xy / 9.0) * w.z;
	ALBEDO = mix(dark_tone, light_tone, s.b) * (0.6 + s.a * 0.5);
	ROUGHNESS = 0.95;
	AO = smoothstep(-0.8, 0.7, facing.y) * 0.4 + 0.6;
	ALBEDO *= smoothstep(-0.25, 0.35, low) * 0.5 + 0.5; // darker where it meets the ground
}

void light() {
	DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT) * 0.9 + 0.1, 0.0, 1.0) * ATTENUATION * LIGHT_COLOR * sun / PI;
}
