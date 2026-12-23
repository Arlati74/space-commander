shader_type spatial;
render_mode unshaded, cull_disabled;
// UV.x runs from the inner to the outer edge.
void fragment() {
	float band = floor(UV.x * 26.0);
	float v = fract(sin(band * 12.9898) * 43758.5453);
	if (v < 0.3) discard;
	ALBEDO = mix(vec3(0.05, 0.09, 0.16), vec3(0.42, 0.55, 0.66), v * v);
}
