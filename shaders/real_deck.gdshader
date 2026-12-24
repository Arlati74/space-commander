shader_type spatial;
render_mode cull_disabled;
// The battle station's plates in the realistic style. See deck.gdshader for UV and UV2.
uniform sampler2D plate : repeat_enable, filter_linear_mipmap_anisotropic;
varying float sun;

void vertex() {
	sun = COLOR.a;
}

float roll(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1130));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x * 57.31);
}

void fragment() {
	vec3 paint = pow(COLOR.rgb, vec3(2.2));
	float grey = dot(paint, vec3(0.3, 0.6, 0.1));
	paint = mix(vec3(grey), paint, 0.72);
	float kind = floor(UV2.y + 0.001);
	float own = floor(fract(UV2.y + 0.001) * 100.0);
	float blur = max(length(vec2(dFdx(UV.x), dFdy(UV.x))), length(vec2(dFdx(UV.y), dFdy(UV.y))));
	vec4 wide = texture(plate, UV / 34.0 + own * 0.13);
	vec4 fine = texture(plate, UV / 9.0 + own * 0.37);
	float tone = mix(0.72, 1.22, wide.b * 0.55 + fine.b * 0.45);
	float rough = 0.62 - fine.b * 0.18;
	float hollow = 1.0;
	float lamps = 0.0;
	vec3 lamp = vec3(1.0, 0.80, 0.52);
	if (kind > 0.5) {
		vec2 size = vec2(24.0, 16.0);
		vec2 cell = floor(UV / size);
		if (roll(cell + own * 3.1) > 0.45) {
			size.x = 12.0;
			cell = floor(UV / size) + 71.0;
		}
		float dice = roll(cell + own * 7.7);
		vec2 in_cell = fract(UV / size) * size;
		vec2 edge = min(in_cell, size - in_cell);
		float seam = 1.0 - smoothstep(0.16, 0.16 + max(blur, 0.04) * 1.5, min(edge.x, edge.y));
		float near = 1.0 - smoothstep(1.2, 4.5, blur);
		tone *= 1.0 + (dice - 0.5) * 0.36 * (1.0 - smoothstep(4.0, 14.0, blur));
		hollow *= 1.0 - 0.7 * seam * near;
		rough += (roll(cell + 5.0) - 0.5) * 0.22;
		float inset = step(0.72, dice) * step(1.6, edge.x) * step(1.6, edge.y);
		tone *= 1.0 - 0.30 * inset * (1.0 - smoothstep(1.0, 3.5, blur));
		// Streaks of soot run down from the seams
		tone *= 1.0 - 0.22 * smoothstep(0.45, 0.8, texture(plate, vec2(UV.x / 15.0, UV.y / 160.0) + own * 0.21).b) * step(1.5, kind);
		if (kind > 1.5) {
			vec2 grid = vec2(3.0, 5.33);
			vec2 pane = floor(UV / grid);
			vec2 at = fract(UV / grid) * grid;
			float busy = step(0.52, roll(cell * 1.7 + own));
			float shape = step(0.8, at.x) * step(at.x, 2.2) * step(2.0, at.y) * step(at.y, 3.2);
			float dark = busy * shape * (1.0 - smoothstep(0.5, 1.6, blur));
			tone *= 1.0 - 0.8 * dark;
			rough = mix(rough, 0.12, dark);
			lamps = step(0.62, roll(pane + own * 5.0)) * busy * mix(shape, 0.10, smoothstep(0.5, 1.6, blur)) * (1.0 - smoothstep(3.0, 8.0, blur)) * (0.5 + 0.5 * roll(pane + 3.0));
			lamp = mix(lamp, vec3(0.50, 0.78, 1.0), step(0.7, roll(cell + 9.0)));
			float bar = step(0.93, roll(cell + own * 2.0)) * step(1.5, edge.x) * step(abs(in_cell.y - 8.0), 0.45 + blur * 0.4);
			lamps = max(lamps, bar * (1.0 - smoothstep(6.0, 16.0, blur)));
		}
	}
	float glow = UV2.x;
	ALBEDO = paint * tone * hollow * (1.0 - glow) * 0.95;
	METALLIC = 0.35 * (1.0 - glow);
	ROUGHNESS = clamp(rough, 0.1, 0.9);
	SPECULAR = 0.5;
	AO = hollow * mix(0.55, 1.0, fine.b);
	EMISSION = paint * glow * 2.6 + lamp * lamps * 1.5;
}

void light() {
	float facing = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	vec3 arriving = LIGHT_COLOR * ATTENUATION * sun;
	DIFFUSE_LIGHT += facing * arriving / PI;
	float shine = 1.0 - ROUGHNESS;
	float power = exp2(2.0 + shine * 8.0);
	SPECULAR_LIGHT += pow(clamp(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0, 1.0), power) * (power + 8.0) / 25.0 * shine * 0.22 * facing * arriving / PI;
}
