shader_type spatial;
render_mode unshaded, cull_disabled;
// The megacity in the low poly look. UV is metres along the face. UV2.x is the light it gives
// off, or for walls minus the height of their upper edge; UV2.y what it is made of (0 paint,
// 1 smooth, 2 to 4 walls with windows, 5 road, 6 metal, 7 roof, 8 neon sign, 9 poster) plus a
// share of 1 that tells houses apart: 25 numbers for each quarter. Vertex alpha is how much
// moonlight reaches the place.
#include "res://shaders/megacity.gdshaderinc"
uniform vec3 sun;
uniform vec3 sun_light : source_color;
uniform vec3 sky_light : source_color;
varying vec3 light;
varying vec3 normal;

void vertex() {
	VERTEX.z -= INSTANCE_CUSTOM.x * ahead;
	normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	light = sky_light * 1.15 * (0.75 + 0.25 * normal.y) + sun_light * 0.85 * max(dot(normal, sun), 0.0) * COLOR.a;
	facing_up = normal.y;
}

void fragment() {
	vec3 paint = pow(COLOR.rgb, vec3(2.2));
	float kind = floor(UV2.y + 0.001);
	float own = floor(fract(UV2.y + 0.001) * 100.0);
	float blur = max(length(vec2(dFdx(UV.x), dFdy(UV.x))), length(vec2(dFdx(UV.y), dFdy(UV.y))));
	float glow = max(UV2.x, 0.0);
	vec3 lamp = vec3(0.0);
	vec3 shade = light * 1.25 + street_glow(place) * (1.35 - 0.45 * facing_up);
	if (kind > 1.5 && kind < 4.5) {
		float glass;
		float hollow;
		facade(UV, kind, own, UV2.x < 0.0 ? -UV2.x : 1e5, blur, paint, lamp, glass, hollow);
		paint *= hollow * 0.74;
	} else if (kind > 4.5 && kind < 5.5) {
		float wet;
		road(UV, floor(own / 10.0), 1.0 - step(4.5, mod(own, 10.0)), blur, paint, lamp, wet);
		// Wet streets hold the colours of the signs, more so the flatter you look at them
		vec3 way = normalize(place - CAMERA_POSITION_WORLD);
		float grazing = pow(1.0 - abs(way.y), 3.0);
		lamp += street_glow(vec3(place.x + 90.0, 0.0, place.z)) * (0.07 + (0.08 + 0.34 * wet) * grazing);
		lamp += vec3(0.016, 0.014, 0.040);
	} else if (kind > 5.5 && kind < 6.5) {
		vec3 up = reflect(normalize(place - CAMERA_POSITION_WORLD), normalize(normal));
		vec3 mirrored = mix(street_glow(vec3(place.x, 20.0, place.z)) * 1.5, sky_light * 0.9, smoothstep(-0.3, 0.5, up.y));
		mirrored += vec3(1.0, 0.9, 0.8) * smoothstep(0.06, 0.0, abs(up.y - 0.1)) * 0.5;
		lamp = paint * mirrored;
	} else if (kind > 6.5 && kind < 7.5) {
		vec2 edge = abs(fract(UV / 12.0) - 0.5) * 12.0;
		paint *= 1.0 - 0.25 * smoothstep(5.5, 5.8, max(edge.x, edge.y)) * (1.0 - smoothstep(1.0, 3.0, blur));
	} else if (kind > 7.5 && kind < 8.5) {
		paint = vec3(0.01);
		lamp = sign_light(UV, pow(COLOR.rgb, vec3(2.2)), own);
		glow = 0.0;
	} else if (kind > 8.5) {
		paint = vec3(0.0);
		lamp = texture(signs, UV).rgb * 1.05;
		glow = 0.0;
	}
	ALBEDO = mix(paint * shade + lamp, paint * 1.9 + 0.10, glow);
}
