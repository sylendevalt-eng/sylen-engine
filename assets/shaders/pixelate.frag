#pragma header
// Big chunky pixels. uSize = how many pixels wide each block is (1 = normal).
// default uSize=8
uniform float uSize;
void main()
{
	vec2 size = openfl_TextureSize / max(uSize, 1.0);
	vec2 uv = (floor(openfl_TextureCoordv * size) + 0.5) / size;
	gl_FragColor = flixel_texture2D(bitmap, uv);
}
