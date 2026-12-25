shader_type spatial;
render_mode cull_disabled;
// The megacity in the realistic style. See megacity.gdshader for UV and UV2.
#include "res://shaders/megacity.gdshaderinc"
uniform sampler2D noise : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D stone : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D plate : repeat_enable, filter_linear_mipmap_anisotropic;
varying float sun;

void vertex() {
	VERTEX.z -= INSTANCE_CUSTOM.x * ahead;
	sun = COLOR.a;
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing_up = normalize(mat3(MODEL_MATRIX) * NORMAL).y;
}

void fragment() {
	vec3 paint = pow(COLOR.rgb, vec3(2.2));
	float kind = floor(UV2.y + 0.001);
	float own = floor(fract(UV2.y + 0.001) * 100.0);
	float blur = max(length(vec2(dFdx(UV.x), dFdy(UV.x))), length(vec2(dFdx(UV.y), dFdy(UV.y))));
	float glow = max(UV2.x, 0.0);
	vec3 lamp = vec3(0.0);
	float rough = 0.6;
	float metal = 0.0;
	float hollow = 1.0;
	// The street's light, and the purple of the clouds from above
	vec3 around = street_glow(place) * (1.75 - 0.6 * facing_up) + vec3(0.20, 0.17, 0.42) * (0.75 + 0.45 * facing_up);
	if (kind < 4.5 || kind > 6.5 && kind < 7.5) {
		float grain = texture(stone, UV / 13.0 + own * 0.21).b;
		float dirt = texture(noise, vec2(UV.x / 26.0, UV.y / 210.0) + own * 0.21).r;
		paint *= mix(0.80, 1.12, grain) * (1.0 - 0.35 * smoothstep(0.45, 0.8, dirt) * step(0.5, kind));
		rough = 0.55 + grain * 0.3;
	}
	if (kind > 1.5 && kind < 4.5) {
		float glass;
		facade(UV, kind, own, UV2.x < 0.0 ? -UV2.x : 1e5, blur, paint, lamp, glass, hollow);
		rough = mix(rough, 0.12, glass);
		metal = 0.0;
		// Dark panes mirror the lights across the street
		vec3 up = normalize((INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz);
		vec2 there = vec2(atan(up.x, up.z) * 24.0, up.y * 22.0);
		float speck = step(0.80, roll(floor(there) + own)) * (1.0 - smoothstep(0.0, 0.5, length(fract(there) - 0.5)));
		lamp += (street_glow(vec3(place.x + 200.0, max(place.y + up.y * 120.0, 0.0), place.z)) * 0.30 + vec3(1.0, 0.7, 0.4) * speck * 0.25) * glass * (0.25 + 0.75 * pow(1.0 - abs(dot(NORMAL, VIEW)), 2.0));
	} else if (kind > 4.5 && kind < 5.5) {
		float wet;
		road(UV, floor(own / 10.0), 1.0 - step(4.5, mod(own, 10.0)), blur, paint, lamp, wet);
		wet *= smoothstep(0.35, 0.6, texture(noise, UV / 120.0).r + 0.12);
		float tar = texture(stone, UV / 9.0).b;
		paint *= mix(0.6, 1.2, tar) * (1.0 - 0.4 * wet);
		rough = mix(0.75, 0.10, wet);
		// Signs and windows seen upside down in the wet: columns that lead away from the eye
		vec3 way = normalize(place - CAMERA_POSITION_WORLD);
		vec2 flat_way = normalize(way.xz + 0.0001);
		float turn = atan(flat_way.x, flat_way.y) / 6.2831853;
		float streak = textureLod(noise, vec2(turn * 14.0, 0.013 * floor(length(place.xz - CAMERA_POSITION_WORLD.xz) / 700.0)), 1.0).g;
		float grazing = pow(1.0 - abs(way.y), 4.0);
		lamp += street_glow(vec3(place.x + 120.0, 0.0, place.z + 60.0)) * (0.35 + 0.65 * wet) * (0.09 + grazing * (0.20 + 1.3 * smoothstep(0.45, 0.8, streak)));
	} else if (kind > 5.5 && kind < 6.5) {
		float worn = texture(plate, UV / 24.0 + own * 0.17).b;
		paint *= mix(0.85, 1.1, worn);
		metal = 0.35;
		rough = 0.34 - worn * 0.14;
		vec3 up = normalize((INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz);
		lamp = paint * street_glow(vec3(place.x, max(place.y, 0.0) * 0.4 + max(up.y, 0.0) * 160.0, place.z)) * 1.6;
		lamp += paint * vec3(1.0, 0.85, 0.7) * smoothstep(0.09, 0.0, abs(up.y - 0.08)) * 0.8;
	} else if (kind > 6.5 && kind < 7.5) {
		vec2 edge = abs(fract(UV / 12.0) - 0.5) * 12.0;
		hollow = 1.0 - 0.4 * smoothstep(5.7, 5.9, max(edge.x, edge.y)) * (1.0 - smoothstep(1.0, 3.0, blur));
	} else if (kind > 7.5 && kind < 8.5) {
		lamp = sign_light(UV, pow(COLOR.rgb, vec3(2.2)), own) * 1.7;
		paint = vec3(0.01);
		rough = 0.2;
		glow = 0.0;
	} else if (kind > 8.5) {
		lamp = pow(texture(signs, UV).rgb, vec3(1.15)) * 1.15;
		paint = vec3(0.01);
		rough = 0.3;
		glow = 0.0;
	}
	ALBEDO = paint * hollow * (1.0 - glow) * 0.92;
	METALLIC = metal * (1.0 - glow);
	ROUGHNESS = clamp(rough, 0.08, 0.95);
	SPECULAR = 0.5;
	AO = hollow;
	EMISSION = paint * glow * 2.6 + lamp * 1.25 + paint * around * hollow * (1.0 - glow) * 0.95;
}

void light() {
	float facing = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	vec3 arriving = LIGHT_COLOR * ATTENUATION * sun;
	DIFFUSE_LIGHT += facing * arriving / PI;
	float shine = 1.0 - ROUGHNESS;
	float power = exp2(2.0 + shine * 8.0);
	SPECULAR_LIGHT += pow(clamp(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0, 1.0), power) * (power + 8.0) / 25.0 * shine * 0.30 * facing * arriving / PI;
}
