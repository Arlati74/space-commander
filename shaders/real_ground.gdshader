shader_type spatial;
render_mode cull_disabled;
#include "blast.gdshaderinc"
// Textured land: cliffs from the side, flat ground from above, blended by slope,
// height and the grain of the textures. Vertex alpha is how much sun gets there.
uniform sampler2D rock : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D top : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D bed : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D peak : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform vec3 rock_dark : source_color;
uniform vec3 rock_light : source_color;
uniform vec3 top_dark : source_color;
uniform vec3 top_light : source_color;
uniform vec3 bed_dark : source_color;
uniform vec3 bed_light : source_color;
uniform vec3 peak_dark : source_color;
uniform vec3 peak_light : source_color;
uniform vec3 top_other : source_color; // stains and meadows on the plain
uniform vec3 bed_other : source_color; // and on the canyon bed
uniform vec3 molten : source_color = vec3(0.0); // light from cracks in the canyon bed
uniform float bed_rough = 0.95;
uniform float peak_rough = 0.95;
uniform float layers = 0.5; // how clearly the cliffs show their layers
uniform float moss = 0.0; // how much of the cliffs is overgrown
uniform float depth = 250.0;
uniform float peaks = 800.0;
varying vec3 place;
varying vec3 facing;
varying float sun;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = NORMAL;
	sun = COLOR.a;
}

// Two sizes of the same texture hide the repeats. Sizes must divide 1920 m,
// because the world moves by that much. The slopes of `uv` across the screen are given,
// so that this may be left out where it does not show: reading textures costs the most here.
vec4 twice(sampler2D t, vec2 uv, vec2 dx, vec2 dy, float small, float large, float far) {
	vec4 a = textureGrad(t, uv / small, dx / small, dy / small);
	vec4 b = textureGrad(t, uv / large + 0.31, dx / large, dy / large);
	float k = mix(0.45, 0.8, far);
	return vec4((a.rg - 0.5) * (1.0 - far * 0.6) + (b.rg - 0.5) * 0.7, mix(a.b, b.b, k), mix(a.a, b.a, k));
}

void fragment() {
	vec3 n = normalize(facing);
	float far = smoothstep(150.0, 1400.0, length(VERTEX));
	vec3 dx = dFdx(place);
	vec3 dy = dFdy(place);
	vec4 broad = texture(noise, place.xz / 1920.0);
	vec4 patches = texture(noise, place.xz / 384.0);
	float high = smoothstep(0.30, 0.52, (place.y - depth) / peaks + (broad.g - 0.5) * 0.16 + (patches.r - 0.5) * 0.12);
	// Cliff shows where it is steep, first where the stone sticks out: by 0.13 at most
	float steep = 1.0 - n.y;
	float edge = mix(0.17, 0.36, high) + (patches.g - 0.5) * 0.10;
	bool any_cliff = steep + 0.13 > edge - 0.07;
	bool any_flat = steep - 0.13 < edge + 0.07;

	// Cliffs
	vec4 cliff = vec4(0.5);
	vec3 cliff_lean = vec3(0.0);
	vec3 cliff_paint = vec3(0.0);
	if (any_cliff) {
		vec2 w = pow(abs(n.xz), vec2(4.0)) + 0.0001;
		w /= w.x + w.y;
		w = smoothstep(0.03, 0.97, w); // mostly one side is enough
		w /= w.x + w.y;
		vec4 cx = vec4(0.0);
		vec4 cz = vec4(0.0);
		if (w.x > 0.0) {
			cx = twice(rock, vec2(place.z, -place.y), vec2(dx.z, -dx.y), vec2(dy.z, -dy.y), 30.0, 160.0, far);
		}
		if (w.y > 0.0) {
			cz = twice(rock, vec2(place.x, -place.y), vec2(dx.x, -dx.y), vec2(dy.x, -dy.y), 30.0, 160.0, far);
		}
		cliff = cx * w.x + cz * w.y;
		cliff_lean = vec3(cz.r * w.y, -(cx.g * w.x + cz.g * w.y), cx.r * w.x);
		float level = place.y + (broad.r - 0.5) * 60.0 + (patches.r - 0.5) * 14.0;
		float band = textureLod(noise, vec2(level / 210.0, 0.37), 0.0).b * 0.6 + textureLod(noise, vec2(level / 47.0, 0.71), far * 3.0).r * 0.4;
		cliff_paint = mix(rock_dark, rock_light, clamp(cliff.b * 1.05 + (band - 0.5) * layers * 1.5 + (patches.g - 0.5) * 0.25, 0.0, 1.0));
		if (moss > 0.0) { // it hangs down from ledges, in curtains
			vec2 curtain = vec2(1.0 / 120.0, 1.0 / 640.0);
			float hang = textureGrad(noise, vec2(place.x + place.z, place.y) * curtain, vec2(dx.x + dx.z, dx.y) * curtain, vec2(dy.x + dy.z, dy.y) * curtain).r * 0.5
					+ textureLod(noise, vec2(level / 160.0, 0.53), 0.0).g * 0.25 + patches.b * 0.25;
			vec3 leaves = mix(top_dark * 0.7, top_light * vec3(0.72, 0.95, 0.62), clamp(cliff.b * 0.9 + (patches.r - 0.5) * 0.5, 0.0, 1.0));
			cliff_paint = mix(cliff_paint, leaves, smoothstep(0.60 - moss * 0.25, 0.68 - moss * 0.25, hang + (0.5 - cliff.a) * 0.22) * 0.92);
		}
	}

	// Flat ground: canyon bed, plain and peaks
	vec4 f = vec4(0.0, 0.0, 0.5, 0.5);
	vec3 flat_paint = vec3(0.0);
	float rough = 0.95;
	if (any_flat) {
		vec4 t = vec4(0.0, 0.0, 0.5, 0.5);
		vec4 b = t;
		vec4 p = t;
		if (place.y > 50.0 && high < 1.0) {
			t = twice(top, place.xz, dx.xz, dy.xz, 16.0, 120.0, far);
		}
		float bedded = 1.0 - smoothstep(70.0, 150.0, place.y + (t.a - 0.5) * 40.0);
		if (bedded > 0.0 && high < 1.0) {
			b = twice(bed, place.xz, dx.xz, dy.xz, 16.0, 60.0, far);
			b.rg *= mix(0.35, 0.95, smoothstep(0.3, 0.7, patches.g)); // rippled here, smooth there
		}
		if (high > 0.0) {
			p = twice(peak, place.xz, dx.xz, dy.xz, 24.0, 160.0, far);
		}
		vec4 stain = textureGrad(noise, place.xz / 960.0 + 0.17, dx.xz / 960.0, dy.xz / 960.0);
		vec3 top_paint = mix(top_dark, top_light, clamp(t.b * 0.9 + (broad.r - 0.5) * 0.7 + (patches.r - 0.5) * 0.4, 0.0, 1.0));
		vec3 bed_paint = mix(bed_dark, bed_light, clamp(b.b + (patches.r - 0.5) * 0.3, 0.0, 1.0));
		top_paint = mix(top_paint, top_other * mix(0.35, 1.1, t.b), smoothstep(0.48, 0.66, stain.g + (t.a - 0.5) * 0.25) * 0.6);
		bed_paint = mix(bed_paint, bed_other * mix(0.35, 1.0, b.b), smoothstep(0.45, 0.62, stain.r + (b.a - 0.5) * 0.25) * 0.6);
		vec3 peak_paint = mix(peak_dark, peak_light, clamp(p.b * 1.1, 0.0, 1.0));
		flat_paint = mix(mix(top_paint, bed_paint, bedded), peak_paint, high);
		f = mix(mix(t, b, bedded), p, high);
		rough = mix(mix(0.95, bed_rough, bedded), peak_rough, high);
	}

	float stony = any_flat ? any_cliff ? smoothstep(edge - 0.07, edge + 0.07, steep + (cliff.a - f.a) * 0.13) : 0.0 : 1.0;
	vec3 paint = mix(flat_paint, cliff_paint, stony);
	vec3 lean = mix(vec3(f.r, 0.0, f.g), cliff_lean, stony);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(n + lean * 2.0), 0.0)).xyz);
	float dent = mix(f.a, cliff.a, stony);
	float open = mix(0.45, 1.0, smoothstep(-20.0, depth, place.y)) * mix(1.0, 0.8, steep);
	ALBEDO = paint * mix(0.62, 1.12, dent) * COLOR.rgb; // darker under a roof
	AO = open * mix(0.55, 1.0, smoothstep(0.05, 0.6, dent));
	ROUGHNESS = mix(rough, 0.92, stony);
	SPECULAR = 0.4;
	EMISSION = vec3(0.0);
	if (molten.r > 0.0 && place.y < 62.0 && stony < 1.0) {
		float fresh = smoothstep(0.42, 0.78, broad.r * 0.55 + patches.r * 0.55); // most of the crust has gone cold
		float crack = pow(clamp(1.0 - textureGrad(bed, place.xz / 40.0, dx.xz / 40.0, dy.xz / 40.0).a * 1.9, 0.0, 1.0), 2.0) * mix(0.06, 1.1, fresh)
				+ pow(clamp(1.0 - textureGrad(bed, place.xz / 128.0 + 0.31, dx.xz / 128.0, dy.xz / 128.0).a * 1.7, 0.0, 1.0), 1.6) * mix(0.25, 1.0, fresh);
		EMISSION = molten * crack * (1.0 - smoothstep(38.0, 62.0, place.y)) * (1.0 - stony) * 1.7;
	}
	if (blast.w > 0.0) {
		vec3 embers = vec3(0.0);
		ALBEDO = scorched(ALBEDO, (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, embers);
		EMISSION += embers;
	}
}

void light() {
	float facing_sun = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	vec3 arriving = LIGHT_COLOR * ATTENUATION * sun;
	DIFFUSE_LIGHT += facing_sun * arriving / PI;
	float shine = 1.0 - ROUGHNESS;
	float power = exp2(2.0 + shine * 9.0);
	SPECULAR_LIGHT += pow(clamp(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0, 1.0), power) * (power + 8.0) / 25.0 * shine * 0.10 * facing_sun * arriving / PI;
}
