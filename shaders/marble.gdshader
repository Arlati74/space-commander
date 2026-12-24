shader_type spatial;
render_mode unshaded, cull_disabled;
// The drowned city in the low poly look. UV is metres along the face, UV2.x the light it
// gives off, UV2.y what it is made of (0 paint, 1 marble blocks, 2 marble with arches, 3 metal,
// 4 water, 5 leaves) plus a share of 1 that tells walls apart. Vertex alpha is how much sun
// reaches the place.
uniform vec3 sun;
uniform vec3 sun_light : source_color;
uniform vec3 sky_light : source_color;
uniform vec3 horizon : source_color;
uniform vec3 zenith : source_color;
varying vec3 light;
varying vec3 facing;
varying vec3 place;
varying float lit;

void vertex() {
	facing = normalize(mat3(MODEL_MATRIX) * NORMAL);
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	lit = COLOR.a;
	light = sky_light * 1.75 * (0.74 + 0.26 * facing.y) + sun_light * 0.78 * max(dot(facing, sun), 0.0) * COLOR.a;
}

float roll(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1130));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x * 57.31);
}

void fragment() {
	vec3 paint = pow(COLOR.rgb, vec3(2.2));
	float kind = floor(UV2.y + 0.001);
	float own = floor(fract(UV2.y + 0.001) * 100.0);
	float blur = max(length(vec2(dFdx(UV.x), dFdy(UV.x))), length(vec2(dFdx(UV.y), dFdy(UV.y))));
	vec3 extra = vec3(0.0);
	vec3 shade = light;
	if (kind > 0.5 && kind < 2.5) {
		// Courses of blocks
		vec2 size = vec2(24.0, 11.6);
		float row = floor(UV.y / size.y);
		vec2 at = vec2(UV.x + mod(row, 2.0) * 12.0, UV.y);
		vec2 cell = floor(at / size);
		vec2 in_cell = fract(at / size) * size;
		vec2 edge = min(in_cell, size - in_cell);
		float near = 1.0 - smoothstep(1.2, 4.0, blur);
		paint *= 1.0 + (roll(cell + own) - 0.5) * 0.09 * (1.0 - smoothstep(3.0, 9.0, blur));
		paint *= 1.0 - 0.11 * (1.0 - smoothstep(0.25, 0.25 + max(blur, 0.05) * 1.5, min(edge.x, edge.y))) * near;
		if (kind > 1.5) {
			// Two rows of arches, some with light behind them
			vec2 bay = vec2(24.0, 58.0);
			vec2 which = floor(UV / bay);
			vec2 p = fract(UV / bay) * bay - vec2(12.0, 14.0);
			float dice = roll(which + own * 3.0);
			float half_wide = 5.5;
			float tall = 20.0;
			float inside = p.y < tall ? half_wide - abs(p.x) : half_wide - length(p - vec2(0.0, tall));
			inside = min(inside, p.y);
			float soft = max(blur, 0.1);
			float shown = step(0.30, dice) * (1.0 - smoothstep(4.0, 12.0, blur));
			float hole = smoothstep(-soft, soft, inside) * shown;
			float frame = smoothstep(-1.8 - soft, -1.8 + soft, inside) * shown - hole;
			paint = mix(paint, vec3(0.80, 0.50, 0.14), frame * 0.75);
			vec3 behind = dice > 0.72 ? vec3(1.0, 0.72, 0.34) * 1.05 : dice > 0.60 ? vec3(0.25, 0.80, 0.95) : vec3(0.10, 0.20, 0.30);
			shade = mix(shade, vec3(1.0), hole);
			paint = mix(paint, behind * (0.75 + 0.25 * smoothstep(0.0, 24.0, p.y)), hole);
			// A painted band
			float band = fract(UV.y / 58.0) * 58.0;
			float line = smoothstep(47.0 - soft, 47.0 + soft, band) * (1.0 - smoothstep(52.0 - soft, 52.0 + soft, band));
			float key = step(0.5, fract(UV.x / 8.0)) * (1.0 - smoothstep(1.0, 3.0, blur));
			paint = mix(paint, mix(vec3(0.05, 0.20, 0.42), vec3(0.75, 0.46, 0.12), key * step(48.2, band) * step(band, 50.8)), line * 0.8);
		}
	} else if (kind > 2.5 && kind < 3.5) {
		vec3 up = reflect(normalize(place - CAMERA_POSITION_WORLD), normalize(facing));
		vec3 sky = mix(horizon, zenith, clamp(up.y * 1.3, 0.0, 1.0));
		extra = paint * sky * 0.55 + paint * sun_light * lit * smoothstep(0.80, 1.0, dot(up, sun)) * 1.6;
		paint *= 0.88;
	} else if (kind > 3.5 && kind < 4.5) {
		float bend = sin(UV.x * 0.07 + own) * 2.5 + sin(UV.x * 0.19) * 1.2;
		float run = fract((UV.y + bend) / 15.0 - TIME * 0.6);
		float line = smoothstep(0.70, 0.80, run) * (1.0 - smoothstep(0.86, 0.94, run)) * smoothstep(-0.5, 0.3, sin(UV.x * 0.11 + floor((UV.y + bend) / 15.0 - TIME * 0.6) * 2.4));
		paint = mix(paint, vec3(0.80, 1.0, 0.95), line * 0.55);
		extra = paint * 0.12;
	} else if (kind > 4.5) {
		paint *= 0.86 + 0.28 * roll(floor(UV / 4.0) + own);
	}
	ALBEDO = mix(paint * shade + extra, paint * 1.75 + 0.12, UV2.x);
}
