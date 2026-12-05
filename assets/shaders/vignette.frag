#pragma header
// Darker edges. uAmount = how dark, uSize = how far in the dark reaches.
// default uAmount=0.8 uSize=0.6
uniform float uAmount;
uniform float uSize;
void main()
{
	vec4 c = flixel_texture2D(bitmap, openfl_TextureCoordv);
	float d = distance(openfl_TextureCoordv, vec2(0.5));
	float v = smoothstep(uSize, uSize - 0.35, d * 1.4);
	gl_FragColor = vec4(c.rgb * mix(1.0, v, uAmount), c.a);
}
