shader_type spatial;
// Cracked stone on loose rocks of any size: the pattern keeps its size in metres.
uniform float glow = 1.6;
uniform float rim = 0.35;
uniform vec3 tint : source_color = vec3(1.0);
uniform sampler2D surface : repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 place;
varying vec3 facing;

void vertex() {
	float size = length(MODEL_MATRIX[0].xyz);
	place = VERTEX * size;
	facing = NORMAL;
}

vec4 side(vec2 uv) {
	vec4 near = texture(surface, uv / 26.0);
	vec4 far = texture(surface, uv / 150.0 + 0.37);
	return vec4(near.rg + far.rg - 0.5, near.b * 0.55 + far.b * 0.45, near.a);
}

void fragment() {
	vec3 n = normalize(facing);
	vec3 w = pow(abs(n), vec3(5.0));
	w /= w.x + w.y + w.z;
	vec4 x = side(place.zy);
	vec4 y = side(place.xz);
	vec4 z = side(place.xy);
	vec3 lean = vec3(0.0, x.g - 0.5, x.r - 0.5) * w.x + vec3(y.r - 0.5, 0.0, y.g - 0.5) * w.y + vec3(z.r - 0.5, z.g - 0.5, 0.0) * w.z;
	vec3 turned = normalize(n + lean * 2.0);
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(turned, 0.0)).xyz);
	float tone = x.b * w.x + y.b * w.y + z.b * w.z;
	vec3 paint = pow(COLOR.rgb, vec3(2.2)) * tint;
	float ice = smoothstep(0.45, 0.62, COLOR.r + (tone - 0.5) * 0.7);
	vec3 stone = mix(vec3(0.085, 0.075, 0.068), vec3(0.36, 0.32, 0.29), tone) * tint;
	ALBEDO = mix(stone, paint * (0.45 + tone), ice * 0.75);
	ROUGHNESS = mix(0.95, 0.45, ice);
	SPECULAR = 0.35;
	AO = smoothstep(0.0, 0.5, tone);
}
