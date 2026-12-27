shader_type spatial;
render_mode unshaded, fog_disabled;
// Jupiter in flat facets. Each has one colour, taken at its middle (UV).
#include "backdrop.gdshaderinc"
#include "jupiter.gdshaderinc"
varying flat vec3 paint;

void vertex() {
	vec2 at = UV;
	float r = length((at - spot) / spot_size);
	float lat = around_spot(at, r);
	float wild = textureLod(bands, vec2(lat / NORTH * 0.5 + 0.5, 0.5), 0.0).a;
	float drift = clock * 0.0022 * sin(lat * 19.0);
	float wave = sin((at.x + drift) * 17.0 + lat * 9.0) * 0.6 + sin((at.x + drift * 1.7) * 41.0 - lat * 23.0) * 0.4;
	lat += wave * wild * 0.012;
	paint = textureLod(bands, vec2(lat / NORTH * 0.5 + 0.5, 0.5), 0.0).rgb;
	paint *= COLOR.r * 2.0;
	float light = dot(NORMAL, sun);
	paint *= smoothstep(-0.12, 0.75, light) * sun_light * 1.12 * mix(0.35, 1.0, moon_shadow(at));
	paint += vec3(0.012, 0.010, 0.022);
	float edge = 1.0 - dot(NORMAL, normalize(-(MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz + CAMERA_POSITION_WORLD));
	paint = mix(paint, vec3(0.95, 0.62, 0.36) * smoothstep(-0.15, 0.5, light), pow(clamp(edge, 0.0, 1.0), 5.0) * 0.55);
	paint *= 1.0 - anger * 0.25;
	paint = mix(paint, vec3(0.80, 0.20, 0.03), anger * exp(-max(r - 1.0, 0.0) * 2.2) * (0.35 + 0.35 * wave));
	paint += vec3(0.75, 0.82, 1.0) * lightning(at);
	POSITION = behind(PROJECTION_MATRIX, (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, 8500.0);
}

void fragment() {
	ALBEDO = paint;
}
