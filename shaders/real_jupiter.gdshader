shader_type spatial;
render_mode unshaded, fog_disabled;
// Jupiter with flowing clouds. Six texture reads: one wide, two sizes at two moments
// that fade into each other (so the clouds can flow forever), and the band colours.
#include "backdrop.gdshaderinc"
#include "jupiter.gdshaderinc"
uniform sampler2D noise : repeat_enable, filter_linear_mipmap_anisotropic;
const float LAP = 60.0; // seconds before a moment starts over
varying vec3 out_there;
varying vec3 eye_way;

void vertex() {
	out_there = NORMAL;
	eye_way = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz - VERTEX;
	POSITION = behind(PROJECTION_MATRIX, (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, 8500.0);
}

vec2 turn(vec2 v, float angle) {
	float c = cos(angle);
	float s = sin(angle);
	return vec2(c * v.x - s * v.y, s * v.x + c * v.y);
}

// White ovals in a row, each somewhere in its own stretch of the band
float pearls(vec2 at, float ragged) {
	float white = 0.0;
	for (int i = 0; i < 2; i++) {
		vec2 grid = i == 0 ? vec2(7.0, spot.y - 0.158) : vec2(9.0, spot.y + 0.205);
		float east = (at.x + clock * (i == 0 ? 0.0004 : -0.0005)) * grid.x;
		float some = fract(sin(floor(east) * 12.99 + float(i) * 4.1) * 437.5);
		vec2 off = vec2((fract(east) - 0.3 - some * 0.4) / grid.x, (at.y - grid.y) * 1.9) / (0.020 + 0.018 * some);
		float far = length(off) + ragged * 0.35;
		white += smoothstep(1.0, 0.75, far) * (1.0 - 0.35 * smoothstep(0.35, 0.6, far) * smoothstep(0.95, 0.7, far));
	}
	return white * 0.85;
}

void fragment() {
	vec2 at = UV;
	vec2 from = (at - spot) / spot_size;
	float r = length(from);
	float lat = around_spot(at, r);
	float inside = smoothstep(1.05, 0.93, r);
	float near_spot = exp(-max(r - 1.0, 0.0) * 2.4);

	// Where the clouds here were a while ago
	float lap = clock / LAP;
	float t1 = fract(lap);
	float t2 = fract(lap + 0.5);
	float share = abs(t1 * 2.0 - 1.0); // of the second moment
	float wind = 0.0030 * sin(lat * 19.0) * (1.0 - near_spot);
	float swirl = near_spot * mix(0.020, 0.045, inside);
	float twist = (3.2 * r + 1.0) * inside + near_spot * 0.9 * (1.0 - inside);
	vec2 size = mix(vec2(1.0), spot_size.yx / spot_size.y, near_spot);
	vec2 one = spot + turn(from, twist - swirl * (t1 - 0.5) * LAP) * spot_size - vec2(wind * (t1 - 0.5) * LAP, 0.0);
	vec2 two = spot + turn(from, twist - swirl * (t2 - 0.5) * LAP) * spot_size - vec2(wind * (t2 - 0.5) * LAP, 0.0);
	vec2 along = mix(vec2(0.24, 1.0), vec2(0.62, 1.0), smoothstep(0.1, 0.8, near_spot));
	float even = 1.0 / sqrt(share * share + (1.0 - share) * (1.0 - share));

	vec4 wide = texture(noise, at * vec2(0.55, 0.9) + vec2(clock * 0.0002, 0.37)) - 0.5;
	vec4 mid = (mix(texture(noise, one * along * 1.9 + wide.rg * 0.10), texture(noise, two * along * 1.9 + wide.rg * 0.10 + 0.43), share) - 0.5) * even;
	vec2 curl = mid.ga * vec2(0.16, 0.10);
	vec4 fine = (mix(texture(noise, one * along * 7.0 + curl * 2.6), texture(noise, two * along * 7.0 + curl * 2.6 + 0.71), share) - 0.5) * even;

	// Edges of the bands: waves, and hooks blown sideways
	lat += wide.a * 0.022 + mid.r * 0.034 + fine.r * 0.016;
	vec4 band = texture(bands, vec2(lat / NORTH * 0.5 + 0.5, 0.5));
	vec3 paint = band.rgb;
	float cloud = mid.g * 0.5 + fine.g * 0.8;
	paint *= 1.0 + cloud * mix(0.40, 1.3, band.a);
	paint = mix(paint, vec3(0.90, 0.80, 0.66), smoothstep(0.10, 0.60, fine.a + mid.a * 0.8) * band.a * 0.65);
	paint = mix(paint, vec3(0.30, 0.34, 0.38), smoothstep(0.16, 0.60, wide.g * 0.8 - mid.a - fine.a * 0.6) * (1.0 - band.a) * 0.5); // blue-grey gaps
	paint = mix(paint, vec3(1.0, 0.94, 0.82) * (1.0 + cloud * 0.4), pearls(at, fine.r));

	// The spot: a pale collar, then deeper and deeper red
	float depth = clamp(1.02 - r + mid.r * 0.30 + fine.r * 0.16, 0.0, 1.0);
	vec3 red = mix(vec3(0.78, 0.40, 0.20), vec3(0.62, 0.17, 0.07), smoothstep(0.05, 0.35, depth));
	red = mix(red, vec3(0.36, 0.065, 0.03), smoothstep(0.45, 0.95, depth));
	red *= 1.0 + (mid.g + fine.g) * 0.9;
	paint = mix(paint, red, smoothstep(0.02, 0.10, depth) * inside);

	vec3 n = normalize(out_there);
	float light = dot(n, sun);
	float day = smoothstep(-0.10, 0.85, light + cloud * 0.16);
	vec3 color = paint * day * mix(vec3(1.0, 0.55, 0.32), vec3(1.0), smoothstep(0.0, 0.4, day)) * sun_light * 1.3 * mix(0.2, 1.0, moon_shadow(at));
	float edge = 1.0 - clamp(dot(n, normalize(eye_way)), 0.0, 1.0);
	color = mix(color * (1.0 - edge * 0.35), vec3(1.0, 0.70, 0.45) * smoothstep(-0.15, 0.6, light), pow(edge, 6.0) * 0.6);

	// Waking up: embers between the clouds, brightest in the spot
	float gaps = smoothstep(0.06, 0.40, -cloud);
	color *= 1.0 - anger * mix(0.25, 0.5, inside);
	color += vec3(1.0, 0.16, 0.025) * anger * (inside * (0.03 + gaps * 1.5 + depth * depth * depth * 0.5) + (1.0 - inside) * near_spot * gaps * 0.7);
	color += mix(vec3(0.45, 0.55, 1.0), vec3(1.0, 0.95, 0.9), 0.4) * lightning(at + curl * 0.3) * (0.35 + smoothstep(-0.2, 0.3, cloud) * 1.1);
	ALBEDO = max(color, vec3(0.0));
}
