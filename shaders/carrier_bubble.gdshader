shader_type spatial;
// The shield around the alien carrier: faint in the middle, bright at the rim, with a
// honeycomb that lights up where shots hit it.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 tint : source_color = vec3(0.16, 0.85, 0.80);
uniform float power = 1.0; // share of its generators that still run
uniform float gone = 0.0; // 0 to 1 while it falls apart
uniform vec4 hits[8]; // where on the unit sphere, and how long ago in seconds
varying vec3 place;

float comb(vec2 p) {
	const vec2 s = vec2(1.0, 1.7320508);
	vec2 a = mod(p, s) - s * 0.5;
	vec2 b = mod(p - s * 0.5, s) - s * 0.5;
	vec2 g = dot(a, a) < dot(b, b) ? a : b;
	g = abs(g);
	return 0.5 - max(dot(g, normalize(s)), g.x);
}

void vertex() {
	place = VERTEX;
}

void fragment() {
	vec3 n = normalize(place);
	vec3 a = abs(n);
	vec2 flat_place = a.x > a.y && a.x > a.z ? n.zy * vec2(1.6, 1.0) / a.x : a.y > a.z ? n.xz * vec2(1.0, 1.6) / a.y : n.xy * vec2(1.6, 1.0) / a.z;
	float cell = comb(flat_place * 14.0);
	float wide = fwidth(cell) + 0.0001;
	float line = 1.0 - smoothstep(0.02, 0.05 + wide, cell);
	line *= clamp(0.35 / wide * 0.05, 0.0, 1.0); // far away it melts into the glow
	float slant = 1.0 - abs(dot(normalize(NORMAL), VIEW));
	float rim = pow(slant, 3.0);
	float wave = 0.5 + 0.5 * sin(place.y * 9.0 - TIME * 1.3 + sin(place.z * 5.0 + TIME * 0.5));
	float weak = 1.0 - power;
	float flicker = 1.0 - weak * 0.55 * step(0.55, fract(sin(floor(TIME * 13.0) * 12.99 + floor(place.z * 4.0)) * 4375.5));
	float light = (rim * 0.45 + 0.008 + 0.012 * wave + line * (0.05 + 0.14 * rim)) * mix(0.5, 1.0, power) * flicker;
	float struck = 0.0;
	for (int i = 0; i < 8; i++) {
		float age = hits[i].w;
		if (age < 0.9) {
			float far = distance(n, hits[i].xyz);
			float ring = exp(-pow((far - age * 0.16) * 60.0, 2.0));
			struck += (ring * 0.9 + exp(-far * 38.0) * (0.35 + line)) * (1.0 - age / 0.9);
		}
	}
	vec3 color = mix(tint, vec3(1.0, 0.45, 0.75), weak * 0.35) * light + mix(tint, vec3(1.0), 0.45) * min(struck, 1.4);
	if (gone > 0.0) { // it tears open, cell by cell
		float when = fract(sin(dot(floor(n * 11.0), vec3(12.9, 78.2, 37.7))) * 43758.5) * 0.75;
		float left = 1.0 - smoothstep(when, when + 0.12, gone);
		color = color * left * (1.0 + gone * 3.0) + tint * left * step(when - 0.10, gone) * 0.8;
	}
	ALBEDO = color;
}
