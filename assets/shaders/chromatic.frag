#pragma header
// Colour split (chromatic aberration). uAmount = how far red and blue move apart.
// default uAmount=0.004
uniform float uAmount;
void main()
{
	vec2 uv = openfl_TextureCoordv;
	vec4 c = flixel_texture2D(bitmap, uv);
	float r = flixel_texture2D(bitmap, uv + vec2(uAmount, 0.0)).r;
	float b = flixel_texture2D(bitmap, uv - vec2(uAmount, 0.0)).b;
	gl_FragColor = vec4(r, c.g, b, c.a);
}
