#pragma header
// Glitchy stripes that jump sideways. uAmount = how strong.
// default uAmount=0.5
uniform float iTime;
uniform float uAmount;
float rand(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void main()
{
	vec2 uv = openfl_TextureCoordv;
	float t = floor(iTime * 12.0);
	float band = floor(uv.y * 24.0);
	float r = rand(vec2(band, t));
	if (r < 0.25 * uAmount)
		uv.x += (rand(vec2(t, band)) - 0.5) * 0.12 * uAmount;
	vec4 c = flixel_texture2D(bitmap, uv);
	float split = 0.006 * uAmount * step(0.85, rand(vec2(t, 3.0)));
	c.r = flixel_texture2D(bitmap, uv + vec2(split, 0.0)).r;
	c.b = flixel_texture2D(bitmap, uv - vec2(split, 0.0)).b;
	gl_FragColor = c;
}
