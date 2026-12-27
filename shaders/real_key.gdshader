shader_type spatial;
// The keys of a swarm, realistic: worn brass plates over the same flat faces.
uniform float glow = 1.6;
uniform float rim = 0.25;
uniform float tile = 6.0;
uniform float metal = 0.0;
uniform float gloss = 0.0;
uniform sampler2D surface : repeat_enable, filter_linear_mipmap;
varying vec2 spot;
#include "wriggle.gdshaderinc"

void vertex() {
	vec3 a = abs(NORMAL);
	spot = a.x > a.y && a.x > a.z ? VERTEX.zy : a.y > a.z ? VERTEX.xz : VERTEX.xy;
	VERTEX = wriggled(VERTEX, INSTANCE_ID, TIME);
}

void fragment() {
	vec4 s = texture(surface, spot / tile);
	vec3 paint = pow(COLOR.rgb, vec3(2.2));
	float lit = step(COLOR.a, 0.5);
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = paint * mix(0.55 + s.b * 0.8, 1.0, lit) * (1.0 - lit);
	METALLIC = 0.6 * metal * (1.0 - lit);
	ROUGHNESS = clamp(0.62 - s.b * 0.35 - gloss * 0.12, 0.16, 0.9);
	SPECULAR = 0.5;
	EMISSION = paint * lit * glow * 1.5 + paint * (0.05 + edge * rim) * (1.0 - lit);
}
