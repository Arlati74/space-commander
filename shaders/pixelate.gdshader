shader_type canvas_item;
// Ordered dither, then snap every pixel to the game's palette.
uniform sampler2D lut : filter_nearest;
uniform float dither = 0.055;
const float BAYER[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);

void fragment() {
	vec3 c = texture(TEXTURE, UV).rgb;
	ivec2 p = ivec2(UV / TEXTURE_PIXEL_SIZE) % 4;
	c = clamp(c + (BAYER[p.y * 4 + p.x] / 15.0 - 0.5) * dither, 0.0, 1.0);
	ivec3 i = ivec3(c * 31.0 + 0.5);
	COLOR = vec4(texelFetch(lut, ivec2(i.b * 32 + i.r, i.g), 0).rgb, 1.0);
}
