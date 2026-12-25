shader_type spatial;
// The hide of the Leviathan with cracked, leathery skin. Vertex alpha 0 marks what glows.
#include "spine.gdshaderinc"
uniform float life = 1.0;
uniform float rage = 0.0;
uniform vec3 angry : source_color = vec3(1.0, 0.24, 0.16);
uniform sampler2D surface : repeat_enable, filter_linear_mipmap_anisotropic;
varying float down;
varying vec3 place;
varying vec3 facing;
varying vec3 side_way;
varying vec3 long_way;

void vertex() {
	down = bent ? VERTEX.z : VERTEX.z + shift;
	place = VERTEX;
	facing = NORMAL;
	vec3 along = vec3(0.0, 0.0, 1.0);
	vec3 across = cross(along, NORMAL);
	across = length(across) > 0.1 ? normalize(across) : vec3(1.0, 0.0, 0.0);
	if (bent) {
		vec3 at = VERTEX;
		vec3 other = VERTEX;
		bend(other, across);
		other = at;
		bend(other, along);
		bend(VERTEX, NORMAL);
	}
	side_way = (VIEW_MATRIX * MODEL_MATRIX * vec4(across, 0.0)).xyz;
	long_way = (VIEW_MATRIX * MODEL_MATRIX * vec4(along, 0.0)).xyz;
}

void fragment() {
	vec3 a = abs(facing);
	vec2 uv = a.z > a.x && a.z > a.y ? place.xy : vec2(atan(place.y, place.x) / 6.28318 * 14.0 * 42.0, place.z);
	if (!bent) {
		uv = a.x > a.y && a.x > a.z ? place.zy : a.y > a.z ? place.xz : place.xy;
	}
	vec2 wide = dFdx(uv);
	vec2 tall = dFdy(uv);
	if (abs(wide.x) + abs(tall.x) > 200.0) { wide.x = 0.0; tall.x = 0.0; } // where the angle starts again
	vec3 s = textureGrad(surface, uv / 42.0, wide / 42.0, tall / 42.0).rgb;
	vec3 fine = textureGrad(surface, uv / 11.0, wide / 11.0, tall / 11.0).rgb;
	float lit = step(COLOR.a, 0.5);
	vec2 lean = ((s.rg * 2.0 - 1.0) * 1.1 + (fine.rg * 2.0 - 1.0) * 0.6) * (1.0 - lit);
	NORMAL = normalize(NORMAL + normalize(side_way) * lean.x + normalize(long_way) * lean.y);
	vec3 paint = pow(COLOR.rgb, vec3(2.2));
	float tone = 0.35 + s.b * 0.75 + fine.b * 0.45;
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	float wave = pow(0.5 + 0.5 * sin(down * 0.011 - TIME * mix(1.8, 5.0, rage)), 2.0);
	vec3 light = mix(paint, angry * max(paint.r, max(paint.g, paint.b)), rage) * (0.5 + 2.4 * wave) * life;
	ALBEDO = paint * tone * (1.0 - lit * 0.8);
	METALLIC = 0.05;
	ROUGHNESS = clamp(0.72 - s.b * 0.35, 0.25, 0.9);
	SPECULAR = 0.55;
	EMISSION = light * lit + mix(vec3(0.05, 0.26, 0.30), vec3(0.34, 0.08, 0.06), rage) * edge * 0.8 * (1.0 - lit) * (0.3 + 0.7 * life);
}
