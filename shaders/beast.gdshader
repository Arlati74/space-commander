shader_type spatial;
// The hide of the Leviathan, flat-shaded. Vertex alpha 0 marks what glows.
#include "spine.gdshaderinc"
uniform float life = 1.0;
uniform float rage = 0.0;
uniform vec3 angry : source_color = vec3(1.0, 0.24, 0.16);
varying float down;

void vertex() {
	down = bent ? VERTEX.z : VERTEX.z + shift;
	if (bent) {
		bend(VERTEX, NORMAL);
	}
}

void fragment() {
	vec3 paint = pow(COLOR.rgb, vec3(2.2));
	float lit = step(COLOR.a, 0.5);
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	float wave = pow(0.5 + 0.5 * sin(down * 0.011 - TIME * mix(1.8, 5.0, rage)), 2.0);
	vec3 light = mix(paint, angry * max(paint.r, max(paint.g, paint.b)), rage) * (0.35 + 1.5 * wave) * life;
	ALBEDO = paint * (1.0 - lit * 0.8);
	ROUGHNESS = 0.6;
	SPECULAR = 0.4;
	EMISSION = light * lit + mix(vec3(0.06, 0.34, 0.38), vec3(0.42, 0.10, 0.08), rage) * edge * 0.9 * (1.0 - lit) * (0.3 + 0.7 * life);
}
