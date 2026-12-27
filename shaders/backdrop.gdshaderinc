// For things in the far sky that are built nearer than the fighting: they keep their
// place on the screen, but are hidden by whatever is less than `away` metres from the eye.
vec4 behind(mat4 lens, vec3 seen, float away) {
	vec4 clip = lens * vec4(seen, 1.0);
	clip.z = lens[2][2] * seen.z + lens[3][2] * length(seen) / away;
	return clip;
}
