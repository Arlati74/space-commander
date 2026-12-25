shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// The cone of a searchlight. UV2.y runs from 0 at the lamp to 1 where it ends.
void fragment() {
	float soft = pow(abs(dot(NORMAL, VIEW)), 1.6);
	float away = 1.0 - UV2.y;
	ALBEDO = vec3(0.95, 0.92, 0.80) * soft * away * away * 0.16 * (1.0 - smoothstep(1500.0, 3800.0, -VERTEX.z));
}
