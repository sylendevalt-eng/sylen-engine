#pragma header
// Black and white. uAmount: 0 = normal colours, 1 = fully grey.
// default uAmount=1
uniform float uAmount;
void main()
{
	vec4 c = flixel_texture2D(bitmap, openfl_TextureCoordv);
	float g = dot(c.rgb, vec3(0.299, 0.587, 0.114));
	gl_FragColor = vec4(mix(c.rgb, vec3(g), uAmount), c.a);
}
