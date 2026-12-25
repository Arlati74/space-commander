// Shared by both looks of the megacity.
uniform sampler2D signs : filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 neon[12] : source_color; // three colours for each of four quarters
uniform float ahead = 0.0; // seconds since the places of the cars were worked out
varying vec3 place;
varying float facing_up;

float roll(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1130));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x * 57.31);
}

// What the street throws up at the houses: warm and pink light that fades with height. Its
// colours repeat in steps that the world is moved by.
vec3 street_glow(vec3 at) {
	float w = 0.0032725 * 2.0; // TAU / 1920 m
	float a = sin(at.x * w + 1.3) * sin(at.z * w) * 0.5 + 0.5;
	float b = sin(at.z * w * 2.0 + 0.7 + sin(at.x * w)) * 0.5 + 0.5;
	vec3 tone = mix(vec3(1.0, 0.42, 0.13), vec3(1.0, 0.10, 0.36), a);
	tone = mix(tone, vec3(0.05, 0.55, 0.85), b * b * 0.75);
	return tone * (exp(-max(at.y, 0.0) / 42.0) * 0.75 + exp(-max(at.y, 0.0) / 170.0) * 0.17);
}

// A wall of a house: its own paint and depth, and the light it gives. `top` is where the wall ends.
void facade(vec2 uv, float kind, float own, float top, float blur, inout vec3 paint, out vec3 lamp, out float glass, out float hollow) {
	int quarter = int(own / 25.0);
	float kind_own = mod(own, 25.0);
	vec3 accent = neon[quarter * 3 + int(mod(kind_own, 3.0))];
	vec2 bay = kind < 2.5 ? vec2(6.0, 4.0) : kind < 3.5 ? vec2(12.0, 8.0) : vec2(4.0, 4.0);
	vec2 pane = floor(uv / bay);
	vec2 at = fract(uv / bay) * bay;
	float soft = max(blur, 0.06);
	float far = smoothstep(0.7, 2.6, blur);
	float inside;
	hollow = 1.0;
	if (kind < 2.5) {
		// Piers that run all the way up, dark panels between the windows
		float pier = 1.0 - smoothstep(0.9 - soft, 0.9 + soft, min(at.x, bay.x - at.x));
		float wide = step(0.5, fract(uv.x / 24.0 + 0.125)) ;
		paint *= mix(0.55, 1.0 + 0.10 * wide, mix(pier, 0.4, far));
		inside = smoothstep(1.0, 1.0 + soft, at.x) * smoothstep(1.0, 1.0 + soft, bay.x - at.x) * smoothstep(0.9, 0.9 + soft, at.y) * smoothstep(0.5, 0.5 + soft, bay.y - at.y);
		inside *= 1.0 - 0.8 * (1.0 - smoothstep(0.10, 0.10 + soft, abs(at.x - 3.0)));
		hollow = mix(0.75 + 0.25 * pier, 1.0, far);
	} else if (kind < 3.5) {
		// Long bands of glass between bands of smooth plaster with three lines in it
		inside = smoothstep(3.6, 3.6 + soft, at.y) * smoothstep(0.6, 0.6 + soft, bay.y - at.y);
		inside *= 1.0 - 0.7 * (1.0 - smoothstep(0.12, 0.12 + soft, min(at.x, bay.x - at.x)));
		float line = smoothstep(0.30, 0.36, abs(fract(at.y * 1.1) - 0.5)) * step(at.y, 3.2);
		paint *= 1.0 - 0.22 * line * (1.0 - far);
		pane.x = floor(uv.x / 6.0);
	} else {
		inside = smoothstep(0.25, 0.25 + soft, min(at.x, bay.x - at.x)) * smoothstep(0.35, 0.35 + soft, min(at.y, bay.y - at.y));
		paint *= 0.62;
	}
	float floors = roll(vec2(pane.y * 1.7, own + 3.0));
	float lit = step(0.60 - 0.30 * floors, roll(pane + own * 3.7) * (0.55 + 0.45 * roll(floor(pane / vec2(4.0, 3.0)) + own)));
	lit *= smoothstep(1.0, 2.0, top - uv.y);
	float strong = 0.45 + 0.55 * roll(pane + 11.0);
	vec3 warm = mix(vec3(1.0, 0.60, 0.22), vec3(1.0, 0.82, 0.52), roll(pane + 5.0));
	warm = mix(warm, vec3(0.45, 0.80, 1.0), step(0.86, roll(pane * 1.3 + 21.0)));
	// A little of the room behind: brighter at the ceiling, someone's lamp, a blind
	float blind = step(at.y / bay.y, 0.45 + 0.6 * roll(pane + 31.0));
	float room = mix((0.55 + 0.45 * at.y / bay.y) * mix(0.55, 1.0, blind), 0.75, far);
	glass = inside * (1.0 - far);
	lamp = warm * lit * strong * room * mix(inside, kind > 2.5 && kind < 3.5 ? 0.42 : 0.40, far);
	vec3 crowd = vec3(1.0, 0.66, 0.36) * (0.050 + 0.075 * floors) * step(2.0, top - uv.y);
	lamp = mix(lamp, crowd, smoothstep(1.6, 5.0, blur) * 0.8);
	// Panes with nobody home still hold a little of the sky and the street
	lamp += (vec3(0.020, 0.026, 0.065) + accent * 0.012) * glass * (1.0 - lit) * (0.6 + 0.8 * roll(pane + 77.0));
	paint = mix(paint, vec3(0.012, 0.016, 0.03), glass);
	// Shops along the street
	if (uv.y < 15.0 && top > 30.0) {
		vec2 shop = vec2(24.0, 15.0);
		float which = roll(vec2(floor(uv.x / shop.x), own));
		float x = fract(uv.x / shop.x) * shop.x;
		float window = smoothstep(1.2, 1.2 + soft, min(x, shop.x - x)) * smoothstep(1.0, 1.0 + soft, uv.y) * smoothstep(9.4, 9.4 - soft, uv.y);
		vec3 inner = mix(vec3(1.0, 0.70, 0.36), neon[quarter * 3 + int(which * 2.99)], step(0.45, which) * 0.75);
		float things = 0.55 + 0.45 * roll(floor(vec2(uv.x / 1.6, uv.y / 2.3)) + own);
		lamp = inner * window * mix(things, 0.75, smoothstep(0.4, 1.4, blur)) * 1.1;
		float tube = 1.0 - smoothstep(0.45, 0.45 + soft, abs(uv.y - 12.2));
		lamp += neon[quarter * 3 + int(which * 2.99)] * tube * 1.6;
		paint = mix(paint, vec3(0.02, 0.02, 0.03), window);
		glass = 0.0;
	}
	// A tube of light under some of the roofs, with fluting below it
	float down = top - uv.y;
	float band = smoothstep(7.5, 7.0, down);
	paint *= 1.0 + band * 0.45 * step(0.5, fract(uv.x / 1.5)) * (1.0 - smoothstep(0.4, 1.2, blur));
	float edge = 1.0 - smoothstep(0.55, 0.55 + max(blur * 0.8, 0.1), abs(down - 1.0));
	lamp += accent * edge * step(8.0, kind_own) * 1.9;
	// and up the middle of a few
	float rib = 1.0 - smoothstep(0.4, 0.4 + max(blur * 0.7, 0.1), abs(fract(uv.x / 48.0) * 48.0 - 24.0));
	lamp += neon[quarter * 3 + int(mod(kind_own + 1.0, 3.0))] * rib * step(21.0, kind_own) * step(15.0, uv.y) * 1.6;
}

// Asphalt that shines after the rain, with lines of light to drive by. `sort` is 0 for an avenue,
// 1 for a street, 2 where they meet and 3 for pavement; `arrows` is 1 where buses go. `wet` is what it mirrors.
void road(vec2 uv, float sort, float arrows, float blur, inout vec3 paint, out vec3 lamp, out float wet) {
	lamp = vec3(0.0);
	float soft = max(blur, 0.1);
	float side = abs(uv.x);
	float fade = 1.0 - smoothstep(3.0, 14.0, blur);
	if (sort < 0.5) {
		float dash = step(0.45, fract(uv.y / 30.0));
		lamp += vec3(1.0, 0.75, 0.30) * dash * (1.0 - smoothstep(0.7, 0.7 + soft, abs(side - 74.0))) * 0.9 * fade;
		lamp += vec3(0.25, 0.85, 1.0) * (1.0 - smoothstep(0.8, 0.8 + soft, abs(side - 24.0))) * 1.1 * fade;
		lamp += vec3(1.0, 0.25, 0.55) * (1.0 - smoothstep(0.8, 0.8 + soft, abs(side - 122.0))) * 1.2 * fade;
		// Arrows that run the way the buses go
		float run = fract((-uv.y - abs(side - 48.0) * 0.9) / 40.0 + TIME * 0.9);
		lamp += vec3(0.20, 0.65, 0.95) * step(abs(side - 48.0), 9.0) * smoothstep(0.86, 0.9, run) * 0.8 * arrows * (1.0 - smoothstep(1.0, 5.0, blur));
	} else if (sort < 1.5) {
		lamp += vec3(1.0, 0.75, 0.30) * step(0.5, fract(uv.y / 16.0)) * (1.0 - smoothstep(0.5, 0.5 + soft, side)) * 0.9 * fade;
		lamp += vec3(0.25, 0.85, 1.0) * (1.0 - smoothstep(0.6, 0.6 + soft, abs(side - 34.0))) * 0.8 * fade;
	} else if (sort < 2.5) {
		// A sunburst laid into the ground where two avenues meet
		vec2 c = uv - 240.0;
		float r = length(c);
		float ray = abs(fract(atan(c.y, c.x) * 16.0 / 6.2831853) - 0.5) * 2.0;
		float gleam = step(26.0, r) * step(r, 84.0) * smoothstep(0.52, 0.52 + soft * 0.05 + 0.02, ray);
		lamp += mix(vec3(1.0, 0.55, 0.15), vec3(1.0, 0.20, 0.45), smoothstep(26.0, 84.0, r)) * gleam * 0.38 * fade;
		lamp += vec3(0.25, 0.85, 1.0) * (1.0 - smoothstep(0.9, 0.9 + soft, min(abs(r - 20.0), abs(r - 92.0)))) * fade;
	} else if (sort > 2.5) {
		vec2 slab = abs(fract(uv / 6.0) - 0.5) * 6.0;
		paint *= 1.35 - 0.35 * smoothstep(2.9 - soft, 2.9, max(slab.x, slab.y)) * (1.0 - smoothstep(0.6, 2.0, blur));
	}
	float pools = sin(uv.x * 0.071 + sin(uv.y * 0.043) * 2.0) * sin(uv.y * 0.057 + sin(uv.x * 0.031) * 2.4);
	wet = smoothstep(-0.25, 0.45, pools);
}

vec3 sign_light(vec2 uv, vec3 tone, float own) {
	vec4 s = textureLod(signs, uv, 0.0) * 0.0 + texture(signs, uv);
	vec3 second = mix(tone.gbr, vec3(1.0, 0.85, 0.6), 0.35);
	vec3 color = mix(tone, second, s.b);
	// A few of them have a loose contact
	float bad = step(0.90, roll(vec2(own, 7.0))) * step(0.72, roll(vec2(floor(TIME * 13.0), own)));
	return (color * s.g * 0.85 + mix(color, vec3(1.0), 0.65) * s.r * 1.1 + color * 0.05) * (1.0 - bad * 0.75);
}
