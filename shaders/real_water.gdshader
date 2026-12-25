shader_type spatial;
// Rivers and lakes of water, ice or lava in the realistic look. UV.x is how deep it is in
// metres, vertex alpha how much sun gets there. Opaque, so it costs little.
render_mode unshaded, cull_disabled;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform vec3 sun;
uniform vec3 sun_light : source_color;
uniform vec3 sky_light : source_color;
uniform vec3 horizon : source_color;
uniform vec3 zenith : source_color;
uniform vec3 tone : source_color;
uniform vec3 deep : source_color;
uniform float seen_below = 0.0; // 1 where one can be under it
uniform float glow = 0.0;
uniform float shine = 1.0;
uniform float lava_above = 1e9; // metres up from where it is lava instead
varying vec3 place;
varying float lit;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	lit = COLOR.a;
}

void fragment() {
	// Sizes must divide 1920 m, because the world moves by that much.
	float flow = TIME * 0.004 * mix(1.0, 0.35, glow) * step(0.6, max(shine, glow));
	vec4 a = texture(noise, place.xz / 48.0 + vec2(flow * 6.0, flow * 2.0));
	vec4 b = texture(noise, place.xz / 120.0 - vec2(flow, flow * 3.0));
	vec4 c = texture(noise, place.xz / 384.0 + flow * 0.5);
	float calm = 1.0 - smoothstep(200.0, 2500.0, length(VERTEX));
	vec2 lean = (vec2(a.r, a.g) - 0.5) * 0.10 + (vec2(b.g, b.r) - 0.5) * 0.12;
	vec3 n = normalize(vec3(lean.x * mix(0.3, 1.0, calm), 1.0, lean.y * mix(0.3, 1.0, calm)));
	vec3 up = reflect(normalize(place - CAMERA_POSITION_WORLD), n);
	vec3 paint = mix(tone, deep, clamp(UV.x / 6.0 + (c.r - 0.5) * 0.8, 0.0, 1.0));
	vec3 water = paint * (sky_light * 0.55 + sun_light * sun.y * lit * 0.6);
	float mirror = shine * mix(0.06, 0.9, pow(1.0 - clamp(up.y, 0.0, 1.0), 4.0));
	water = mix(water, mix(horizon, zenith, clamp(up.y * 1.8, 0.0, 1.0)) * 0.9, mirror);
	water += sun_light * shine * lit * pow(clamp(dot(up, sun), 0.0, 1.0), 260.0) * 2.5;
	float foam = (1.0 - smoothstep(0.1, 1.6, UV.x + (a.b - 0.5) * 2.0)) * step(0.6, shine);
	water = mix(water, vec3(0.55) * (0.5 + lit * 0.7), foam * 0.4);
	float plates = b.r * 0.55 + a.g * 0.45;
	float gap = abs(plates - 0.5);
	// Ice: white cracks, and snow blown over it
	float ice = 1.0 - step(0.6, max(shine, glow));
	float white = clamp((1.0 - smoothstep(0.0, 0.022, gap)) * 0.45 * calm + smoothstep(0.5, 0.72, c.g + (a.b - 0.5) * 0.3) * 0.75, 0.0, 1.0);
	water = mix(water, (sky_light * vec3(0.75, 0.85, 1.0) + sun_light * sun.y * lit * 0.9), ice * white);
	// Lava: glowing hot between dark plates of crust
	float heat = pow(1.0 - smoothstep(0.0, 0.17, gap), 1.7) * mix(0.55, 1.0, smoothstep(0.3, 0.7, c.r));
	float molten = step(lava_above, place.y);
	vec3 hot = mix(tone, vec3(1.0, 0.27, 0.03), molten);
	vec3 dull = mix(deep, vec3(0.86, 0.065, 0.004), molten);
	vec3 lava = mix(dull * 0.07, dull * 1.2, smoothstep(0.0, 0.55, heat)) + hot * smoothstep(0.45, 1.0, heat) * 1.1;
	ALBEDO = mix(water, lava, max(glow, molten));
	if (seen_below > 0.5 && CAMERA_POSITION_WORLD.y < place.y) {
		vec3 from = normalize(place - CAMERA_POSITION_WORLD);
		float over = clamp(from.y, 0.0, 1.0);
		float fine = texture(noise, place.xz / 96.0 + vec2(TIME * 0.02, TIME * 0.013)).r;
		float big = texture(noise, place.xz / 240.0 - vec2(TIME * 0.008, TIME * 0.011)).g;
		float net = pow(1.0 - clamp(abs(fine + big - 1.0) * 5.0, 0.0, 1.0), 2.0);
		ALBEDO = mix(deep * 0.35, tone * 0.85, smoothstep(0.05, 0.8, over)) + vec3(0.6, 0.95, 0.9) * net * 0.7 * over + sun_light * pow(clamp(dot(from, sun), 0.0, 1.0), 40.0) * 1.6;
	}
}
