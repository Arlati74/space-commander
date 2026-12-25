// Where light from far away really comes from, after passing black holes.
uniform vec4 wells[2]; // way to each, and how much it bends light there; 0 for none

vec3 unbent(vec3 way) {
	for (int i = 0; i < 2; i++) {
		if (wells[i].w > 0.0) {
			float near = dot(way, wells[i].xyz);
			vec3 side = way - wells[i].xyz * near;
			float angle = max(atan(length(side), near), 0.0001);
			float turned = angle - wells[i].w / angle * exp(-angle * 1.6);
			way = wells[i].xyz * cos(turned) + normalize(side + vec3(0.000001)) * sin(turned);
		}
	}
	return way;
}

// The other way round: where something far away is seen.
vec3 bent(vec3 way) {
	for (int i = 0; i < 2; i++) {
		if (wells[i].w > 0.0) {
			float near = dot(way, wells[i].xyz);
			vec3 side = way - wells[i].xyz * near;
			float angle = max(atan(length(side), near), 0.0001);
			float seen = 0.5 * (angle + sqrt(angle * angle + 4.0 * wells[i].w * exp(-angle * 1.6)));
			way = wells[i].xyz * cos(seen) + normalize(side + vec3(0.000001)) * sin(seen);
		}
	}
	return way;
}
