// The air over the megacity on a late afternoon, shared by its sky and everything seen through it.
uniform vec3 sun; // towards it
uniform vec3 sun_light : source_color;
uniform vec3 sky_light : source_color; // what reaches the shade from above
uniform vec3 bounce : source_color; // and from below
uniform vec3 horizon : source_color;
uniform vec3 middle : source_color;
uniform vec3 zenith : source_color;

// The sky without clouds.
vec3 evening(vec3 d) {
	vec3 color = mix(mix(horizon, middle, smoothstep(0.0, 0.20, d.y)), zenith, smoothstep(0.12, 0.62, d.y));
	float near = max(dot(d, sun), 0.0);
	return color + sun_light * near * near * near * near * 0.14;
}

// `clear` is 1 for what should stand out.
vec3 hazy(vec3 color, vec3 way, float away, float clear) {
	float d = max(away - 350.0, 0.0) / 3600.0;
	float thick = (1.0 - exp(-d * (0.35 + d))) * (0.94 - 0.40 * clear);
	thick = max(thick, smoothstep(4500.0, 5450.0, away));
	return mix(color, evening(vec3(way.x, 0.03, way.z)), thick);
}
