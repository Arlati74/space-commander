// The megacity in the evening sun, in both looks: the realistic one defines FINE. All light is
// worked out here, so no lamp has to go over the picture a second time.
//
// UV is metres along the face. UV2.x is the light it gives off, or for walls minus the height of
// their upper edge; UV2.y what it is made of (0 paint, 1 smooth, 2 to 4 walls with windows,
// 5 ground, 6 metal, 7 roof, 8 sign, 9 poster) plus a share of 1: of walls it tells houses
// apart, 25 numbers for each quarter; of ground it is the sort in tenths, see `ground`; of paint
// and metal it is half or more for what stands in the way of pilots. Vertex alpha is how much
// sun reaches the place, for what is too far off for `shade_map`.
uniform sampler2D signs : filter_linear_mipmap, repeat_disable;
uniform sampler2DArray shade_map : filter_nearest, repeat_disable; // see CityShade
uniform vec3 accents[12] : source_color; // three colours for each of four quarters
uniform vec2 shift; // whole-world metres of the origin, without what repeats
uniform float ahead = 0.0; // seconds since the places of the cars were worked out
#include "res://shaders/city_air.gdshaderinc"
#ifdef FINE
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform sampler2D stone : repeat_enable, filter_linear_mipmap;
#endif
varying vec3 place;
varying vec3 normal;

const vec3 GLASS[4] = {vec3(0.022, 0.205, 0.215), vec3(0.060, 0.190, 0.270), vec3(0.165, 0.125, 0.265), vec3(0.040, 0.235, 0.190)};
const vec3 CREAM = vec3(0.86, 0.73, 0.50);
const vec3 PLUM = vec3(0.050, 0.028, 0.075);

float roll(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1130));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x * 57.31);
}

// 1 between two places, with edges as soft as a pixel is wide.
float strip(float x, float from, float to, float soft) {
	return clamp((x - from) / soft + 0.5, 0.0, 1.0) * clamp((to - x) / soft + 0.5, 0.0, 1.0);
}

// How much sun gets past the houses. Each number in the map is how high their shadow reaches there.
float sun_reaching(vec3 at, vec3 out_, float baked, float away) {
	float far = smoothstep(2050.0, 2350.0, away);
	if (far >= 1.0) {
		return baked;
	}
	vec2 p = at.xz + out_.xz * 6.5 + shift;
	vec2 chunk = floor(p / 480.0);
	vec2 t = (p - chunk * 480.0) / 6.0 + 0.5;
	vec2 base = floor(t);
	vec2 part = t - base;
	chunk = mod(chunk, 12.0);
	int layer = int(chunk.x + chunk.y * 12.0 + 0.5);
	ivec2 i = ivec2(base);
	vec4 high = vec4(texelFetch(shade_map, ivec3(i, layer), 0).r, texelFetch(shade_map, ivec3(i + ivec2(1, 0), layer), 0).r,
		texelFetch(shade_map, ivec3(i + ivec2(0, 1), layer), 0).r, texelFetch(shade_map, ivec3(i + ivec2(1, 1), layer), 0).r);
	vec4 free = clamp((at.y + 2.5 - high) / 3.0, 0.0, 1.0);
	return mix(mix(mix(free.x, free.y, part.x), mix(free.z, free.w, part.x), part.y), baked, far);
}

// A wall of a house. `glass` is how much of it is windows, `tone` the colour of those.
void facade(vec2 uv, float kind, float own, float top, float blur, inout vec3 paint, out float glass, out vec3 tone, out float glint) {
	int quarter = int(own / 25.0);
	float which = mod(own, 25.0);
	float soft = max(blur, 0.05);
	float far = smoothstep(1.2, 4.0, blur);
	tone = GLASS[int(mod(which, 4.0))];
	vec2 pane;
	if (kind < 2.5) {
		// Punched windows between piers
		pane = uv / vec2(8.0, 8.0);
		vec2 at = fract(pane) * 8.0;
		glass = mix(strip(at.x, 2.0, 6.0, soft) * strip(at.y, 1.7, 6.3, soft), 0.29, far);
		float sill = strip(at.x, 1.5, 6.5, soft) * strip(at.y, 1.0, 1.7, soft) * (1.0 - far);
		paint *= 1.0 + 0.16 * sill;
		float pier = strip(fract(uv.x / 32.0) * 32.0, 30.0, 32.0, soft) + strip(fract(uv.x / 32.0) * 32.0, 0.0, 2.0, soft);
		glass *= 1.0 - pier;
		paint *= 1.0 + 0.10 * pier * (1.0 - far);
		tone = mix(tone, PLUM * 2.0, 0.45);
	} else if (kind < 3.5) {
		// Long bands of glass between bands of plaster
		pane = uv / vec2(12.0, 12.0);
		vec2 at = fract(pane) * 12.0;
		glass = strip(at.y, 5.4, 11.4, soft);
		glass = mix(glass * (1.0 - 0.75 * (1.0 - strip(at.x, 0.25, 11.75, soft))), 0.48, far);
		paint *= 1.0 - 0.14 * strip(at.y, 4.4, 5.4, soft) * (1.0 - far);
	} else {
		// Glass from top to bottom, with thin ribs
		pane = uv / vec2(6.0, 12.0);
		vec2 at = fract(pane) * vec2(6.0, 12.0);
		float rib = max(1.0 - strip(at.x, 0.35, 5.65, soft), 1.0 - strip(at.y, 0.6, 11.4, soft));
		glass = 1.0 - mix(rib * 0.55, 0.12, far);
		paint = mix(paint, tone * 3.0, 0.65);
	}
	vec2 cell = floor(pane);
	glint = step(0.93, roll(cell + own)) * (1.0 - far);
	tone *= mix(0.88 + 0.24 * roll(cell + own * 3.7), 1.0, far);
	// A pale ledge along the roof, with a line of colour on some
	float down = top - uv.y;
	float ledge = 1.0 - clamp((down - 3.2) / soft + 0.5, 0.0, 1.0);
	glass *= 1.0 - clamp((5.4 - down) / soft + 0.5, 0.0, 1.0);
	paint = mix(paint, mix(paint, CREAM, 0.6) * 1.12, ledge);
	paint = mix(paint, accents[quarter * 3 + int(mod(which, 3.0))], strip(down, 3.2, 5.4, soft) * step(9.0, which));
	// Shops along the street, under awnings
	if (uv.y < 15.0 && top > 30.0) {
		float shop = floor(uv.x / 24.0);
		float x = fract(uv.x / 24.0) * 24.0;
		float window = strip(x, 1.4, 22.6, soft) * strip(uv.y, 0.8, 9.6, soft);
		float awning = strip(x, 0.6, 23.4, soft) * strip(uv.y, 8.2, 12.2, soft);
		float stripe = mix(step(0.5, fract(uv.x / 4.0)), 0.5, smoothstep(0.8, 2.4, blur));
		paint = mix(paint, mix(accents[quarter * 3 + int(roll(vec2(shop, own)) * 2.99)], CREAM, stripe * 0.85), awning);
		glass = window * (1.0 - awning);
		tone = mix(PLUM, vec3(0.42, 0.20, 0.07), 0.35 + 0.5 * roll(vec2(shop, own + 4.0)));
		glint = 0.0;
	}
}

// Streets, squares and water. Sorts: 0 a boulevard and 1 a street, across which UV.x counts from
// the middle; 2 where they meet, 3 pavement, 4 a river between two roads, 5 a river where it goes
// under a boulevard and 7 under a street, 6 a park. `arrows` is 1 where buses go. Returns how much of it is water.
float ground(vec2 uv, float sort, float arrows, float blur, out vec3 paint) {
	const vec3 ROAD = vec3(0.330, 0.235, 0.225);
	const vec3 LINE = vec3(0.90, 0.80, 0.62);
	const vec3 PAVED = vec3(0.70, 0.52, 0.34);
	const vec3 GRASS = vec3(0.130, 0.270, 0.070);
	float soft = max(blur, 0.1);
	float side = abs(uv.x);
	float fade = 1.0 - smoothstep(2.0, 9.0, blur);
	vec2 tile = abs(fract(uv / 12.0) - 0.5) * 12.0;
	vec3 paved = PAVED * (1.0 - 0.13 * (1.0 - strip(max(tile.x, tile.y), -1.0, 5.7, soft)) * fade);
	float water = 0.0;
	if (sort < 0.5 || sort > 3.5 && sort < 4.5) {
		bool river = sort > 3.5;
		float lane = river ? 93.0 : 39.0;
		paint = mix(paved, ROAD, river ? strip(side, 71.0, 115.0, soft) : strip(side, 13.0, 65.0, soft) + strip(side, 86.0, 120.0, soft));
		float lines = strip(side, lane - 0.6, lane + 0.6, soft) * step(0.45, fract(uv.y / 30.0));
		lines += river ? strip(side, 73.0, 74.2, soft) + strip(side, 111.8, 113.0, soft) : strip(side, 15.0, 16.2, soft) + strip(side, 61.8, 63.0, soft);
		// Arrows that point the way the buses go
		float at = fract((-uv.y - abs(side - lane) * 0.9) / 120.0) * 120.0;
		lines = max(lines, step(abs(side - lane), 11.0) * strip(at, 100.0, 107.0, soft) * arrows);
		paint = mix(paint, LINE, lines * fade);
		if (river) {
			water = strip(side, -1.0, 62.0, soft);
		} else {
			paint = mix(paint, GRASS, strip(side, -1.0, 10.0, soft) + strip(side, 69.0, 82.0, soft));
		}
	} else if (sort < 1.5) {
		paint = mix(paved, ROAD, strip(side, -1.0, 32.0, soft));
		float lines = strip(side, -1.0, 0.6, soft) * step(0.5, fract(uv.y / 16.0)) + strip(side, 28.4, 29.4, soft);
		paint = mix(paint, LINE, lines * fade);
	} else if (sort < 2.5 || sort > 4.5 && sort < 5.5) {
		vec2 c = uv - 240.0;
		float r = length(c);
		paint = ROAD;
		if (sort > 4.5) {
			water = strip(abs(c.x), -1.0, 62.0, soft) * strip(abs(c.y), 116.0, 900.0, soft);
			paint = mix(paint, PAVED * 1.25, max(strip(abs(c.y), 110.0, 116.0, soft) * step(abs(c.x), 66.0), strip(abs(c.x), 62.0, 68.0, soft) * step(110.0, abs(c.y))));
		}
		// A sunburst laid into the ground where two boulevards meet
		if (r < 100.0) {
			float ray = abs(fract(atan(c.y, c.x) * 16.0 / 6.2831853) - 0.5) * 2.0;
			vec3 burst = mix(CREAM, vec3(0.68, 0.17, 0.07), clamp((ray - 0.5) * r / (soft * 8.0) + 0.5, 0.0, 1.0));
			burst = mix(burst, vec3(0.06, 0.32, 0.33), strip(r, -1.0, 24.0, soft));
			paint = mix(paint, mix(burst, CREAM, strip(r, 82.0, 88.0, soft)), strip(r, -1.0, 88.0, soft));
		}
	} else if (sort < 3.5) {
		paint = paved;
	} else if (sort < 6.5) {
		vec2 c = abs(fract(uv / 120.0) - 0.5) * 120.0;
		float path = max(strip(c.x, 55.0, 61.0, soft), strip(c.y, 55.0, 61.0, soft));
		paint = mix(GRASS * (1.0 + 0.16 * step(0.5, fract((uv.x + uv.y) / 24.0)) * fade), PAVED * 1.1, path);
	} else { // UV.y counts from the middle of the street
		float across = abs(uv.y);
		water = strip(side, -1.0, 62.0, soft) * strip(across, 25.0, 900.0, soft);
		paint = mix(paved, ROAD, max(strip(across, -1.0, 19.0, soft), strip(side, 71.0, 115.0, soft)));
		paint = mix(paint, PAVED * 1.25, strip(across, 20.0, 25.0, soft) * step(side, 66.0));
	}
	return water;
}

// What a sign or poster shows in daylight. Red in the picture of a sign is the letters, blue its frame.
vec3 board(vec2 uv, bool poster, vec3 tone) {
	vec3 s = texture(signs, uv).rgb;
	return poster ? s : mix(mix(tone * 0.80, PLUM, s.b * 0.75), vec3(1.0, 0.90, 0.72), smoothstep(0.25, 0.7, s.r));
}

void vertex() {
	VERTEX.z -= INSTANCE_CUSTOM.x * ahead;
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	normal = mat3(MODEL_MATRIX) * NORMAL;
}

void fragment() {
	vec3 paint = pow(COLOR.rgb, vec3(2.2));
	float kind = floor(UV2.y + 0.001);
	float own = floor(fract(UV2.y + 0.001) * 100.0);
	float blur = max(length(vec2(dFdx(UV.x), dFdy(UV.x))), length(vec2(dFdx(UV.y), dFdy(UV.y))));
	vec3 way = place - CAMERA_POSITION_WORLD;
	float away = length(way);
	way /= away;
	vec3 n = normalize(normal);
	float glow = max(UV2.x, 0.0);
	float glass = 0.0; // how much of it mirrors the sky
	float mirror = 0.0;
	float glint = 0.0;
	float thing = 0.0;
	float gloss = 0.0;
	vec3 tone = vec3(0.0);
	if (kind > 1.5 && kind < 4.5) {
		facade(UV, kind, own, UV2.x < 0.0 ? -UV2.x : 1e5, blur, paint, glass, tone, glint);
		glow = 0.0;
	} else if (kind > 4.5 && kind < 5.5) {
		glass = ground(UV, floor(own / 10.0), 1.0 - step(4.5, mod(own, 10.0)), blur, paint);
	} else if (kind > 6.5 && kind < 7.5) {
		vec2 edge = abs(fract(UV / 12.0) - 0.5) * 12.0;
		paint *= 1.0 - 0.12 * (1.0 - strip(max(edge.x, edge.y), -1.0, 5.75, max(blur, 0.05))) * (1.0 - smoothstep(1.0, 3.0, blur));
	} else if (kind > 7.5) {
		paint = board(UV, kind > 8.5, paint);
		glow = 0.25;
	} else {
		thing = step(49.5, own);
		gloss = kind > 5.5 ? 1.0 : 0.25;
	}
	float sunny = sun_reaching(place, n, COLOR.a, away);
	float facing = dot(n, sun);
	bool water = kind > 4.5 && kind < 5.5;
#ifdef FINE
	if (kind < 8.0 && blur < 1.2) {
		// Read by hand, so that nothing is read where nothing would show
		float shown = 1.0 - smoothstep(0.5, 1.2, blur);
		float grain = textureLod(stone, UV / 13.0 + own * 0.21, max(log2(blur * 79.0), 0.0)).b;
		paint *= 1.0 + (grain - 0.5) * (kind > 5.5 && kind < 6.5 ? 0.10 : 0.22) * shown;
	}
	if (kind > 1.5 && kind < 5.5) {
		float dirt = textureLod(noise, vec2(UV.x / 90.0, UV.y / (water ? 90.0 : 420.0)) + own * 0.21, max(log2(blur * 5.6), 1.0)).r;
		paint *= 1.08 - 0.18 * dirt;
	}
	vec3 lit = sun_light * max(facing, 0.0) * sunny * 1.42;
#else
	vec3 lit = sun_light * max(facing, 0.0) * sunny * 1.08;
#endif
	// The sky from above, and what the sunny street throws back from below
	vec3 around = mix(bounce, sky_light, 0.5 + 0.5 * n.y) * (0.80 + 0.20 * smoothstep(0.0, 140.0, place.y));
	around += sun_light * 0.10 * max(-facing, 0.0);
	if (kind > 1.5 && kind < 4.5) {
		lit *= 0.86 + 0.26 * smoothstep(0.0, 320.0, place.y); // the air near the street takes some of it
	}
#ifdef FINE
	around *= 1.16;
#endif
	vec3 color = paint * (lit + around);
	if (glass > 0.0) {
		vec3 seen = n;
		vec3 deep = tone;
		if (water) {
			deep = vec3(0.010, 0.150, 0.165);
			vec2 at = place.xz + shift;
#ifdef FINE
			float calm = 1.0 / (1.0 + blur * 0.6);
			vec2 waves = textureLod(noise, at / 74.0 + TIME * vec2(0.010, 0.017), log2(max(blur * 7.0, 1.0))).rg + textureLod(noise, at.yx / 31.0 - TIME * vec2(0.021, 0.012), log2(max(blur * 16.0, 1.0))).gr - 1.0;
			seen = normalize(vec3(waves.x * 0.20 * calm, 1.0, waves.y * 0.20 * calm));
#else
			float ripple = sin(at.y * 0.21 + sin(at.x * 0.13 + TIME * 0.5) * 1.6 + TIME * 0.8) * sin(at.x * 0.09 - TIME * 0.3 + at.y * 0.05);
			deep = mix(deep, vec3(0.16, 0.47, 0.44), smoothstep(0.70, 0.70 + min(blur * 0.3, 0.5), ripple) * 0.8);
#endif
		}
		vec3 up = reflect(way, seen);
		float rim = 1.0 - abs(dot(way, seen));
		float share = water ? 0.14 + 0.62 * rim * rim * rim : 0.30 + 0.50 * rim * rim * rim;
		// The houses across the street stand in the lower part of the mirror
		vec3 air = mix(bounce * 0.75, evening(up), water ? 0.85 : smoothstep(-0.05, 0.35, up.y));
		vec3 pane = deep * (sun_light * (0.45 + 0.75 * sunny) * 0.75 + sky_light) + air * share;
		pane += sun_light * glint * 0.16 * (0.4 + 0.6 * sunny);
#ifdef FINE
		pane += sun_light * pow(max(dot(up, sun), 0.0), water ? 90.0 : 260.0) * sunny * 2.2;
#endif
		color = mix(color, pane, glass);
	}
	if (gloss > 0.0) {
		vec3 up = reflect(way, n);
		float rim = 1.0 - abs(dot(way, n));
		color += mix(bounce * 0.6, evening(up), smoothstep(-0.2, 0.3, up.y)) * gloss * (0.10 + 0.30 * rim * rim * rim);
		color += sun_light * pow(max(dot(up, sun), 0.0), 24.0) * gloss * sunny * 0.45;
	}
	color = mix(color, paint * 1.18, glow * 0.85);
	// What stands in the way shows through the haze from far off
	ALBEDO = hazy(color, way, away, thing);
}
