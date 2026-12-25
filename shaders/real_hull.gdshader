shader_type spatial;
// Painted metal plates over the same flat faces. Vertex alpha 0 marks a self-lit part.
uniform float glow = 1.6;
uniform float rim = 0.35;
uniform float tile = 6.0;
uniform bool marked_glass = false; // glass has vertex alpha 0.8, so paint can be any blue
uniform float metal = 0.0;
uniform float gloss = 0.0;
uniform float sheen = 0.0; // paint that turns to another colour when seen at an angle
uniform vec3 sheen_color : source_color = vec3(1.0);
uniform vec3 tint : source_color = vec3(1.0);
uniform sampler2D surface : repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 place;
varying vec3 facing;
#include "living_paint.gdshaderinc"

void vertex() {
	place = VERTEX;
	facing = NORMAL;
}

void fragment() {
	// Faces are flat, so each one can simply take the side it faces most.
	vec3 n = normalize(facing);
	vec3 a = abs(n);
	vec2 uv = place.xz;
	vec3 across = vec3(1.0, 0.0, 0.0);
	vec3 along = vec3(0.0, 0.0, 1.0);
	if (a.x > a.y && a.x > a.z) {
		uv = place.zy;
		across = vec3(0.0, 0.0, 1.0);
		along = vec3(0.0, 1.0, 0.0);
	} else if (a.z > a.y) {
		uv = place.xy;
		along = vec3(0.0, 1.0, 0.0);
	}
	vec4 s = texture(surface, uv / tile);
	vec3 paint = pow(COLOR.rgb, vec3(2.2)) * tint;
	float lit = step(COLOR.a, 0.5);
	float glass = marked_glass ? step(0.6, COLOR.a) * step(COLOR.a, 0.9) : step(COLOR.r * 3.0, COLOR.b) * step(COLOR.b, 0.6) * (1.0 - lit);
	float bump = (1.0 - glass) * (1.0 - lit);
	vec2 lean = (s.rg * 2.0 - 1.0) * bump;
	vec3 turned = normalize(n + across * lean.x + along * lean.y);
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(turned, 0.0)).xyz);
	float tone = mix(1.0, 0.30 + s.b * 1.35, bump);
	float slant = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	paint = mix(paint, sheen_color, sheen * slant * slant * 0.5 * bump);
	vec3 light = paint * lit * glow * 1.5;
	if (living > 0) {
		light *= 1.0 - step(0.2, COLOR.a);
		live(place, n, COLOR.a, slant, paint, light);
	}
	ALBEDO = paint * tone * 0.62 * (1.0 - lit);
	METALLIC = mix(clamp(0.42 + metal * 0.4, 0.0, 1.0), 0.9, glass) * (1.0 - lit);
	ROUGHNESS = mix(clamp(0.78 - s.b * 0.62 - gloss * 0.2, 0.16, 0.9), 0.06, glass);
	SPECULAR = 0.5;
	AO = mix(1.0, smoothstep(0.05, 0.45, s.b), bump);
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	EMISSION = light + vec3(0.10, 0.18, 0.30) * edge * min(rim, 0.5) * (1.0 - lit) * 0.5;
}
