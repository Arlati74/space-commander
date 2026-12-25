shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
// The megacity in the realistic look: with grain, ripples and glare.
#define FINE
#include "res://shaders/megacity.gdshaderinc"
