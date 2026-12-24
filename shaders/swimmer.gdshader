shader_type spatial;
render_mode unshaded, cull_disabled;
// Fish, rays and whales: each goes round its place, nose along +X. Instance alpha says where
// on its way it is; UV.x how much of the tail's beat a corner takes part in.
uniform vec3 water : source_color;
uniform float circle = 12.0; // in body lengths
uniform float pace = 0.35;
varying float down;

void vertex() {
	float turn = COLOR.a * 6.2832 + TIME * pace * (0.7 + 0.6 * fract(COLOR.a * 7.0));
	vec3 p = VERTEX;
	p.z += sin(TIME * pace * 16.0 + COLOR.a * 50.0) * UV.x * 0.22;
	p.y += sin(TIME * pace * 7.0 + COLOR.a * 30.0) * UV.y * 0.30;
	vec2 out_ = vec2(cos(turn), sin(turn));
	vec2 along = vec2(-out_.y, out_.x);
	VERTEX = vec3(out_.x * circle + along.x * p.x + out_.x * p.z, p.y + sin(turn * 2.0) * circle * 0.10, out_.y * circle + along.y * p.x + out_.y * p.z);
	NORMAL = vec3(along.x * NORMAL.x + out_.x * NORMAL.z, NORMAL.y, along.y * NORMAL.x + out_.y * NORMAL.z);
	down = NORMAL.y;
}

void fragment() {
	vec3 paint = pow(COLOR.rgb, vec3(2.2));
	ALBEDO = paint * mix(water * 0.9, vec3(0.9, 1.0, 1.0), 0.45 + 0.4 * down) * 1.1;
}
