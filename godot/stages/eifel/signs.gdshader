shader_type spatial;
uniform sampler2D patina : repeat_enable, filter_linear_mipmap_anisotropic;
varying vec2 plate;
varying flat vec2 offset;

void vertex() {
	// Zusammenhängende Spuren über Grundplatte, Rand und Piktogramm.
	plate = VERTEX.xy;
	offset = fract(MODEL_MATRIX[3].xz * vec2(.037, .017));
}

void fragment() {
	float bottom;
	float edge;
	if (UV2.y > .0) {
		vec2 gap = UV2 - abs(plate);
		edge = min(gap.x, gap.y);
		bottom = plate.y + UV2.y;
	} else if (UV2.x > .0) {
		edge = UV2.x - length(plate);
		bottom = plate.y + UV2.x;
	} else {
		bottom = plate.y + .37;
		edge = min(bottom, (.69 - plate.y)*.5 - abs(plate.x)*.866);
	}
	vec3 marks = texture(patina, plate*.78 + offset).rgb;
	vec3 fine = texture(patina, plate*1.83 - offset).rgb;
	float age = .66 + .34*offset.y;
	float rim = 1. - smoothstep(.0, .057, edge);
	float splash = 1. - smoothstep(.0, .34, bottom + (marks.r-.5)*.24);
	float film = .13 + .36*marks.r + .12*fine.r + .21*marks.g;
	film += (.19 + .56*marks.r)*rim + splash*(.15 + fine.b*.65) + .32*fine.b;
	vec3 paint = mix(COLOR.rgb, vec3(.55,.53,.47), age*(.026 + .10*marks.r));
	float dirt = clamp(age*film, .0, .89);
	vec3 tint = mix(paint, vec3(.086,.069,.048), dirt);
	ALBEDO = OUTPUT_IS_SRGB ? pow(tint, vec3(.4545)) : tint;
	ROUGHNESS = .42 + .48*dirt;
	SPECULAR = .25 - .15*dirt;
}
