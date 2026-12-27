shader_type canvas_item;
render_mode unshaded;
// The worn tape over the whole view: vignette, scanlines and grain, and when it tracks badly
// bands of static. It never reads the screen, it only lays thin layers over it.
uniform vec2 extent = vec2(1920.0, 1080.0);
uniform float line = 3.0; // scanline period in real pixels
uniform float grain = 0.05;
uniform float seed = 0.0; // changes with every new picture of grain
uniform vec4 bands[4]; // top, height, strength, seed; all in parts of the view
uniform vec4 streaks[3]; // dropouts: x, y, length, strength
uniform float roll = -1.0; // middle of the rolling bar
uniform float roll_strength = 0.0;
uniform float black = 0.0; // the picture is gone
uniform vec3 strip = vec3(0.0); // a dark strip behind a title: middle, half height, strength

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

// Lays a colour over what is there so far, both with straight alpha.
vec4 over(vec4 under, vec3 color, float alpha) {
	float a = alpha + under.a * (1.0 - alpha);
	return vec4((color * alpha + under.rgb * under.a * (1.0 - alpha)) / max(a, 0.0001), a);
}

void fragment() {
	vec2 at = UV * extent;
	vec2 off = (UV - 0.5) * vec2(1.0, 0.92);
	float dark = 0.4 * smoothstep(0.34, 0.74, length(off));
	dark += 0.055 * step(0.5, fract(FRAGCOORD.y / line));
	vec4 c = vec4(0.004, 0.008, 0.02, dark);
	if (strip.z > 0.0) {
		float near = 1.0 - smoothstep(0.62, 1.0, abs(UV.y - strip.x) / strip.y);
		c = over(c, vec3(0.004, 0.008, 0.02), near * strip.z);
	}
	c = over(c, vec3(0.008, 0.011, 0.02), black);

	float n = hash(floor(FRAGCOORD.xy * 0.75) + seed * 17.0);
	c = over(c, vec3(step(0.5, n)) * vec3(0.86, 0.95, 1.0), abs(n - 0.5) * 2.0 * grain);

	if (roll_strength > 0.0) {
		float d = (UV.y - roll) / 0.075;
		float bar = max(1.0 - abs(d), 0.0);
		float comb = hash(vec2(floor(at.x / 90.0), floor(at.y / 3.0) + seed));
		c = over(c, vec3(0.62, 0.74, 0.8), bar * roll_strength * (0.5 + 0.5 * comb));
	}

	for (int i = 0; i < 4; i++) {
		vec4 b = bands[i];
		if (b.z <= 0.0) {
			continue;
		}
		float row = floor(at.y / 3.0);
		// Every row is torn off at another place, more so near the edges of the band
		float torn = (hash(vec2(row, b.w)) - 0.5) * 0.012;
		float inside = (UV.y - b.x + torn) / b.y;
		if (inside < -0.2 || inside > 1.2) {
			continue;
		}
		float body = step(0.0, inside) * step(inside, 1.0);
		float start = hash(vec2(row, b.w + 3.0)) * 900.0;
		float x = at.x + start;
		float fine = hash(vec2(floor(x / 5.0), row + seed));
		float coarse = hash(vec2(floor(x / 74.0), row + b.w));
		float comet = fract(x / 74.0);
		float snow = pow(fine, 5.0) * 0.8 + step(0.8, coarse) * (1.0 - comet) * 0.75;
		// Some blocks of the picture never came off the tape
		vec2 cell = floor(vec2(x / 58.0, (at.y - b.x * extent.y) / 15.0));
		float block = step(0.86, hash(cell + b.w));
		float along = hash(vec2(floor(at.x / 340.0 + b.w), b.w));
		c = over(c, vec3(0.012, 0.018, 0.035), body * b.z * (0.42 + 0.35 * block));
		c = over(c, vec3(0.80, 0.89, 0.94), body * b.z * clamp(snow, 0.0, 1.0) * mix(0.35, 0.85, along));
		// Colour comes loose at its edges
		float px = 1.0 / (b.y * extent.y);
		float top = 1.0 - smoothstep(0.0, 4.0 * px, abs(inside));
		float low = 1.0 - smoothstep(0.0, 4.0 * px, abs(inside - 1.0));
		c = over(c, vec3(1.0, 0.16, 0.22), top * b.z * 0.6 * step(0.35, coarse));
		c = over(c, vec3(0.1, 0.85, 1.0), low * b.z * 0.55 * step(0.35, coarse));
	}

	for (int i = 0; i < 3; i++) {
		vec4 s = streaks[i];
		if (s.w <= 0.0) {
			continue;
		}
		float y = abs(at.y - s.y * extent.y);
		float x = (UV.x - s.x) / s.z;
		if (y < 1.6 && x > 0.0 && x < 1.0) {
			c = over(c, vec3(0.9, 0.96, 1.0), s.w * (1.0 - x) * (0.55 + 0.45 * hash(vec2(floor(at.x / 9.0), s.y * 999.0))));
		}
	}
	COLOR = vec4(c.rgb, c.a * COLOR.a);
}
