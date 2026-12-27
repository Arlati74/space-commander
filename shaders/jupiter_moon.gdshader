shader_type spatial;
render_mode unshaded, fog_disabled;
// A moon in painted facets.
#include "backdrop.gdshaderinc"
uniform vec3 sun;
uniform vec3 sun_light : source_color = vec3(1.0);
varying flat vec3 paint;

void vertex() {
	float light = smoothstep(-0.05, 0.8, dot(mat3(MODEL_MATRIX) * NORMAL, sun) / length(MODEL_MATRIX[0].xyz));
	paint = pow(COLOR.rgb, vec3(2.2)) * (light * sun_light + vec3(0.030, 0.022, 0.020));
	POSITION = behind(PROJECTION_MATRIX, (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz, 8800.0);
}

void fragment() {
	ALBEDO = paint;
}
