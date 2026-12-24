shader_type spatial;
// A glowing hoop in a dark casing. It is solid, so whatever lies behind can't wash
// it out: the glow stands out from the dark, the casing from anything bright.
// VERTEX is on the hoop's centre line and NORMAL points to the tube's surface.
render_mode unshaded, cull_disabled, fog_disabled;
uniform vec3 tint : source_color = vec3(1.0, 0.5, 0.1);
uniform float size = 1.0; // 0 is gone, 1 is the full thickness
uniform float pulse = 0.0;
uniform bool casing = false;
const vec2 HALF = vec2(1.1, 2.4); // metres across and along the course: a band, so its edge shows too
const float LEAST = 2.4 / 1080.0; // never thinner than this share of the screen, however far
const float CASING = 2.0 / 1080.0;

void vertex() {
	float depth = abs((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z);
	float screen = depth * 2.0 / abs(PROJECTION_MATRIX[1][1]); // metres from top to bottom there
	vec2 thick = max(HALF, vec2(min(screen * LEAST, 6.0)));
	if (casing) {
		thick += clamp(screen * CASING, 0.5, 5.0);
	}
	VERTEX += NORMAL * vec3(thick.xx, thick.y) * size;
}

void fragment() {
	// The casing is only its far side, so that it surrounds the glow and never covers it.
	if (FRONT_FACING == casing) {
		discard;
	}
	float facing = abs(dot(normalize(NORMAL), VIEW));
	vec3 glow = tint * mix(0.75, 1.15, facing) * (1.0 + 0.18 * pulse * sin(TIME * 5.0));
	ALBEDO = casing ? vec3(0.003, 0.005, 0.012) : glow;
}
