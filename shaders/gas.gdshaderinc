// The glowing gas that circles a black hole, for the part in front of the hole
// (hole_gas) and the part behind it, whose light bends around (hole_light).
uniform vec3 center; // of the hole, in the world
uniform float radius; // of the black ball
uniform vec3 axis; // the gas turns around this
uniform float inner = 1.45; // where the gas ends, in radii of the ball
uniform float outer = 3.9;
uniform vec3 tint : source_color;
uniform float clock;
uniform bool facets; // low poly: every piece of a ring in one colour
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;

float dice(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// Colour, and how much it hides. `q` is seen from the middle of the hole, in radii;
// `way` is the way it is looked at, `away` how far off it is: close by it thins out.
vec4 gas(vec3 q, vec3 way, float away) {
	float r = length(q);
	float share = (r - inner) / (outer - inner);
	if (share < 0.0 || share > 1.0) {
		return vec4(0.0);
	}
	vec3 east = normalize(cross(axis, abs(axis.y) < 0.95 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
	float turn = atan(dot(q, cross(axis, east)), dot(q, east)) / 6.2831853;
	float body;
	if (facets) {
		float lane = floor(share * 11.0);
		float middle = (lane + 0.5) / 11.0;
		float pieces = 22.0 + floor(lane * 1.5);
		float slice = turn - clock * 0.055 / pow(inner + middle * (outer - inner), 1.5) * 1.9;
		// Slanted ends make the pieces sweep inwards
		float cell = floor((slice + (share - middle) * 0.35) * pieces);
		float lot = dice(vec2(mod(cell, pieces), lane));
		body = 0.35 + 0.65 * lot;
		body *= step(0.16 + 0.42 * middle, dice(vec2(mod(cell, pieces), lane + 40.0)));
		share = middle;
		body *= 0.95 - 0.8 * middle;
	} else {
		float lean = log(r);
		float a = texture(noise, vec2(turn * 2.0 + lean * 0.55 - clock * 0.011, lean * 0.9 + clock * 0.010)).r;
		float b = texture(noise, vec2(turn * 5.0 + lean * 1.7 - clock * 0.021, lean * 3.1 + clock * 0.022)).g;
		float c = texture(noise, vec2(turn * 3.0 + lean * 0.75 - clock * 0.014, lean * 5.5 + clock * 0.012)).b;
		body = smoothstep(0.30, 1.05, a * 0.55 + b * 0.35 + c * 0.45) * 1.25;
		body *= smoothstep(0.0, 0.05, share) * pow(1.0 - share, 1.25);
	}
	float heat = pow(1.0 - share, 2.2);
	vec3 color = mix(tint * tint * 0.55, mix(tint, vec3(1.0), 0.42), heat) * (0.5 + 1.25 * heat);
	// The side that comes toward the eye shines brighter
	float toward = -dot(normalize(cross(axis, q)), way);
	color *= pow(1.0 + 0.42 * toward, 2.0);
	color *= 0.35 + body;
	if (facets) {
		color = min(color, vec3(1.08));
	}
	return vec4(color, clamp(body * (0.8 + heat), 0.0, 0.96) * smoothstep(0.05, 1.1, away));
}
