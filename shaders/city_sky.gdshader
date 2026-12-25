shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, depth_draw_never;
// Night over the megacity: a glow that rises from the streets, clouds lit from below, a great
// moon, searchlights, and at the edge of the world more towers.
uniform vec3 horizon : source_color;
uniform vec3 zenith : source_color;
uniform vec3 moon : source_color;
uniform vec3 sun; // towards the moon
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform float fine = 0.0; // 1 in the realistic style
varying vec3 way;

void vertex() {
	way = VERTEX;
}

float roll(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5);
}

float smooth_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(roll(i), roll(i + vec2(1, 0)), f.x), mix(roll(i + vec2(0, 1)), roll(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec3 d = normalize(way);
	float up = max(d.y, 0.0);
	float round_ = atan(d.x, d.z) / TAU + 0.5;
	vec3 color = mix(horizon, zenith, smoothstep(0.0, 0.42, up));
	color += horizon * vec3(1.25, 0.65, 0.35) * exp(-up * 13.0) * 0.8;
	// Stars, few of them in all this light
	vec3 p = d * 110.0;
	vec3 cell = floor(p);
	float r = roll(cell.xy + cell.z * 17.3);
	color += vec3(0.9, 0.95, 1.0) * smoothstep(0.12, 0.02, length(fract(p) - 0.5)) * step(0.965, r) * smoothstep(0.12, 0.5, up) * (r - 0.94) * 14.0;
	// The moon
	float near = dot(d, sun);
	float size = 0.99700;
	vec3 side = normalize(cross(sun, vec3(0.0, 1.0, 0.0)));
	vec2 disc = vec2(dot(d, side), dot(d, cross(side, sun))) / sqrt(1.0 - size * size);
	float seas = smooth_noise(disc * 2.6 + 4.0) * 0.6 + smooth_noise(disc * 6.0) * 0.4;
	float edge = max(fwidth(near) * 1.5, 0.00002);
	color += moon * (pow(max(near, 0.0), 220.0) * 0.30 + pow(max(near, 0.0), 14.0) * 0.10);
	color = mix(color, moon * (1.12 - 0.42 * mix(step(0.52, seas), smoothstep(0.35, 0.7, seas), fine)), smoothstep(size - edge, size + edge, near));
	// Clouds, brightest where the city is below them
	vec2 sheet = d.xz / (up + 0.10);
	float puff = fine > 0.5 ? texture(noise, sheet * 0.055 + TIME * 0.0006).r * 0.6 + texture(noise, sheet * 0.17 - TIME * 0.0009).g * 0.4 : smooth_noise(sheet * 0.75 + TIME * 0.006) * 0.62 + smooth_noise(sheet * 1.9) * 0.38;
	float cloud = fine > 0.5 ? smoothstep(0.50, 0.74, puff) : 0.5 * step(0.55, puff) + 0.5 * step(0.66, puff);
	color = mix(color, mix(horizon * vec3(1.35, 0.95, 0.95), zenith * 1.9 + moon * 0.05, smoothstep(0.05, 0.5, up)), cloud * smoothstep(0.02, 0.14, up) * 0.62);
	// Searchlights that play over the clouds
	for (int n = 0; n < 6; n++) {
		float k = float(n);
		float from = fract(0.13 + k * 0.171);
		float lean = sin(TIME * (0.13 + 0.03 * k) + k * 2.1) * 0.55;
		float off = fract(round_ - from + 0.5) - 0.5;
		float away = abs(off * TAU - lean * up) / (0.010 + up * 0.030);
		color += vec3(0.55, 0.65, 0.85) * (1.0 - smoothstep(0.2, 1.0, away)) * (1.0 - smoothstep(0.1, 0.75, up)) * 0.20;
	}
	// Towers beyond the towers
	for (int row = 0; row < 3; row++) {
		float k = float(row);
		float count = 190.0 + 90.0 * (2.0 - k);
		float x = round_ * count + k * 0.37;
		float which = floor(x);
		float in_x = abs(fract(x) - 0.5) * 2.0;
		float tall = (0.030 + 0.115 * pow(roll(vec2(which, k + 1.0)), 3.0)) * (1.15 - k * 0.22);
		tall *= in_x < 0.35 ? 1.0 : in_x < 0.65 ? 0.82 : in_x < 0.92 ? 0.6 : 0.35;
		if (d.y < tall) {
			vec3 wall = mix(horizon * vec3(1.15, 0.8, 0.8), zenith * 0.8, 0.30 + 0.22 * k);
			vec2 panes = vec2(round_ * count * 9.0, d.y * 520.0);
			float lit = step(0.72, roll(floor(panes) + k)) * step(abs(fract(panes.x) - 0.5), 0.3) * step(abs(fract(panes.y) - 0.5), 0.3);
			wall += mix(vec3(1.0, 0.65, 0.3), vec3(0.5, 0.8, 1.0), step(0.8, roll(vec2(which, 3.0)))) * lit * (0.20 + 0.16 * k);
			color = mix(wall, horizon * 1.1, exp(-max(d.y, 0.0) * 42.0) * 0.75);
		}
	}
	ALBEDO = color;
}
