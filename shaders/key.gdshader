shader_type spatial;
// The keys of a swarm, low poly: flat faces of brass that flash as they turn. Vertex alpha 0
// marks what is lit.
uniform float glow = 1.6;
uniform float rim = 0.25;
uniform float metal = 0.0;
uniform float gloss = 0.0;
#include "wriggle.gdshaderinc"

void vertex() {
	VERTEX = wriggled(VERTEX, INSTANCE_ID, TIME);
}

void fragment() {
	vec3 paint = pow(COLOR.rgb, vec3(2.2));
	float lit = step(COLOR.a, 0.5);
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = paint * (1.0 - lit);
	METALLIC = metal * 0.35;
	ROUGHNESS = 0.5 - gloss * 0.12;
	SPECULAR = 0.45;
	EMISSION = paint * lit * glow + paint * (0.06 + edge * rim) * (1.0 - lit);
}
