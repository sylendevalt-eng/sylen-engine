#pragma header
// Inverted colours. uAmount: 0 = normal, 1 = fully inverted.
// default uAmount=1
uniform float uAmount;
void main()
{
	vec4 c = flixel_texture2D(bitmap, openfl_TextureCoordv);
	gl_FragColor = vec4(mix(c.rgb, vec3(c.a) - c.rgb, uAmount), c.a);
}
