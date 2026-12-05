#pragma header
// Wavy picture (like Dave & Bambi's 3D backgrounds). uAmount = how far it bends, uFrequency = how many waves, uSpeed = how fast.
// default uAmount=0.02 uFrequency=8 uSpeed=2
uniform float iTime;
uniform float uAmount;
uniform float uFrequency;
uniform float uSpeed;
void main()
{
	vec2 uv = openfl_TextureCoordv;
	uv.x += sin(uv.y * uFrequency + iTime * uSpeed) * uAmount;
	uv.y += cos(uv.x * uFrequency + iTime * uSpeed) * uAmount;
	gl_FragColor = flixel_texture2D(bitmap, uv);
}
