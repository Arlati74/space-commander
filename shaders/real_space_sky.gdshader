shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, depth_draw_never;
// Deep space: faint gas with dark lanes, and thousands of small stars.
uniform vec3 base : source_color;
uniform vec3 cloud_a : source_color;
uniform vec3 cloud_b : source_color;
uniform vec3 sun_light : source_color;
uniform vec3 sun;
uniform float thick = 0.9;
uniform float offset = 0.0;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
#include "res://shaders/bend.gdshaderinc"
varying vec3 way;

void vertex() {
	way = VERTEX;
}

vec4 around(vec3 d, float size) {
	vec3 k = pow(abs(d), vec3(6.0));
	k /= k.x + k.y + k.z;
	return texture(noise, d.zy * size + offset) * k.x + texture(noise, d.xz * size + offset * 1.7) * k.y + texture(noise, d.xy * size + offset * 2.3) * k.z;
}

float stars(vec3 d, float count, float share) {
	vec3 p = d * count;
	vec3 cell = floor(p);
	vec3 r = fract(sin(vec3(dot(cell, vec3(127.1, 311.7, 74.7)), dot(cell, vec3(269.5, 183.3, 246.1)), dot(cell, vec3(113.5, 271.9, 124.6)))) * 43758.5);
	float away = length(p - cell - 0.25 - r * 0.5);
	return smoothstep(0.11, 0.02, away) * step(1.0 - share, fract(r.x * 17.0 + r.y * 5.0)) * (0.25 + r.z * r.z * 1.4);
}

void fragment() {
	vec3 d = unbent(normalize(way));
	vec4 wide = around(d, 0.35);
	vec4 mid = around(d + (wide.rgb - 0.5) * 0.35, 0.9);
	vec4 fine = around(d + (mid.rgb - 0.5) * 0.10, 3.1);
	float band = exp(-pow(dot(d, normalize(vec3(0.25, 0.9, 0.35))) / 0.42, 2.0));
	float gas = smoothstep(0.42, 1.05, wide.g * 0.55 + mid.r * 0.45 + fine.r * 0.22) * (0.25 + 0.75 * band);
	float lanes = smoothstep(0.55, 0.92, mid.b * 0.7 + fine.b * 0.3) * band;
	vec3 color = base * 0.8 + mix(cloud_a, cloud_b, smoothstep(0.35, 0.65, wide.r)) * gas * thick * (0.5 + fine.r * 0.7) * (1.0 - lanes * 0.75);
	color += (stars(d, 90.0, 0.05) * 1.3 + stars(d, 210.0, 0.06 + band * 0.10) * 0.6) * vec3(0.9, 0.95, 1.0) * (1.0 - lanes * 0.6);
	float near_sun = max(dot(d, sun), 0.0);
	color += sun_light * (pow(near_sun, 900.0) * 1.2 + pow(near_sun, 60.0) * 0.10);
	ALBEDO = color;
}
