shader_type spatial;
render_mode unshaded, cull_disabled;
// The sea bed and what lies on it, seen through the glass, in both looks. UV2.x is the
// light it gives off; UV2.y at 5 and up are plants that sway. `fine` is 1 for the realistic look.
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform float fine = 0.0;
uniform vec3 sun;
uniform vec3 water : source_color;
varying vec3 place;
varying vec3 facing;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = NORMAL;
	if (UV2.y >= 5.0) {
		float high = UV.y;
		VERTEX.x += sin(TIME * 0.9 + place.z * 0.05 + high * 0.04) * high * 0.09;
		VERTEX.z += cos(TIME * 0.7 + place.x * 0.06 + high * 0.05) * high * 0.07;
	}
}

void fragment() {
	vec3 paint = pow(COLOR.rgb, vec3(2.2));
	vec3 n = normalize(facing);
	// Light from above grows blue and weak on its way down
	float down = clamp(-place.y / 260.0, 0.0, 1.0);
	vec3 light = mix(vec3(0.75, 1.0, 0.98), water * 1.5, 0.35 + 0.45 * down) * (0.95 + 0.35 * n.y + 0.60 * max(dot(n, sun), 0.0)) + 0.05;
	float net;
	if (fine > 0.5) {
		float a = texture(noise, place.xz / 96.0 + vec2(TIME * 0.02, TIME * 0.013)).r;
		float b = texture(noise, place.xz / 160.0 - vec2(TIME * 0.012, TIME * 0.017)).g;
		net = pow(1.0 - clamp(abs(a + b - 1.0) * 6.0, 0.0, 1.0), 2.0);
		paint *= mix(1.0, mix(0.72, 1.15, texture(noise, place.xz / 48.0).r * 0.6 + texture(noise, place.xz / 15.0).g * 0.4), max(n.y, 0.12));
	} else {
		float wave = sin(place.x * 0.131 + TIME) + sin(place.z * 0.111 - TIME * 0.8 + place.x * 0.0458) + sin((place.x - place.z) * 0.0785 + TIME * 0.6);
		net = smoothstep(0.40, 0.0, abs(wave));
	}
	light += vec3(0.55, 0.95, 0.85) * net * max(n.y, 0.0) * 0.55 * (1.0 - 0.4 * down);
	ALBEDO = mix(paint * light, paint * 1.7 + 0.08, UV2.x);
}
