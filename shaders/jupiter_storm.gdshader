shader_type spatial;
render_mode unshaded, fog_disabled, depth_draw_never, cull_disabled;
// The storms on the low poly Jupiter: stacked discs of facets, each turning at its own speed.
#include "backdrop.gdshaderinc"
#include "jupiter.gdshaderinc"
uniform float radius;
varying flat vec3 paint;

void vertex() {
	// UV: angle and distance from the storm's middle; UV2: that middle; CUSTOM0: its size, speed and heat; alpha: how much it glows
	float turned = UV.x + clock * CUSTOM0.z;
	vec2 at = UV2 + vec2(cos(turned), sin(turned)) * UV.y * CUSTOM0.xy;
	vec3 out_there = vec3(sin(at.x) * cos(at.y), sin(at.y), cos(at.x) * cos(at.y));
	float light = dot(out_there, sun);
	float heat = CUSTOM0.w * anger;
	paint = pow(COLOR.rgb, vec3(2.2)) * smoothstep(-0.12, 0.75, light) * sun_light * 1.12 * mix(0.35, 1.0, moon_shadow(at)) + vec3(0.012, 0.010, 0.022);
	paint = mix(paint * (1.0 - anger * 0.25), mix(vec3(0.42, 0.012, 0.004), vec3(1.0, 0.24, 0.03), COLOR.a), heat * (0.35 + 0.6 * COLOR.a));
	paint += vec3(0.75, 0.82, 1.0) * lightning(at) * 0.6;
	POSITION = behind(PROJECTION_MATRIX, (MODELVIEW_MATRIX * vec4(out_there * radius, 1.0)).xyz, 7900.0);
}

void fragment() {
	ALBEDO = paint;
}
