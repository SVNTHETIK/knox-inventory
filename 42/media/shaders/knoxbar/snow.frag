#version 330 core
// A driven flake, soft all round: some paler than the white behind it, some darker (in a
// whiteout the eye only finds them by the difference).

in float vAlpha;
centroid in vec2 vAt;
in float vPale;
out vec4 fragColor;

uniform vec3 uColor;
uniform vec3 uPale;

void main()
{
	// Centre interpolation can fall outside a subpixel strip with MSAA.
	vec2 coverage = max(vec2(0.0), vec2(1.0) - vAt * vAt);
	float edge = coverage.x * coverage.y;
	fragColor = vec4(mix(uColor, uPale, vPale), vAlpha * edge);
}
