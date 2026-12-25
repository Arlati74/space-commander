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

void fragment() {
	vec3 w = pow(abs(normalize(facing)), vec3(4.0));
	w /= w.x + w.y + w.z;
	vec3 at = place / 12.0;
	vec4 s = texture(stone, at.zy) * w.x + texture(stone, at.xz) * w.y + texture(stone, at.xy) * w.z;
	vec4 m = texture(plate, at.zy) * w.x + texture(plate, at.xz) * w.y + texture(plate, at.xy) * w.z;
	vec4 t = mix(m, s, step(0.15, UV.y));
	vec3 paint = pow(COLOR.rgb, vec3(2.2));
	paint = mix(vec3(dot(paint, vec3(0.3, 0.6, 0.1))), paint, 0.72 + 0.28 * UV.x); // weathered
	ALBEDO = paint * (0.45 + t.b * 0.75) * (1.0 - UV.x);
	if (UV.y > 1.5) { // small dark gaps between bunches of leaves
		vec3 near = place / 7.0;
		float bunch = texture(stone, near.zy).b * w.x + texture(stone, near.xz).b * w.y + texture(stone, near.xy).b * w.z;
		ALBEDO = paint * vec3(1.15, 1.0, 0.8) * mix(0.25, 1.7, smoothstep(0.3, 0.75, bunch));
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
