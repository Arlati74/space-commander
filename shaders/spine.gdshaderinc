// Bends a mesh along the spine of the Leviathan. Its vertices are laid out straight, with
// metres from the snout as z; Leviathan.frame() does the same sum.
const int NODES = 53;
uniform vec4 places[NODES];
uniform vec4 ways[NODES]; // toward the head
uniform bool bent = false; // else a stiff part, `shift` metres from the snout
uniform float shift = 250.0;

void bend(inout vec3 v, inout vec3 n) {
	float at = clamp((v.z - 250.0) / 50.0 + 1.0, 0.0, float(NODES) - 1.001);
	int i = int(at);
	float t = at - float(i);
	vec3 back = -normalize(mix(ways[i].xyz, ways[i + 1].xyz, t));
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), back));
	vec3 up = cross(back, right);
	float past = v.z - (250.0 + (at - 1.0) * 50.0);
	v = mix(places[i].xyz, places[i + 1].xyz, t) + right * v.x + up * v.y + back * past;
	n = right * n.x + up * n.y + back * n.z;
}
