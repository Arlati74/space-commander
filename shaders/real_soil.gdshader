shader_type spatial;
// Earth, grass and leaves on structures in space, in the realistic style. Its places
// are in the map's metres; the vertices carry the paint.
uniform sampler2D surface : repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 place;
varying vec3 facing;

void vertex() {
	place = VERTEX;
	facing = NORMAL;
}

void fragment() {
	// Faces are flat, so each one can simply take the side it faces most.
	vec3 n = normalize(facing);
	vec3 a = abs(n);
	vec2 uv = place.xz;
	vec3 across = vec3(1.0, 0.0, 0.0);
	vec3 along = vec3(0.0, 0.0, 1.0);
	if (a.x > a.y && a.x > a.z) {
		uv = place.zy;
		across = vec3(0.0, 0.0, 1.0);
		along = vec3(0.0, 1.0, 0.0);
	} else if (a.z > a.y) {
		uv = place.xy;
		along = vec3(0.0, 1.0, 0.0);
	}
	vec4 near = texture(surface, uv / 17.0);
	vec4 far = texture(surface, uv / 118.0 + 0.37); // hides that the pattern repeats
	vec2 lean = near.rg * 2.0 - 1.0 + (far.rg - 0.5) * 0.8;
	vec3 turned = normalize(n + across * lean.x + along * lean.y);
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(turned, 0.0)).xyz);
	float tone = near.b * 0.6 + far.b * 0.4;
	vec3 paint = pow(COLOR.rgb, vec3(2.2));
	paint = mix(vec3(dot(paint, vec3(0.3, 0.6, 0.1))), paint, 0.62); // duller than the low poly look
	ALBEDO = paint * (0.3 + tone * 1.1);
	ROUGHNESS = 0.92;
	SPECULAR = 0.25;
	AO = smoothstep(0.0, 0.5, tone);
}
