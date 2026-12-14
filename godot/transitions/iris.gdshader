shader_type canvas_item;
render_mode unshaded;
uniform float aperture : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	// Die Diagonale normiert den Radius auch bei Hochformat und Ultrawide.
	vec2 size = 1.0 / SCREEN_PIXEL_SIZE;
	vec2 p = (SCREEN_UV - 0.5) * size * (2.0 / length(size));
	float r = length(p);
	float sector = TAU / 7.0;
	float angle = atan(p.y, p.x + 0.000001) + 0.72 * (1.0 - aperture) + 0.53 * r;
	float leaf = fract(angle / sector + 0.5) - 0.5;
	float edge = r * cos(leaf * sector) - mix(-0.012, 1.018, aperture);
	float pixel = 2.0 / length(size);
	float mask = smoothstep(-pixel, pixel, edge);
	// Ein schmaler Lichtsaum macht die überlappenden Lamellen beim Drehen lesbar.
	float seam = 1.0 - smoothstep(0.0, 0.023, 0.5 - abs(leaf));
	float metal = (0.014 + 0.030 * (leaf + 0.5) + 0.064 * seam) * smoothstep(0.0, 0.22, aperture);
	COLOR = vec4(vec3(metal * 0.89, metal * 0.96, metal), mask);
}
