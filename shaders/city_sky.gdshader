shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, depth_draw_never;
// Evening over the megacity: clouds that catch the sun, mountains, and before them more towers.
#include "res://shaders/city_air.gdshaderinc"
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform float fine = 0.0; // 1 in the realistic style
varying vec3 dir;

void vertex() {
	dir = VERTEX;
}

float roll(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5);
}

float hills(float x) {
	return 0.040 + 0.030 * sin(x * 7.0) * sin(x * 3.0 + 1.0) + 0.020 * abs(sin(x * 19.0 + 2.0)) + 0.008 * abs(sin(x * 53.0)) + 0.004 * sin(x * 131.0);
}

void fragment() {
	vec3 d = normalize(dir);
	float up = max(d.y, 0.0);
	vec3 color = evening(d);
	float near = dot(d, sun);
	color = mix(color, vec3(1.0, 0.96, 0.84) * (1.0 + 2.0 * fine), smoothstep(0.99925, 0.99940, near));
	float turn = atan(d.x, d.z);
	if (d.y > 0.02) {
		// Two sheets of clouds, flat below and heaped above
		vec2 at = d.xz / (d.y + 0.16);
		vec4 a = textureLod(noise, at * 0.052 + TIME * 0.00035, fine > 0.5 ? 1.0 : 3.5);
		vec4 b = textureLod(noise, at * 0.21 + 0.3 - TIME * 0.0004, fine > 0.5 ? 1.0 : 3.0);
		vec2 toward = normalize(sun.xz) * 0.013;
		float puff = a.r * 0.70 + b.g * 0.30;
		float beyond = textureLod(noise, at * 0.052 + toward + TIME * 0.00035, 1.0).r * 0.70 + b.g * 0.30;
		vec3 bright = mix(vec3(1.0, 0.80, 0.62), vec3(1.0, 0.93, 0.84), smoothstep(0.1, 0.6, up));
		vec3 dark = mix(vec3(0.86, 0.46, 0.42), vec3(0.50, 0.42, 0.66), smoothstep(0.06, 0.45, up));
		float shown = smoothstep(0.03, 0.12, d.y);
		if (fine > 0.5) {
			float c = smoothstep(0.50, 0.70, puff);
			color = mix(color, mix(bright, dark, clamp((beyond - puff) * 9.0 + puff * 0.9 - 0.20, 0.0, 1.0)), c * shown * 0.85);
		} else {
			puff = mix(puff, a.r, 0.6);
			color = mix(color, mix(color, mix(bright, dark, 0.45), 0.60), smoothstep(0.560, 0.565, puff) * shown);
			color = mix(color, bright, smoothstep(0.585, 0.590, puff) * shown * 0.85);
		}
	}
	// Mountains, lit from the side of the sun
	float line = hills(turn);
	if (d.y < line) {
		float slope = (hills(turn + 0.012) - hills(turn - 0.012)) * 40.0;
		float ridge = sin(turn * 90.0 + d.y * 260.0) * 0.18;
		vec3 rock = mix(vec3(0.46, 0.34, 0.52), vec3(0.93, 0.52, 0.32), smoothstep(-0.5, 0.5, slope * sign(sun.x) + ridge));
		color = mix(mix(rock, horizon, 0.38), horizon, exp(-up * 34.0) * 0.8);
	}
	// Towers beyond the towers
	for (int row = 0; row < 2; row++) {
		float k = float(row);
		float x = turn * (46.0 - 14.0 * k) + k * 0.37;
		float which = floor(x);
		float in_x = abs(fract(x) - 0.5) * 2.0;
		float tall = (0.022 + 0.085 * pow(roll(vec2(which, k + 1.0)), 3.0)) * (1.10 - k * 0.2);
		tall *= in_x < 0.35 ? 1.0 : in_x < 0.65 ? 0.82 : in_x < 0.92 ? 0.6 : 0.35;
		if (d.y < tall) {
			vec3 wall = mix(vec3(0.55, 0.42, 0.62), vec3(0.88, 0.58, 0.48), roll(vec2(which, 9.0)));
			wall *= fract(x) > 0.5 == sun.x > 0.0 ? 1.12 : 0.88;
			color = mix(mix(wall, horizon, 0.62 - 0.16 * k), horizon, exp(-up * 40.0) * 0.85);
		}
	}
	ALBEDO = color;
}
