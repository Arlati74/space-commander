shader_type spatial;
// Flat-shaded, vertex-painted surfaces. Vertex alpha 0 marks a self-lit part.
uniform float glow = 1.6;
uniform float rim = 0.35;
uniform vec3 tint : source_color = vec3(1.0);

void fragment() {
	vec3 paint = pow(COLOR.rgb, vec3(2.2));
	float lit = step(COLOR.a, 0.5);
	ALBEDO = paint * tint * (1.0 - lit);
	ROUGHNESS = 0.55;
	SPECULAR = 0.45;
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION = paint * lit * glow + vec3(0.10, 0.22, 0.42) * edge * rim * (1.0 - lit);
}
