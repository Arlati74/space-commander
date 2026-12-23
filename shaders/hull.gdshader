shader_type spatial;
// Flat-shaded hull and rock surfaces: painted by vertex colour, lit in steps.
// Vertex alpha 0 marks a self-lit part.
render_mode specular_disabled;
uniform sampler2D detail : source_color, filter_nearest, repeat_enable;
uniform float steps = 5.0;
uniform float rim = 0.25;
uniform float glow = 1.0;

void fragment() {
	vec3 paint = pow(COLOR.rgb, vec3(2.2));
	float lit = step(COLOR.a, 0.5);
	ALBEDO = mix(paint * texture(detail, UV).rgb, vec3(0.0), lit);
	float edge = step(0.72, 1.0 - max(dot(NORMAL, VIEW), 0.0));
	EMISSION = paint * lit * glow + vec3(0.05, 0.12, 0.22) * edge * rim * (1.0 - lit);
}

void light() {
	float d = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	DIFFUSE_LIGHT += ceil(d * steps - 0.15) / steps * ATTENUATION * LIGHT_COLOR / PI;
}
