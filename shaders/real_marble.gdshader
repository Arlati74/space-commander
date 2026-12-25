shader_type spatial;
render_mode cull_back;
// The drowned city in the realistic style. See marble.gdshader for UV and UV2.
uniform sampler2D noise : repeat_enable, filter_linear_mipmap; // too soft to need more
uniform sampler2D stone : repeat_enable, filter_linear_mipmap_anisotropic;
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

const vec4 NOISE = vec4(0.494, 0.488, 0.670, 0.497);
const vec4 STONE = vec4(0.500, 0.500, 0.461, 0.450);
const vec4 PLATE = vec4(0.500, 0.500, 0.473, 0.812);

// Reading textures costs the most here, so none is read where it would come out as its mean.
vec4 some(sampler2D t, vec2 uv, vec2 dx, vec2 dy, bool shows, vec4 mean) {
	return shows ? textureGrad(t, uv, dx, dy) : mean;
}

vec4 cloud(vec2 uv, vec2 dx, vec2 dy, bool shows) {
	return shows ? textureGrad(noise, uv, dx, dy) : NOISE;
}

void fragment() {
	vec3 paint = pow(COLOR.rgb, vec3(2.2));
	float kind = floor(UV2.y + 0.001);
	float own = floor(fract(UV2.y + 0.001) * 100.0);
	vec2 dx = dFdx(UV);
	vec2 dy = dFdy(UV);
	float blur = max(length(vec2(dx.x, dy.x)), length(vec2(dx.y, dy.y)));
	bool stony = kind < 2.5;
	vec4 fine = cloud(UV / 21.0 + own * 0.37, dx / 21.0, dy / 21.0, blur < 8.0 && (stony || kind > 4.5));
	float rough = 0.42;
	float metal = 0.0;
	float hollow = 1.0;
	vec3 lamp = vec3(0.0);
	if (stony) {
		vec4 wide = cloud(UV / 90.0 + own * 0.13, dx / 90.0, dy / 90.0, blur < 40.0);
		// Veins in the marble, and dirt washed down it
		float vein = 1.0 - smoothstep(0.0, 0.05, abs(wide.r * 0.6 + fine.g * 0.4 - 0.5));
		float grain = some(stone, UV / 13.0 + own * 0.21, dx / 13.0, dy / 13.0, blur < 5.0, STONE).b;
		paint *= mix(0.93, 1.06, wide.g * 0.5 + grain * 0.5);
		paint = mix(paint, paint * vec3(0.55, 0.60, 0.66), vein * 0.22 * step(0.5, kind) * (1.0 - smoothstep(0.6, 3.0, blur)));
		rough = 0.36 + grain * 0.3;
	}
	if (kind > 0.5 && kind < 2.5) {
		vec2 size = vec2(24.0, 11.6);
		float row = floor(UV.y / size.y);
		vec2 at = vec2(UV.x + mod(row, 2.0) * 12.0, UV.y);
		vec2 cell = floor(at / size);
		vec2 in_cell = fract(at / size) * size;
		vec2 edge = min(in_cell, size - in_cell);
		paint *= 1.0 + (roll(cell + own) - 0.5) * 0.09 * (1.0 - smoothstep(3.0, 9.0, blur));
		hollow *= 1.0 - 0.26 * (1.0 - smoothstep(0.10, 0.10 + max(blur, 0.04) * 1.5, min(edge.x, edge.y))) * (1.0 - smoothstep(0.8, 3.0, blur));
		if (kind > 1.5) {
			paint *= 1.0 - 0.10 * smoothstep(0.45, 0.8, cloud(vec2(UV.x / 26.0, UV.y / 260.0) + own * 0.21, dx / vec2(26.0, 260.0), dy / vec2(26.0, 260.0), blur < 10.0).r);
			vec2 bay = vec2(24.0, 58.0);
			vec2 which = floor(UV / bay);
			vec2 p = fract(UV / bay) * bay - vec2(12.0, 14.0);
			float dice = roll(which + own * 3.0);
			float half_wide = 5.5;
			float tall = 20.0;
			float inside = p.y < tall ? half_wide - abs(p.x) : half_wide - length(p - vec2(0.0, tall));
			inside = min(inside, p.y);
			float soft = max(blur, 0.05);
			float shown = step(0.30, dice) * (1.0 - smoothstep(4.0, 12.0, blur));
			float hole = smoothstep(-soft, soft, inside) * shown;
			float frame = smoothstep(-1.6 - soft, -1.6 + soft, inside) * shown - hole;
			paint = mix(paint, vec3(0.72, 0.43, 0.12), frame);
			metal = frame * 0.4;
			hollow *= 1.0 - 0.4 * shown * smoothstep(-3.6, -1.8, inside) * (1.0 - frame) * (1.0 - hole);
			float deep = smoothstep(0.0, 5.0, inside);
			vec3 behind = dice > 0.72 ? vec3(1.0, 0.62, 0.24) : dice > 0.60 ? vec3(0.12, 0.62, 0.85) : vec3(0.0);
			lamp = behind * hole * (0.35 + 0.65 * deep) * 1.3;
			paint = mix(paint, vec3(0.03, 0.05, 0.07), hole);
			float band = fract(UV.y / 58.0) * 58.0;
			float line = smoothstep(47.0 - soft, 47.0 + soft, band) * (1.0 - smoothstep(52.0 - soft, 52.0 + soft, band));
			float key = step(0.5, fract(UV.x / 8.0 + step(49.5, band) * 0.25)) * step(48.2, band) * step(band, 50.8) * (1.0 - smoothstep(1.0, 3.0, blur));
			paint = mix(paint, mix(vec3(0.03, 0.12, 0.30), vec3(0.72, 0.43, 0.12), key), line * 0.9);
			metal = max(metal, line * key * 0.4);
		}
	} else if (kind > 2.5 && kind < 3.5) {
		float worn = some(plate, UV / 24.0 + own * 0.17, dx / 24.0, dy / 24.0, blur < 9.0, PLATE).b;
		paint *= mix(0.85, 1.12, worn);
		metal = 0.42;
		lamp = paint * 0.10;
		rough = 0.40 - worn * 0.16;
	} else if (kind > 3.5 && kind < 4.5) {
		float run = texture(noise, vec2(UV.x / 40.0, UV.y / 120.0 - TIME * 0.35) + own * 0.1).r;
		float drops = texture(noise, vec2(UV.x / 14.0, UV.y / 50.0 - TIME * 0.8)).g;
		paint = mix(paint, vec3(0.80, 0.94, 0.92), smoothstep(0.55, 0.8, run * 0.6 + drops * 0.4));
		rough = 0.12;
	} else if (kind > 4.5) {
		float bunch = some(stone, UV / 6.0 + own * 0.3, dx / 6.0, dy / 6.0, blur < 2.5, STONE).b * 0.6 + fine.g * 0.4;
		paint *= mix(0.30, 1.35, smoothstep(0.3, 0.75, bunch));
		rough = 0.9;
	}
	float glow = UV2.x;
	ALBEDO = paint * hollow * (1.0 - glow) * 0.92;
	METALLIC = metal * (1.0 - glow);
	ROUGHNESS = clamp(rough, 0.08, 0.95);
	SPECULAR = 0.5;
	AO = hollow * mix(0.85, 1.0, fine.b);
	EMISSION = paint * glow * 2.4 + lamp;
}

void light() {
	float facing = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	vec3 arriving = LIGHT_COLOR * ATTENUATION * sun;
	DIFFUSE_LIGHT += facing * arriving / PI;
	float shine = 1.0 - ROUGHNESS;
	float power = exp2(2.0 + shine * 8.0);
	SPECULAR_LIGHT += pow(clamp(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0, 1.0), power) * (power + 8.0) / 25.0 * shine * 0.30 * facing * arriving / PI;
}
