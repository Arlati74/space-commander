shader_type spatial;
// Inside the Leviathan: wet flesh that needs no lamp. It lights up with every heartbeat, from
// the heart outward.
render_mode unshaded;
#include "spine.gdshaderinc"
uniform float life = 1.0;
uniform float beat = 0.0; // seconds since the last heartbeat
uniform float heart = 730.0;
uniform bool textured = false; // only the realistic look has a picture for it
uniform sampler2D surface : repeat_enable, filter_linear_mipmap_anisotropic;
varying float down;
varying vec3 place;

void vertex() {
	down = bent ? VERTEX.z : VERTEX.z + shift;
	place = vec3(VERTEX.xy, down);
	if (bent) {
		bend(VERTEX, NORMAL);
	}
}

void fragment() {
	vec3 paint = pow(COLOR.rgb, vec3(2.2));
	float slant = clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	float far = abs(down - heart);
	float wave = exp(-pow((far - beat * 520.0) / 70.0, 2.0)) * exp(-beat * 1.5);
	float near = exp(-far / 170.0);
	float vein = smoothstep(0.86, 1.0, sin(atan(place.y, place.x) * 7.0 + sin(place.z * 0.045) * 1.6 + sin(place.z * 0.017) * 2.0));
	float wet = pow(slant, 14.0);
	if (textured) {
		vec2 uv = bent ? vec2(atan(place.y, place.x) / 6.28318 * 12.0, place.z / 38.0) : place.xz / 38.0;
		vec2 wide = dFdx(uv);
		vec2 tall = dFdy(uv);
		if (abs(wide.x) + abs(tall.x) > 5.0) { wide.x = 0.0; tall.x = 0.0; } // where the angle starts again
		vec3 s = textureGrad(surface, uv, wide, tall).rgb;
		paint *= 0.35 + 1.1 * s.b;
		wet = pow(clamp(slant + (s.r - 0.5) * 0.5, 0.0, 1.0), 9.0) * 1.6;
	}
	vec3 color = paint * (0.20 + 0.42 * slant + 0.55 * near);
	color += vec3(1.0, 0.30, 0.14) * (wave * 0.55 + near * 0.16) * (0.35 + 0.65 * slant) * life;
	color += vec3(1.0, 0.42, 0.20) * vein * (0.10 + 0.9 * wave + 0.35 * near) * life;
	color += vec3(0.9, 0.6, 0.55) * wet * 0.10;
	ALBEDO = mix(color * vec3(0.45, 0.4, 0.5), color, 0.25 + 0.75 * life);
}
