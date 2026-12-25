// The asteroid of the Cretaceous burns the land its blast has run over. Without one, nothing changes.
uniform vec4 blast = vec4(0.0); // where it struck (x, z), how far it has got, and how burnt the land is
uniform float scorch = 0.9; // how much of its own colour what is burnt loses

// Returns the paint with its light, scorched; light given off is added to `embers`.
vec3 scorched(vec3 lit, vec3 at, inout vec3 embers) {
	float behind = blast.z - distance(at.xz, blast.xy);
	if (behind < -240.0) { // the blast is not there yet
		return lit;
	}
	// Whole waves in 1920 m, because the world is moved by that much
	float grain = sin(at.x * 0.0523599 + 2.0 * sin(at.z * 0.0163625)) * sin(at.z * 0.0621774 + 2.0 * sin(at.x * 0.0229074));
	float vein = sin(at.x * 0.0850848 + 2.3 * sin(at.z * 0.0458149) + 1.1 * sin(at.z * 0.1668970)) + sin(at.z * 0.0981748 + 2.1 * sin(at.x * 0.0556324) + at.y * 0.05);
	float left = smoothstep(0.0, 0.45, blast.w * 1.45 - (grain * 0.5 + 0.5) * 0.45); // green comes back in patches
	float gone = smoothstep(-20.0, 160.0, behind + grain * 60.0) * left;
	float ashen = dot(lit, vec3(0.3, 0.55, 0.15));
	vec3 ash = vec3(0.60, 0.50, 0.46) * ashen * (0.55 + 0.25 * grain) + vec3(0.010, 0.007, 0.006);
	float hot = smoothstep(0.16, 0.0, abs(vein)) * smoothstep(-0.25, 0.5, grain) * smoothstep(900.0, 0.0, behind - 150.0) * gone; // cracks that glow
	float front = smoothstep(-160.0, 0.0, behind) * smoothstep(240.0, 0.0, behind) * step(0.9, blast.w);
	embers += vec3(1.0, 0.30, 0.05) * (hot * 0.42 + front * 0.30);
	return mix(lit, ash, gone * scorch);
}
