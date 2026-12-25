shader_type spatial;
// Small things on the land in the realistic look. UV.x is the light they give off,
// the alpha of the instance how much sun reaches it.
render_mode cull_disabled;
#include "blast.gdshaderinc"
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
varying vec3 place;
varying float sun;

void vertex() {
	place = VERTEX;
	sun = COLOR.a;
}

void fragment() {
	vec3 paint = pow(COLOR.rgb, vec3(2.2)) * (1.6 - UV.x * 0.6);
	paint = mix(vec3(dot(paint, vec3(0.3, 0.6, 0.1))), paint, mix(0.5, 1.0, UV.x)); // duller than the low poly look
	float grain = texture(noise, place.xy * 0.17 + place.zz * 0.11).r * 0.6 + texture(noise, place.zy * 0.41 + place.x * 0.2).g * 0.4;
	ALBEDO = paint * mix(0.35, 1.25, smoothstep(0.2, 0.8, grain)) * (1.0 - UV.x * 0.5);
	EMISSION = paint * UV.x * mix(0.5, 1.4, grain);
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL; // the corners of the faces run either way
	ROUGHNESS = mix(0.9, 0.35, UV.x);
	if (blast.w > 0.0) {
		vec3 embers = vec3(0.0);
		ALBEDO = scorched(ALBEDO, (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, embers);
		EMISSION += embers;
	}
}

void light() {
	// Leaves and ice let some light through from behind
	DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT) * 0.85 + 0.15, 0.0, 1.0) * ATTENUATION * LIGHT_COLOR * sun / PI;
}
