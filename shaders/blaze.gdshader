shader_type spatial;
// Fire and smoke in flat facets. INSTANCE_CUSTOM: heat, share of its life gone, dice.
render_mode unshaded;
varying flat vec3 shown;

void vertex() {
	vec3 n = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	// Facets facing up or towards the eye are hotter and brighter, so the ball reads as round.
	float up = 0.5 + 0.5 * n.y;
	float heat = clamp(INSTANCE_CUSTOM.x * (0.82 + 0.36 * fract(dot(floor(NORMAL * 9.0), vec3(0.37, 0.61, 0.83)))), 0.0, 1.0);
	vec3 smoke = pow(INSTANCE_CUSTOM.z < 0.5 ? COLOR.rgb : COLOR.rgb * 0.88, vec3(2.2));
	COLOR.rgb = smoke * (0.35 + 0.75 * up) * (1.0 + 1.6 * INSTANCE_CUSTOM.y); // paler as it thins
	vec3 fire = mix(vec3(0.50, 0.03, 0.01), vec3(1.0, 0.24, 0.02), smoothstep(0.12, 0.42, heat));
	fire = mix(fire, vec3(1.3, 0.72, 0.12), smoothstep(0.42, 0.72, heat));
	fire = mix(fire, vec3(1.7, 1.45, 0.85), smoothstep(0.72, 1.0, heat));
	shown = mix(COLOR.rgb, fire, smoothstep(0.05, 0.22, heat));
}

void fragment() {
	ALBEDO = shown;
}
