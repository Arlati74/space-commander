shader_type spatial;
render_mode fog_disabled;
// A planet far away: colours by height, clouds, and air glowing at the edge.
uniform vec3 colors[5] : source_color;
uniform vec3 air : source_color = vec3(0.35, 0.6, 1.0);
uniform float clouds = 0.6;
uniform float craters = 0.0;
uniform float haze = 0.0; // how much a daytime sky washes it out
uniform vec3 sky : source_color;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 dir;

void vertex() {
	dir = normalize(VERTEX);
}

vec4 around(vec3 d, float size) {
	vec3 k = pow(abs(d), vec3(6.0));
	k /= k.x + k.y + k.z;
	return texture(noise, d.zy * size) * k.x + texture(noise, d.xz * size + 0.3) * k.y + texture(noise, d.xy * size + 0.6) * k.z;
}

float land(vec3 d) {
	vec4 a = around(d, 0.31);
	vec4 b = around(d + (a.rgb - 0.5) * 0.2, 1.1);
	vec4 c = around(d, 4.0);
	return a.g * 0.5 + b.r * 0.35 + c.r * 0.15 + (b.b - 0.5) * 0.12 + max(abs(d.y) - 0.76, 0.0) * 2.2;
}

void fragment() {
	vec3 d = normalize(dir);
	float h = land(d);
	float t = clamp((h - 0.28) * 1.9, 0.0, 0.999) * 4.0;
	int i = int(t);
	vec3 paint = mix(colors[i], colors[min(i + 1, 4)], smoothstep(0.1, 0.9, fract(t)));
	// Slopes, from the height a little to either side
	vec3 side = normalize(cross(d, vec3(0.0, 1.0, 0.01)));
	vec3 up = cross(side, d);
	float dx = land(normalize(d + side * 0.006)) - h;
	float dy = land(normalize(d + up * 0.006)) - h;
	vec3 turned = normalize(d - (side * dx + up * dy) * (7.0 + craters * 14.0));
	vec4 swirl = around(d + (around(d, 0.5).rgb - 0.5) * 0.3, 1.4);
	float cover = smoothstep(0.55, 0.85, swirl.r * 0.75 + around(d, 5.0).r * 0.3) * clouds;
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(mix(turned, d, cover), 0.0)).xyz);
	float edge = 1.0 - clamp(dot(normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(d, 0.0)).xyz), VIEW), 0.0, 1.0);
	ALBEDO = mix(mix(paint, vec3(0.92), cover), air, pow(edge, 2.5) * 0.6 * (1.0 - craters)) * (1.0 - haze) * mix(0.55, 1.0, craters);
	ROUGHNESS = 0.9;
	SPECULAR = 0.2;
	EMISSION = sky * haze;
}

void light() {
	float sun = smoothstep(-0.06, 0.9, dot(NORMAL, LIGHT));
	DIFFUSE_LIGHT += sun * LIGHT_COLOR / PI;
}
