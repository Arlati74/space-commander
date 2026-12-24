shader_type spatial;
render_mode unshaded, cull_disabled;
// The battle station's plates in the low poly look. UV is metres along the face, UV2.x the
// light it gives off, UV2.y its kind (0 plain, 1 panels, 2 panels and windows) plus a
// share of 1 that tells walls apart. Vertex alpha is how much sun reaches the place.
uniform vec3 sun;
uniform vec3 sun_light : source_color;
uniform vec3 sky_light : source_color;
varying vec3 light;

void vertex() {
	vec3 n = normalize(mat3(MODEL_MATRIX) * NORMAL);
	light = sky_light * 2.5 * (0.72 + 0.28 * n.y) + sun_light * 1.35 * max(dot(n, sun), 0.0) * COLOR.a;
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
	float lamps = 0.0;
	vec3 lamp = vec3(1.0, 0.86, 0.62);
	if (kind > 0.5) {
		// Big plates, some of them split in two
		vec2 size = vec2(24.0, 16.0);
		vec2 cell = floor(UV / size);
		if (roll(cell + own * 3.1) > 0.45) {
			size.x = 12.0;
			cell = floor(UV / size) + 71.0;
		}
		float dice = roll(cell + own * 7.7);
		vec2 in_cell = fract(UV / size) * size;
		vec2 edge = min(in_cell, size - in_cell);
		float seam = 1.0 - smoothstep(0.35, 0.35 + max(blur, 0.05) * 1.5, min(edge.x, edge.y));
		float near = 1.0 - smoothstep(1.6, 5.0, blur);
		paint *= 1.0 + (dice - 0.5) * 0.30 * (1.0 - smoothstep(4.0, 14.0, blur));
		paint *= 1.0 - 0.45 * seam * near;
		// Darker insets
		float inset = step(0.72, dice) * step(2.0, edge.x) * step(2.0, edge.y);
		paint *= 1.0 - 0.28 * inset * (1.0 - smoothstep(1.0, 3.5, blur));
		if (kind > 1.5) {
			// Rows of windows on some plates, and a long lamp on a few
			vec2 grid = vec2(3.0, 5.33);
			vec2 pane = floor(UV / grid);
			vec2 at = fract(UV / grid) * grid;
			float busy = step(0.52, roll(cell * 1.7 + own));
			float lit = step(0.62, roll(pane + own * 5.0)) * busy;
			float shape = step(0.8, at.x) * step(at.x, 2.2) * step(2.0, at.y) * step(at.y, 3.2);
			lamps = lit * mix(shape, 0.10, smoothstep(0.5, 1.6, blur)) * (1.0 - smoothstep(3.0, 8.0, blur));
			lamp = mix(lamp, vec3(0.62, 0.86, 1.0), step(0.7, roll(cell + 9.0)));
			float bar = step(0.93, roll(cell + own * 2.0)) * step(1.5, edge.x) * step(abs(in_cell.y - 8.0), 0.7 + blur * 0.4);
			lamps = max(lamps, bar * (1.0 - smoothstep(6.0, 16.0, blur)));
		}
	}
	vec3 lit_paint = paint * light;
	lit_paint = mix(lit_paint, lamp * 1.25, clamp(lamps, 0.0, 1.0));
	ALBEDO = mix(lit_paint, paint * 1.7 + 0.10, UV2.x);
}
