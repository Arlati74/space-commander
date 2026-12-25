shader_type spatial;
// Small stones and scrap spiralling into a black hole. Everything is worked out here
// from the clock. Custom data: place in the fall, turn, height, size.
render_mode cull_disabled, depth_draw_opaque;
uniform vec3 center;
uniform float radius;
uniform vec3 axis;
uniform vec3 tint : source_color;
uniform float clock;
uniform float period = 160.0;
uniform float reach = 780.0;
uniform bool textured;
varying float heat;
varying vec3 paint;

void vertex() {
	float age = fract(INSTANCE_CUSTOM.x + clock / period);
	float left = max(1.0 - age, 0.0001);
	float r = reach * sqrt(left);
	float turn = INSTANCE_CUSTOM.y * 6.2831853 + 22.0 * (1.0 - pow(left, 0.25));
	vec3 east = normalize(cross(axis, vec3(0.0, 0.0, 1.0)));
	vec3 north = cross(axis, east);
	vec3 out_way = east * cos(turn) + north * sin(turn);
	vec3 middle = center + out_way * r + axis * (INSTANCE_CUSTOM.z - 0.5) * (30.0 + r * 0.24);
	float close = clamp(1.0 - (r / radius - 1.0) / 1.6, 0.0, 1.0);
	float size = (0.5 + 3.2 * pow(INSTANCE_CUSTOM.w, 4.0)) * smoothstep(0.0, 0.04, age) * step(radius * 0.8, r);
	float spin = clock * (0.3 + INSTANCE_CUSTOM.y) + INSTANCE_CUSTOM.z * 40.0;
	mat3 roll = mat3(vec3(cos(spin), sin(spin), 0.0), vec3(-sin(spin), cos(spin), 0.0), vec3(0.0, 0.0, 1.0));
	vec3 p = roll * VERTEX * size;
	p += out_way * dot(p, out_way) * close * close * 7.0; // pulled into threads
	VERTEX = middle + p;
	NORMAL = roll * NORMAL;
	heat = close;
	paint = mix(vec3(0.16, 0.15, 0.15), vec3(0.38, 0.36, 0.36), fract(INSTANCE_CUSTOM.w * 13.0));
}

void fragment() {
	ALBEDO = paint * (textured ? 0.7 : 1.0);
	ROUGHNESS = 0.9;
	EMISSION = mix(tint, vec3(1.0), 0.3) * heat * heat * 2.2;
}
