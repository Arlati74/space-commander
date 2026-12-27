shader_type spatial;
render_mode unshaded, fog_disabled;
// Io, Europa, Ganymede or Callisto, by what covers it.
#include "backdrop.gdshaderinc"
uniform vec3 sun;
uniform vec3 sun_light : source_color = vec3(1.0);
uniform vec3 low : source_color;
uniform vec3 high : source_color;
uniform vec3 mark : source_color; // of spots and cracks
uniform float spots = 0.0;
uniform float cracks = 0.0;
uniform float scale = 0.4;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
varying vec3 dir;
varying vec3 way;

void vertex() {
	dir = NORMAL;
	way = mat3(MODEL_MATRIX) * NORMAL;
	POSITION = behind(PROJECTION_MATRIX, (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, 8800.0);
}

vec4 around(vec3 d, float size) {
	vec3 k = pow(abs(d), vec3(6.0));
	k /= k.x + k.y + k.z;
	return texture(noise, d.zy * size) * k.x + texture(noise, d.xz * size + 0.3) * k.y + texture(noise, d.xy * size + 0.6) * k.z;
}

void fragment() {
	vec3 d = normalize(dir);
	vec4 a = around(d, scale);
	vec4 b = around(d + (a.rgb - 0.5) * 0.15, scale * 3.2);
	vec3 paint = mix(low, high, smoothstep(0.38, 0.62, a.r * 0.6 + b.r * 0.4));
	paint = mix(paint, mark, smoothstep(0.60, 0.72, b.g * 0.7 + a.g * 0.3) * spots);
	float lines = max(smoothstep(0.022, 0.0, abs(a.b - 0.5)), smoothstep(0.03, 0.0, abs(b.b - 0.5)) * 0.6);
	paint = mix(paint, mark, lines * cracks);
	paint *= 0.8 + b.a * 0.0 + b.b * 0.4;
	vec3 n = normalize(way);
	float light = smoothstep(-0.04, 0.75, dot(n, sun) + (b.r - 0.5) * 0.12);
	ALBEDO = paint * (light * sun_light * 1.2 + vec3(0.016, 0.010, 0.008));
}
