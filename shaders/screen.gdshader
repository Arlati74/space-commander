shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;
// A lit screen in the cockpit: its part of the picture all screens share.
uniform sampler2D picture : source_color, filter_linear, repeat_disable;
uniform vec4 region = vec4(0.0, 0.0, 1.0, 1.0); // left, top, width, height

void fragment() {
	vec3 shown = texture(picture, region.xy + UV * region.zw).rgb;
	vec2 edge = min(UV, 1.0 - UV) * vec2(region.z / region.w * 2.0, 1.0);
	float glass = smoothstep(0.35, 0.0, abs(UV.x + UV.y * 0.55 - 0.42)) * 0.018; // a soft reflection
	ALBEDO = shown * mix(0.75, 1.0, smoothstep(0.0, 0.05, min(edge.x, edge.y))) + glass;
}
