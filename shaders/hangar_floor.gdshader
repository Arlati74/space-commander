shader_type spatial;
// Polished deck plates. What stands on them is drawn once more from below the floor, into `mirror`.
uniform sampler2D mirror : source_color, filter_linear, repeat_disable;
uniform sampler2D surface : repeat_enable, filter_linear_mipmap_anisotropic;
uniform bool textured = false;
uniform float shine = 1.0;
varying vec3 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec4 s = textured ? texture(surface, place.xz / 14.0) : vec4(0.5, 0.5, 0.62, 1.0);
	vec4 fine = textured ? texture(surface, place.xz / 5.0) : s;
	vec2 lean = (s.rg * 2.0 - 1.0) * 0.6 + (fine.rg * 2.0 - 1.0) * 0.25;
	// Seams between the plates
	vec2 cell = abs(fract(place.xz / vec2(7.5, 7.5)) - 0.5);
	vec2 wide = fwidth(place.xz / 7.5);
	float seam = max(smoothstep(0.5 - 0.006 - wide.x, 0.5, cell.x), smoothstep(0.5 - 0.006 - wide.y, 0.5, cell.y));
	float slant = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rough = clamp(1.0 - s.b * 0.9, 0.0, 1.0);
	vec2 at = vec2(SCREEN_UV.x, 1.0 - SCREEN_UV.y) + lean * 0.004;
	vec3 seen = vec3(0.0);
	float sum = 0.0;
	float spread = 0.0008 + 0.0034 * rough;
	for (int i = -2; i <= 2; i++) {
		for (int j = -3; j <= 3; j++) {
			float w = exp(-float(i * i) * 0.4 - float(j * j) * 0.18);
			seen += texture(mirror, at + vec2(float(i) * spread * 0.55, float(j) * spread * 1.5)).rgb * w;
			sum += w;
		}
	}
	seen /= sum;
	float strength = mix(0.22, 0.95, pow(slant, 2.0)) * mix(1.0, 0.6, rough) * shine * (1.0 - seam * 0.8);
	vec3 paint = pow(COLOR.rgb, vec3(2.2));
	ALBEDO = paint * mix(1.0, 0.45 + fine.b * 0.9, textured ? 1.0 : 0.0) * (1.0 - seam * 0.6);
	ROUGHNESS = 0.42 + 0.3 * rough;
	SPECULAR = 0.25;
	METALLIC = 0.0;
	EMISSION = seen * strength;
}
