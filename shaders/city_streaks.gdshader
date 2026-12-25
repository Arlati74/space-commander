shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// Lights of far traffic, too many to draw as cars. UV.x is metres along the lane, UV.y the
// side of the line (-1 or 1), UV2 the speed and the metres from car to car. NORMAL points along the lane.
varying float shown;
varying float coming;

void vertex() {
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 to_eye = CAMERA_POSITION_WORLD - at;
	float far = length(to_eye);
	vec3 side = normalize(cross(NORMAL, to_eye));
	VERTEX += side * UV.y * max(2.4, far * 0.0016);
	coming = dot(NORMAL * sign(UV2.x), to_eye / far);
	shown = smoothstep(750.0, 1050.0, far) * (1.0 - smoothstep(3200.0, 4600.0, far));
}

void fragment() {
	float x = (UV.x - UV2.x * TIME) / UV2.y;
	float which = floor(x);
	float there = step(fract(sin(which * 12.9898 + UV2.y) * 43758.5), 0.66);
	float blur = fwidth(x);
	float bead = (1.0 - smoothstep(0.05, 0.13 + blur, abs(fract(x) - 0.5))) / (1.0 + blur * 4.0);
	vec3 tone = mix(vec3(1.0, 0.10, 0.05), vec3(1.0, 0.86, 0.62), smoothstep(-0.15, 0.15, coming));
	ALBEDO = tone * bead * there * (1.0 - UV.y * UV.y) * shown * 0.9;
}
