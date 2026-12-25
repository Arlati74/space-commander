shader_type spatial;
// Flat-shaded, vertex-painted surfaces. Vertex alpha 0 marks a self-lit part.
uniform float glow = 1.6;
uniform float rim = 0.35;
uniform float metal = 0.0;
uniform float gloss = 0.0;
uniform float sheen = 0.0; // paint that turns to another colour when seen at an angle
uniform vec3 sheen_color : source_color = vec3(1.0);
uniform vec3 tint : source_color = vec3(1.0);
varying vec3 place;
varying vec3 facing;
#include "living_paint.gdshaderinc"

void vertex() {
	place = VERTEX;
	facing = NORMAL;
}

void fragment() {
	vec3 paint = pow(COLOR.rgb, vec3(2.2));
	float lit = step(COLOR.a, 0.5);
	float slant = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float edge = pow(slant, 3.0);
	vec3 light = paint * lit * glow;
	if (living > 0) {
		light *= 1.0 - step(0.2, COLOR.a);
		live(place, facing, COLOR.a, slant, paint, light);
	}
	ALBEDO = mix(paint, sheen_color, sheen * slant * slant * 0.45) * tint * (1.0 - lit);
	METALLIC = max(metal, 0.0) * 0.35;
	ROUGHNESS = 0.55 - min(gloss, 0.0) * 0.3; // glossy faces this flat would turn white all at once
	SPECULAR = 0.45 - max(gloss, 0.0) * 0.2;
	EMISSION = light + vec3(0.10, 0.22, 0.42) * edge * rim * (1.0 - lit);
}
