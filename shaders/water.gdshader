shader_type spatial;
// Rivers and lakes of water, ice or lava. UV.x is how deep it is in metres, UV.y sets
// facets apart, vertex alpha is how much sun gets there. Opaque, so it costs little.
render_mode unshaded, cull_disabled;
uniform vec3 sun;
uniform vec3 sun_light : source_color;
uniform vec3 sky_light : source_color;
uniform vec3 horizon : source_color;
uniform vec3 zenith : source_color;
uniform vec3 tone : source_color;
uniform vec3 deep : source_color;
uniform float seen_below = 0.0; // 1 where one can be under it
uniform float glow = 0.0; // 1 for lava
uniform float shine = 1.0; // how much of the sky it mirrors
uniform float lava_above = 1e9; // metres up from where it is lava instead
varying vec3 place;
varying float lit;
varying flat float facet;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	lit = COLOR.a;
	facet = UV.y;
}

void fragment() {
	float turn = facet * 6.28 + TIME * (0.5 + facet * 0.5);
	vec3 n = normalize(vec3(sin(turn) * 0.05, 1.0, cos(turn) * 0.05)); // each facet rocks gently
	vec3 from = normalize(place - CAMERA_POSITION_WORLD);
	vec3 up = reflect(from, n);
	vec3 paint = mix(tone, deep, smoothstep(0.0, 7.0, UV.x));
	vec3 water = paint * (sky_light * 1.5 + sun_light * sun.y * lit);
	float mirror = shine * mix(0.10, 0.85, pow(1.0 - clamp(up.y, 0.0, 1.0), 3.0));
	water = mix(water, mix(horizon, zenith, clamp(up.y * 1.6, 0.0, 1.0)), mirror);
	water += sun_light * shine * lit * smoothstep(0.988, 1.0, dot(up, sun)) * 0.7;
	water = mix(water, sun_light * (0.35 + 0.5 * lit), (1.0 - glow) * shine * (1.0 - smoothstep(0.3, 1.3, UV.x)) * 0.55); // foam along the banks
	vec3 lava = mix(paint, deep * 0.45, smoothstep(0.25, 0.9, sin(turn) * 0.5 + 0.5) * 0.6) * 1.5;
	if (place.y > lava_above) {
		lava = mix(vec3(1.0, 0.27, 0.03), vec3(0.42, 0.03, 0.005), smoothstep(0.25, 0.9, sin(turn) * 0.5 + 0.5) * 0.6) * 1.5;
	}
	ALBEDO = mix(water, lava, max(glow, step(lava_above, place.y)));
	if (seen_below > 0.5 && CAMERA_POSITION_WORLD.y < place.y) {
		// From below: bright ripples, brightest overhead and toward the sun
		float over = clamp(from.y, 0.0, 1.0);
		float wave = sin(place.x * 0.0851 + TIME * 1.1) + sin(place.z * 0.1112 - TIME * 0.9 + place.x * 0.0327) + sin((place.x + place.z) * 0.0589 + TIME * 0.7);
		float net = smoothstep(0.55, 0.0, abs(wave));
		ALBEDO = mix(deep * 0.75, tone * 1.15 + 0.10, smoothstep(0.05, 0.75, over)) + vec3(0.75, 1.0, 0.95) * net * 0.30 * over + sun_light * smoothstep(0.90, 1.0, dot(from, sun)) * 0.8;
	}
}
