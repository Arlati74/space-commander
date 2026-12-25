shader_type canvas_item;
// A calm pane: what lies behind it, blurred and darkened.
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform vec4 tint : source_color = vec4(0.035, 0.055, 0.095, 0.74);
uniform vec2 extent = vec2(100.0);
uniform float radius = 6.0; // 0 for the whole window
uniform float fade = 1.0;

void fragment() {
	vec3 seen = vec3(0.0);
	for (int i = 0; i < 8; i++) {
		float a = float(i) * 0.785;
		seen += textureLod(screen, SCREEN_UV + vec2(cos(a), sin(a)) * SCREEN_PIXEL_SIZE * 14.0, 4.0).rgb;
	}
	seen /= 8.0;
	vec2 p = abs(UV * extent - extent * 0.5) - extent * 0.5 + radius;
	float d = length(max(p, 0.0)) + min(max(p.x, p.y), 0.0) - radius;
	float inside = radius > 0.0 ? clamp(0.5 - d, 0.0, 1.0) : 1.0;
	float rim = radius > 0.0 ? clamp(1.0 - abs(d + 1.0), 0.0, 1.0) : 0.0;
	COLOR = vec4(mix(seen, tint.rgb, tint.a) + rim * 0.10, inside * fade);
}
