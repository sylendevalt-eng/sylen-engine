#pragma header
// Old tape look: scan lines, noise and a little colour bleed. uAmount = how strong.
// default uAmount=1
uniform float iTime;
uniform float uAmount;
float rand(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void main()
{
	vec2 uv = openfl_TextureCoordv;
	uv.x += sin(uv.y * 120.0 + iTime * 6.0) * 0.0015 * uAmount;
	vec4 c = flixel_texture2D(bitmap, uv);
	c.r = flixel_texture2D(bitmap, uv + vec2(0.002 * uAmount, 0.0)).r;
	float lines = 0.92 + 0.08 * sin(uv.y * 900.0);
	float noise = (rand(uv * iTime) - 0.5) * 0.12 * uAmount;
	vec3 col = c.rgb * mix(1.0, lines, uAmount) + noise * c.a;
	gl_FragColor = vec4(col, c.a);
}
