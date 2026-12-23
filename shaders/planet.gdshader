shader_type spatial;
render_mode unshaded;
uniform sampler2D surface : source_color, filter_nearest;
uniform vec3 sun;
varying vec3 n;

void vertex() { n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz); }

void fragment() {
	float d = clamp(dot(normalize(n), sun) * 1.15 + 0.08, 0.0, 1.0);
	float edge = pow(1.0 - max(dot(NORMAL, VIEW), 0.0), 3.0);
	ALBEDO = texture(surface, UV).rgb * mix(0.015, 0.85, d) + vec3(0.10, 0.45, 0.60) * edge * d;
}
