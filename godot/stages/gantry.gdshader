shader_type spatial;
render_mode cull_disabled;
uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic;
void fragment() {
	vec3 ink = vec3(.009,.021,.027);
	vec3 paper = vec3(.87,.86,.75);
	vec3 red = vec3(.74,.033,.014);
	vec3 gold = vec3(.96,.54,.028);
	float x = abs(UV.x-.5)*2.;
	float border = min(UV.y,1.-UV.y);
	float slope = x+(UV.y-.5)*.81/UV2.y;
	vec3 color = ink;
	if (UV2.x==1.) {
		// Nach oben weisende Pfeile an den Stützen.
		float stripe = fract((UV.y+x*.076)*4.);
		color = stripe<.32 ? red : ink;
		if (stripe<.064) color = paper;
		if (x>.91) color = ink;
	} else {
		vec2 grid = vec2(UV.x*UV2.y,UV.y)*5.;
		float tile = mod(floor(grid.x)+floor(grid.y),2.);
		if (slope>.67) color = mix(ink,paper,tile);
		if (abs(slope-.67)*UV2.y<.34) color = UV2.x>1. ? gold : red;
		if (abs(slope-.61)*UV2.y<.048) color = paper;
		if (border<.058) color = UV2.x>1. ? gold : red;
		if (border<.019) color = ink;
	}
	// Gewebestruktur, Saum und Metallösen.
	vec2 metric = UV*vec2(UV2.y,1.);
	color *= .84+.27*texture(grain,metric*2.7).g;
	float eyelet = length(vec2(fract(metric.x*3.)-.5,(border-.035)*3.));
	float ring = (1.-smoothstep(.049,.064,eyelet))*smoothstep(.023,.036,eyelet);
	color = mix(color,vec3(.49),ring);
	if (!FRONT_FACING) NORMAL = -NORMAL;
	ALBEDO = OUTPUT_IS_SRGB ? pow(color,vec3(.4545)) : color;
	ROUGHNESS = .78-.47*ring;
	METALLIC = ring;
}
