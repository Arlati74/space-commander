// Northern lights: curtains that hang in the upper sky and wave.
float fold(float x) {
	return sin(x) * 0.6 + sin(x * 2.3 + 1.7) * 0.3 + sin(x * 5.1 + 0.4) * 0.1;
}

vec3 northern_lights(vec3 w, float time) {
	vec2 at = w.xz / (w.y + 0.22);
	vec3 sum = vec3(0.0);
	for (int n = 0; n < 3; n++) {
		float k = float(n);
		vec2 turned = mat2(vec2(cos(0.5 + k * 0.35), sin(0.5 + k * 0.35)), vec2(-sin(0.5 + k * 0.35), cos(0.5 + k * 0.35))) * at;
		float line = turned.y - (k - 1.0) * 1.25 - 0.55 * fold(turned.x * 0.9 + time * 0.05 + k * 2.0);
		// Sharp at its lower hem, fading upward, with rays along it
		float band = smoothstep(-0.05, 0.03, line) * exp(-max(line, 0.0) * 3.2);
		float rays = 0.65 + 0.35 * sin(turned.x * 17.0 + 3.0 * fold(turned.x * 2.0) + time * 0.4);
		float where = smoothstep(-0.7, 0.5, fold(turned.x * 0.55 + k * 1.3 - time * 0.03));
		vec3 tone = mix(vec3(0.10, 0.95, 0.52), vec3(0.55, 0.25, 0.95), clamp(line * 1.7, 0.0, 1.0));
		sum += tone * band * rays * where;
	}
	return sum * smoothstep(0.03, 0.30, w.y);
}
