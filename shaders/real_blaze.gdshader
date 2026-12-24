shader_type spatial;
// Fire and smoke as soft clouds that always face the eye.
// INSTANCE_CUSTOM: heat, share of its life gone, dice.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
varying flat vec4 state;
varying vec3 smoke;

void vertex() {
	state = INSTANCE_CUSTOM;
	smoke = pow(COLOR.rgb, vec3(2.2));
	float angle = state.z * 6.28 + state.y * (state.z - 0.5) * 1.6;
	mat2 turn = mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle)));
	float size = length(MODEL_MATRIX[0].xyz);
	vec4 middle = VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0);
	middle.xy += turn * VERTEX.xy * size;
	middle.z += size * 0.5; // the front of the cloud, so the ground cuts it less
	POSITION = PROJECTION_MATRIX * middle;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	vec2 seed = vec2(state.z * 7.3, state.z * 3.1);
	float billow = texture(noise, UV * 0.34 + seed + vec2(0.0, state.y * 0.05)).r;
	float fine = texture(noise, UV * 0.9 + seed.yx - vec2(state.y * 0.08)).r;
	float mass = clamp(1.0 - r, 0.0, 1.0) * 1.7 + (billow - 0.5) * 1.5 + (fine - 0.5) * 0.7;
	float edge = smoothstep(0.15, 0.85, mass) * smoothstep(1.0, 0.8, r);
	float heat = clamp(state.x * (0.55 + 0.45 * smoothstep(0.1, 1.3, mass)) + (fine - 0.5) * 0.5 * state.x, 0.0, 1.0);
	// The light comes from above; thick parts shade themselves.
	float angle = state.z * 6.28 + state.y * (state.z - 0.5) * 1.6;
	float high = sin(angle) * p.x - cos(angle) * p.y;
	vec3 shown = smoke * (0.75 + 0.45 * high) * mix(0.6, 1.3, billow * 0.6 + fine * 0.4);
	vec3 fire = mix(vec3(0.35, 0.03, 0.005), vec3(1.5, 0.32, 0.03), smoothstep(0.1, 0.4, heat));
	fire = mix(fire, vec3(2.6, 1.3, 0.28), smoothstep(0.4, 0.7, heat));
	fire = mix(fire, vec3(3.6, 3.0, 1.9), smoothstep(0.7, 1.0, heat));
	float burning = smoothstep(0.06, 0.3, heat);
	ALBEDO = mix(shown, fire, burning);
	ALPHA = edge * mix(0.62, 0.92, burning) * (1.0 - smoothstep(0.45, 1.0, state.y)) * smoothstep(0.0, 0.04, state.y + 0.02);
}
