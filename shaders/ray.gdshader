shader_type spatial;
// A straight line of light between two places, always turned to the eye and never thinner
// than a share of the picture. VERTEX.x is the side, VERTEX.z how far along.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 from;
uniform vec3 to;
uniform vec3 tint : source_color = vec3(1.0);
uniform float width = 1.0; // metres from the middle to the edge
uniform float least = 0.0012; // share of the distance
uniform float strength = 1.0;
uniform float dashes = 0.0; // metres from one to the next, 0 for none
varying float along;

void vertex() {
	vec3 a = (VIEW_MATRIX * vec4(from, 1.0)).xyz;
	vec3 b = (VIEW_MATRIX * vec4(to, 1.0)).xyz;
	vec3 way = b - a;
	// Only the part in front of the eye can be drawn right
	float t0 = 0.0;
	float t1 = 1.0;
	if (a.z > -1.0 && b.z < -1.0) { t0 = (-1.0 - a.z) / way.z; }
	if (b.z > -1.0 && a.z < -1.0) { t1 = (-1.0 - a.z) / way.z; }
	float t = mix(t0, t1, VERTEX.z);
	vec3 p = a + way * t;
	vec3 side = cross(way, p);
	side = length(side) > 0.001 ? normalize(side) : vec3(1.0, 0.0, 0.0);
	p += side * VERTEX.x * max(width, length(p) * least);
	along = t * length(way);
	UV = vec2(VERTEX.x, t);
	POSITION = PROJECTION_MATRIX * vec4(p, 1.0);
}

void fragment() {
	float d = abs(UV.x);
	float light = pow(1.0 - d, 2.0) + smoothstep(0.35, 0.1, d);
	if (dashes > 0.0) {
		light *= 0.35 + 0.65 * step(0.4, fract(along / dashes - TIME * 3.0));
	}
	ALBEDO = mix(tint, vec3(1.0), smoothstep(0.35, 0.0, d) * 0.6) * light * strength;
}
