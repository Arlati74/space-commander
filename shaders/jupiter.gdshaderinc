// What both looks of Jupiter share. Places on it are (east, north) in radians.
uniform vec2 spot; // the Great Red Spot
uniform vec2 spot_size;
uniform vec3 sun; // toward it, seen from the planet
uniform vec3 sun_light : source_color = vec3(1.0);
uniform float clock = 0.0; // seconds, faster when angry
uniform float anger = 0.0;
uniform vec4 flashes[3]; // place, reach, strength
uniform vec4 shade; // a moon's shadow: place, reach
uniform sampler2D bands : repeat_disable, filter_linear; // colour by latitude, and how wild the clouds are
const float NORTH = 0.9; // the latitude at the end of `bands`

// The winds part around the spot, so the bands do as well.
float around_spot(vec2 at, float r) {
	return spot.y + (at.y - spot.y) * (1.0 - 1.0 / max(r * r * r * r, 1.0));
}

float lightning(vec2 at) {
	float light = 0.0;
	for (int i = 0; i < 3; i++) {
		vec2 off = (at - flashes[i].xy) / flashes[i].z;
		light += flashes[i].w * exp(-dot(off, off) * 2.5);
	}
	return light;
}

float moon_shadow(vec2 at) {
	return smoothstep(0.75, 1.15, length((at - shade.xy) / vec2(shade.z * 1.35, shade.z)));
}
