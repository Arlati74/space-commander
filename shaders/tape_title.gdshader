shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
// Lettering played back from a worn tape: colours that do not quite meet, light that smears to
// the right, and slices that slip sideways while it finds its track.
uniform float loose = 0.0; // 1 is badly out of track, 0 as good as this tape gets
uniform float seed = 0.0;
uniform float time = 0.0;
uniform float still = 0.0; // 1 for no movement at all
uniform vec2 extent = vec2(1920.0, 340.0);
uniform float line = 3.0;

varying float shown; // the fragment's own COLOR already holds the lettering, in its first place

void vertex() {
	shown = COLOR.a;
}

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

void fragment() {
	vec2 at = UV * extent;
	float slice = floor(at.y / 23.0 + hash(vec2(floor(at.y / 41.0), seed)));
	float slip = hash(vec2(slice, seed)) - 0.5;
	slip *= step(0.45, hash(vec2(slice, seed + 7.0)));
	float row = floor(at.y / 2.0);
	float shake = (hash(vec2(row, floor(time * 12.0))) - 0.5) * (1.0 - still);
	float bow = sin(at.y * 0.021 + time * 0.7) * 1.1 * (1.0 - still);
	float x = (slip * 190.0 * loose * loose + shake * (1.1 + 7.0 * loose) + bow) / extent.x;
	float apart = (2.2 + 6.5 * loose) / extent.x;
	vec4 r = texture(TEXTURE, UV + vec2(x - apart, 0.0));
	vec4 g = texture(TEXTURE, UV + vec2(x, 0.0));
	vec4 b = texture(TEXTURE, UV + vec2(x + apart, 0.0));
	vec3 color = vec3(r.r, g.g, b.b);
	color = mix(vec3(dot(color, vec3(0.3, 0.45, 0.25))), color, 0.72);
	vec3 smear = vec3(0.0);
	for (int i = 1; i <= 6; i++) {
		float back = float(i) * (7.0 + 9.0 * loose) / extent.x;
		smear += texture(TEXTURE, UV + vec2(x - back, 0.0)).rgb * (1.0 - float(i) / 7.0);
	}
	color += smear * vec3(0.045, 0.06, 0.075) * (1.0 + loose);
	float worn = hash(vec2(floor(at.x / 7.0) + floor(time * 8.0 * (1.0 - still)), row));
	color *= 1.0 - 0.3 * step(0.93, worn);
	color *= 1.0 - 0.13 * step(0.5, fract(FRAGCOORD.y / line));
	float body = max(max(r.a, g.a), b.a);
	COLOR = vec4(color, max(body * 0.9, max(color.r, max(color.g, color.b)))) * shown;
}
