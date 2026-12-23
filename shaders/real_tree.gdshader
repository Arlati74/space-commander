shader_type spatial;
render_mode cull_disabled;
varying float hue;
varying float sun;
varying float inner;

void vertex() {
	sun = COLOR.a;
	inner = COLOR.g;
	hue = fract(sin(dot(MODEL_MATRIX[3].xz, vec2(12.9, 78.2))) * 437.5);
}

void fragment() {
	vec3 green = mix(vec3(0.020, 0.045, 0.016), vec3(0.075, 0.105, 0.030), inner * (0.6 + hue * 0.6));
	ALBEDO = inner < 0.01 ? vec3(0.06, 0.04, 0.025) : green;
	ROUGHNESS = 0.95;
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
}

void light() {
	DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION * LIGHT_COLOR * sun / PI;
}
