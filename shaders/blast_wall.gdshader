shader_type spatial;
// The wall of dust and fire that runs out from where the asteroid struck. A flat grid, bent
// here into the part of the ring that is nearest the camera. UV is along it and up.
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
uniform vec2 centre;
uniform float radius = 1000.0;
uniform float facing = 0.0;
uniform float span = 1.0; // radians of the ring that are drawn
uniform float strength = 1.0;
uniform float chunky = 1.0; // flat steps of colour, for the low poly look
varying vec2 at; // metres along and up

float roll(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5);
}

float wave(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(roll(i), roll(i + vec2(1, 0)), f.x), mix(roll(i + vec2(0, 1)), roll(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	float turn = facing + (UV.x - 0.5) * span;
	float along = (turn - facing) * radius;
	float tall = 1150.0 * (0.62 + 0.55 * wave(vec2(along / 420.0, TIME * 0.35)));
	at = vec2(along, UV.y * tall);
	float out_by = sin(UV.y * 3.1) * 130.0 * (0.4 + wave(vec2(along / 260.0, UV.y * 4.0 - TIME * 1.3)));
	VERTEX = vec3(centre.x, UV.y * tall - 120.0, centre.y) + vec3(cos(turn), 0.0, sin(turn)) * (radius + out_by);
}

// Billows that climb. `p` is in metres.
float billows(vec2 p) {
	p.x += (wave(p / 310.0 + vec2(0.0, TIME * 0.25)) - 0.5) * 190.0;
	vec2 q = vec2(p.x / 105.0, p.y / 165.0 - TIME * 0.85);
	return wave(q) * 0.46 + wave(q * 2.2 + 4.0) * 0.27 + wave(q * 4.7 - 3.0) * 0.17 + wave(q * 10.3) * 0.10;
}

void fragment() {
	vec2 p = at;
	if (chunky > 0.5) { // one colour for each triangle, larger ones farther off
		float cell = exp2(floor(log2(max(length(VERTEX), 200.0) / 15.0) + 0.5));
		vec2 grid = p / cell;
		grid.x += grid.y * 0.5;
		vec2 corner = floor(grid);
		vec2 part = grid - corner;
		grid = corner + (part.x + part.y > 1.0 ? vec2(0.67) : vec2(0.33));
		grid.x -= grid.y * 0.5;
		p = grid * cell;
	}
	float smoke = smoothstep(0.22, 0.78, billows(p));
	float up = clamp(p.y / 950.0, 0.0, 1.0);
	float lit = clamp(smoke - 0.35 + (smoke - smoothstep(0.22, 0.78, billows(p + vec2(12.0, 30.0)))) * 1.6 + up * 0.3, 0.0, 1.0);
	vec3 dust = mix(vec3(0.105, 0.058, 0.036), vec3(0.50, 0.30, 0.18), lit);
	float fire = clamp((1.0 - up * 3.2) * 0.85 + (0.45 - smoke) * 1.5, 0.0, 1.0) * smoothstep(0.75, 0.1, up); // it glows from between the billows
	ALBEDO = mix(dust, mix(vec3(0.62, 0.10, 0.015), vec3(1.0, 0.46, 0.12), fire), smoothstep(0.30, 1.0, fire) * 0.85);
	ALPHA = strength * smoothstep(1.0, 0.62, UV.y + (smoke - 0.5) * 0.6) * smoothstep(0.0, 0.12, UV.x) * smoothstep(1.0, 0.88, UV.x);
}
