// How a little key of a swarm moves, blade toward -z: it swims like a fish, nods, and its legs
// kick. Every instance does so in its own time.
uniform float wriggle = 1.0;

vec3 wriggled(vec3 p, int who, float time) {
	float own = fract(float(who) * 0.618034);
	float beat = time * (7.0 + 5.0 * own) + own * 6.2832;
	float kick = smoothstep(1.4, 3.4, -p.y) * step(0.0, p.z);
	p.z += sin(beat * 2.3 + sign(p.x) * 1.6 + p.z * 1.3) * 0.75 * kick * wriggle;
	p.x += sin(beat + p.z * 0.45) * (0.10 + 0.05 * abs(p.z)) * wriggle;
	float nod = sin(beat * 0.5 + 2.0) * 0.12 * wriggle;
	float c = cos(nod);
	float s = sin(nod);
	p.yz = vec2(c * p.y - s * p.z, s * p.y + c * p.z);
	return p;
}
