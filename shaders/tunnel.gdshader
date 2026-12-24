shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
// Panes of glass: the tunnel under the sea and roofs of halls. UV is metres round and
// along; the leads between the panes are gold.
uniform vec3 tint : source_color = vec3(0.45, 0.95, 1.0);
uniform vec2 pane = vec2(41.888, 48.0);

void fragment() {
	vec2 at = fract(UV / pane) * pane;
	vec2 edge = min(at, pane - at);
	float blur = max(length(vec2(dFdx(UV.x), dFdy(UV.x))), length(vec2(dFdx(UV.y), dFdy(UV.y))));
	float to_edge = min(edge.x, edge.y);
	float lead = 1.0 - smoothstep(0.42, 0.42 + max(blur, 0.05), to_edge);
	lead *= mix(1.0, 0.25, smoothstep(1.0, 7.0, blur));
	float slant = pow(1.0 - abs(dot(NORMAL, VIEW)), 3.0);
	// A shine that lies across some panes
	float gleam = smoothstep(0.42, 0.46, fract((at.x + at.y * 0.6) / 30.0)) * (1.0 - smoothstep(0.54, 0.58, fract((at.x + at.y * 0.6) / 30.0)));
	gleam *= step(0.55, fract(sin(dot(floor(UV / pane), vec2(12.9, 78.2))) * 437.5)) * (1.0 - smoothstep(0.8, 3.0, blur));
	ALBEDO = mix(tint, vec3(0.95, 0.66, 0.24), lead);
	ALPHA = clamp(mix(0.035 + slant * 0.16 + gleam * 0.09, 0.85, lead), 0.0, 1.0);
}
