// Paint that moves, for the skins won from the best opponents. Vertex alpha tells what
// may move: 0.95 is living paint, 0.3 is living light. Everything else stays as painted.
uniform int living = 0; // which effect, 0 for none: see Skins.LIVING
uniform vec3 living_a : source_color = vec3(0.0);
uniform vec3 living_b : source_color = vec3(0.5);
uniform vec3 living_c : source_color = vec3(1.0);

float chance(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

float cloud(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec2 o = vec2(0.0, 1.0);
	return mix(
		mix(mix(chance(i), chance(i + o.yxx), f.x), mix(chance(i + o.xyx), chance(i + o.yyx), f.x), f.y),
		mix(mix(chance(i + o.xxy), chance(i + o.yxy), f.x), mix(chance(i + o.xyy), chance(i + o.yyy), f.x), f.y), f.z);
}

// How much of a step `edge` a pixel covers, so that edges stay smooth far away.
float crisp(float edge, float x) {
	float w = max(fwidth(x), 1e-4);
	return clamp((x - edge) / w + 0.5, 0.0, 1.0);
}

// `p` and `n` are of the ship, -z ahead. `light` is given off by the paint itself.
void live(vec3 p, vec3 n, float alpha, float slant, inout vec3 paint, inout vec3 light) {
	float is_paint = step(0.92, alpha) * step(alpha, 0.975);
	float is_light = step(0.2, alpha) * step(alpha, 0.4);
	vec2 flat_place = abs(n.y) > 0.45 ? p.xz : p.yz; // across, along
	if (living == 1) {
		// Pulses that race back along the circuits
		float lane = floor(abs(p.x) * 0.55) * 0.31;
		float since = fract(TIME * 0.6 - p.z * 0.075 + lane);
		float pulse = exp(-since * 6.0);
		light += is_light * mix(paint, mix(living_c, vec3(1.0), pow(pulse, 6.0) * 0.7), min(pulse * 1.6, 1.0)) * (0.95 + 1.9 * pulse);
		light += is_paint * living_c * exp(-since * 9.0) * 0.16;
	} else if (living == 2) {
		// Fire in flat tongues, blown back from the nose
		vec3 q = vec3(p.x * 1.25, p.y * 1.25, p.z * 0.42 - TIME * 1.9);
		float heat = cloud(q) * 0.62 + cloud(q * 2.1 + vec3(0.0, 0.0, -TIME * 1.3)) * 0.38;
		vec3 dark = living_a * 0.45;
		float low = crisp(0.40, heat);
		float mid = crisp(0.53, heat);
		float high = crisp(0.64, heat);
		light += is_light * mix(mix(mix(living_a * 1.3, living_b * 0.8, low), living_b * 1.9, mid), living_c * 2.6, high);
		light += is_paint * (living_a * 0.35 * mid + living_b * 0.9 * high + living_c * 1.1 * crisp(0.73, heat));
		paint = mix(paint, dark, is_paint * low * 0.35);
	} else if (living == 3) {
		// Banks of storm cloud, and lightning that crawls over them and never strikes twice alike
		vec3 drift = p * vec3(0.42, 0.75, 0.30) + vec3(0.0, 0.0, -TIME * 0.22);
		float bank = cloud(drift) * 0.62 + cloud(drift * 2.3 + 7.0) * 0.38;
		vec3 storm = mix(living_a * 0.4, living_a * 0.8, crisp(0.42, bank));
		storm = mix(storm, mix(living_a, living_b, 0.12), crisp(0.54, bank));
		storm = mix(storm, mix(living_a, living_b, 0.36), crisp(0.66, bank));
		paint = mix(paint, storm, is_paint);
		vec2 q = abs(n.y) > 0.45 && abs(p.x) > 2.6 ? p.zx : flat_place;
		float halo = 0.0;
		float line = 0.0;
		for (int i = 0; i < 3; i++) {
			float beat = TIME * (1.7 + float(i) * 0.6) + float(i) * 7.3;
			float strike = floor(beat);
			float left = 1.0 - fract(beat);
			vec3 seed = vec3(strike, float(i) * 13.0, sign(p.x) * 5.0 + 9.0);
			float step_at = q.y * 0.95 + chance(seed) * 9.0;
			float cell = floor(step_at);
			float bend = mix(chance(vec3(cell, seed.xy)), chance(vec3(cell + 1.0, seed.xy)), fract(step_at));
			float middle = (chance(seed.yxz + 3.0) - 0.5) * (abs(n.y) > 0.45 ? 6.5 : 9.0) + (bend - 0.5) * 1.9;
			float away = abs(q.x - middle);
			float power = left * left * step(abs(n.y) > 0.45 ? 0.25 : 0.6, chance(seed.zxy + floor(left * 6.0)));
			line += (1.0 - crisp(0.045 + 0.05 * power, away)) * power;
			halo += exp(-away * 3.2) * power;
		}
		vec3 bolt = mix(living_c, vec3(1.0), 0.55);
		light += is_paint * (bolt * line * 3.4 + living_c * halo * 0.42);
		float flash = pow(cloud(vec3(TIME * 7.0, floor(p.z * 0.3), sign(p.x) * 3.0)), 3.0);
		light += is_light * mix(paint, bolt, flash) * (1.0 + 4.2 * flash);
	} else if (living == 4) {
		// A nebula drifting inside the hull, with stars that twinkle
		vec3 q = p * 0.30 + vec3(TIME * 0.035, 0.0, -TIME * 0.075);
		float warp = cloud(q * 1.7 + 9.0);
		float one = cloud(q + warp * 0.9) * 0.68 + cloud(q * 3.1 + 4.0) * 0.32;
		float two = cloud(q * 1.25 + vec3(31.0, 5.0, TIME * 0.05) + warp) * 0.7 + cloud(q * 3.7 + 17.0) * 0.3;
		vec3 gas = mix(living_a * 0.55, living_b, smoothstep(0.42, 0.72, one));
		gas = mix(gas, living_c, smoothstep(0.50, 0.74, two) * 0.85);
		paint = mix(paint, gas * 0.75, is_paint);
		light += is_paint * gas * (0.22 + 0.75 * smoothstep(0.50, 0.78, two) + 0.35 * smoothstep(0.5, 0.75, one));
		for (int i = 0; i < 2; i++) {
			float size = 1.15 + float(i) * 1.35;
			vec2 at = flat_place * size;
			vec3 cell = vec3(floor(at), float(i) * 7.0 + floor(n.y * 1.9));
			vec2 off = abs(fract(at) - 0.3 - 0.4 * vec2(chance(cell), chance(cell + 5.0)));
			float rare = step(0.52, chance(cell + 11.0));
			float twinkle = 0.45 + 0.55 * sin(TIME * (1.5 + 3.0 * chance(cell + 2.0)) + chance(cell) * 40.0);
			float big = 0.05 + 0.11 * chance(cell + 8.0);
			float star = 1.0 - crisp(big, off.x + off.y + 2.5 * min(off.x, off.y));
			light += is_paint * star * rare * mix(vec3(1.0), living_c, 0.25) * (0.35 + 2.2 * max(twinkle, 0.0));
		}
		light += is_light * mix(paint, vec3(1.0), 0.25) * (1.3 + 0.8 * sin(TIME * 2.0 - length(p.xz) * 1.1));
	} else if (living == 5) {
		// Waves of light that roll from the nose over the scales, like deep sea creatures
		float far = length(p - vec3(0.0, 0.0, -13.0));
		float wave = pow(0.5 + 0.5 * sin(far * 0.62 - TIME * 2.6), 5.0);
		float wide = pow(0.5 + 0.5 * sin(far * 0.62 - TIME * 2.6 + 0.35), 2.0);
		float shimmer = 0.75 + 0.5 * cloud(p * 0.9 + TIME * 0.7);
		light += is_light * mix(paint * 0.35, mix(living_c, vec3(1.0), wave * 0.35), wave) * (0.55 + 3.0 * wave) * shimmer;
		light += is_paint * mix(paint * 0.35, living_b, 0.6) * wide * 0.55 * shimmer;
	} else if (living == 6) {
		// Cut crystal: every facet has its own colour, and all of them keep turning
		float size = 1.45;
		vec2 at = vec2(flat_place.x - flat_place.y * 0.577, flat_place.y * 1.155) / size + 40.0;
		vec2 f = fract(at);
		vec3 cell = vec3(floor(at), step(1.0, f.x + f.y) * 3.0 + floor(n.y * 1.9 + 2.0) * 7.0);
		float own = chance(cell);
		float turn = fract(own * 0.45 + slant * 1.1 + TIME * 0.09 + p.z * 0.035 + abs(p.x) * 0.03) * 3.0;
		vec3 hue = turn < 1.0 ? mix(living_a, living_b, turn) : turn < 2.0 ? mix(living_b, living_c, turn - 1.0) : mix(living_c, living_a, turn - 2.0);
		float tilt = 0.55 + 0.75 * chance(cell + 4.0);
		float edge = min(min(f.x, f.y), abs(1.0 - f.x - f.y));
		edge = min(edge, min(1.0 - f.x, 1.0 - f.y));
		float seam = 1.0 - crisp(0.035, edge);
		float sweep = fract(TIME * 0.21 - (p.z + abs(p.x) * 0.7) * 0.022 + own * 0.05);
		float glint = exp(-sweep * 16.0) + 0.7 * pow(max(sin(TIME * 1.3 + own * 60.0), 0.0), 40.0);
		paint = mix(paint, hue * tilt, is_paint);
		light += is_paint * (hue * tilt * 0.38 + mix(hue, vec3(1.0), 0.6) * (seam * 0.30 + glint * 0.95));
		light += is_light * mix(hue, vec3(1.0), 0.25) * (1.5 + 2.0 * glint);
	}
}
