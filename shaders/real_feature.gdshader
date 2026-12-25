shader_type spatial;
render_mode cull_disabled;
#include "blast.gdshaderinc"
// Painted things on the land in the realistic style. UV.x is the light they give
// off, UV.y how rough they are: 1 for stone, 0 for metal, 2 for leaves.
uniform sampler2D stone : repeat_enable, filter_linear_mipmap;
uniform sampler2D plate : repeat_enable, filter_linear_mipmap;
varying vec3 place;
varying vec3 facing;
varying float sun;

void vertex() {
	place = VERTEX;
	facing = NORMAL;
	sun = COLOR.a;
}

// One texture from three sides, `w` telling how much each counts. Sides that hardly count are not read.
vec4 around(sampler2D t, vec3 at, vec3 dx, vec3 dy, vec3 w) {
	vec4 sum = vec4(0.0);
	if (w.x > 0.0) {
		sum += textureGrad(t, at.zy, dx.zy, dy.zy) * w.x;
	}
	if (w.y > 0.0) {
		sum += textureGrad(t, at.xz, dx.xz, dy.xz) * w.y;
	}
	if (w.z > 0.0) {
		sum += textureGrad(t, at.xy, dx.xy, dy.xy) * w.z;
	}
	return sum;
}

void fragment() {
	vec3 w = pow(abs(normalize(facing)), vec3(4.0));
	w = max(w / (w.x + w.y + w.z) - 0.04, 0.0);
	w /= w.x + w.y + w.z;
	vec3 dx = dFdx(place);
	vec3 dy = dFdy(place);
	vec3 paint = pow(COLOR.rgb, vec3(2.2));
	paint = mix(vec3(dot(paint, vec3(0.3, 0.6, 0.1))), paint, 0.72 + 0.28 * UV.x); // weathered
	if (UV.y > 1.5) { // small dark gaps between bunches of leaves
		float bunch = around(stone, place / 7.0, dx / 7.0, dy / 7.0, w).b;
		ALBEDO = paint * vec3(1.15, 1.0, 0.8) * mix(0.25, 1.7, smoothstep(0.3, 0.75, bunch));
	} else {
		float grain = UV.y < 0.15 ? around(plate, place / 12.0, dx / 12.0, dy / 12.0, w).b : around(stone, place / 12.0, dx / 12.0, dy / 12.0, w).b;
		ALBEDO = paint * (0.45 + grain * 0.75) * (1.0 - UV.x);
	}
	ROUGHNESS = mix(0.55, 0.95, min(UV.y, 1.0));
	SPECULAR = 0.4;
	EMISSION = paint * UV.x * 2.2;
	if (blast.w > 0.0) {
		vec3 embers = vec3(0.0);
		ALBEDO = scorched(ALBEDO, (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, embers);
		EMISSION += embers;
	}
}

void light() {
	DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION * LIGHT_COLOR * sun / PI;
}
