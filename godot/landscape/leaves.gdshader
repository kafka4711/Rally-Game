shader_type spatial;
render_mode cull_disabled;
uniform sampler2D sprays : source_color, repeat_disable, filter_linear_mipmap_anisotropic;
varying float reach;
varying float shade;
uniform float fade_end = 138.0;
varying flat float coverage;
varying vec3 shading_normal;
uniform bool snow = false;

void vertex() {
	vec3 base = MODEL_MATRIX[3].xyz/10.5;
	// Büschel und Sträucher teilen ein Texturblatt. Jede Pflanze blendet vor ihrer Zelle aus.
	float distance_m = distance(base,MAIN_CAM_INV_VIEW_MATRIX[3].xyz/10.5);
	coverage = 1.0-smoothstep(fade_end*0.57,fade_end,distance_m);
	reach = 1.0-UV.y;
	shade=0.76+0.13*sin(base.x*1.18+base.z*0.41);
	if (snow) VERTEX.y *= .54;
	float gust = sin(dot(base.xz,vec2(0.17,0.23))+TIME*0.9);
	VERTEX.x += 0.024*gust*reach*reach;
	if (coverage<=0.0) VERTEX = vec3(0.0);
	shading_normal = normalize((VIEW_MATRIX*vec4(normalize(vec3(0.0,1.0,0.22)),0)).xyz);
}
void fragment() {
	vec4 leaf=texture(sprays,UV);
	ALBEDO=leaf.rgb*shade*mix(0.56,0.96,smoothstep(0.02,0.74,reach));
	float mask = fract(52.9829189*fract(dot(floor(FRAGCOORD.xy),vec2(0.06711056,0.00583715))));
	ALPHA=mask<coverage ? leaf.a : 0.0;
	ALPHA_SCISSOR_THRESHOLD=0.36;
	if (snow) ALBEDO=mix(ALBEDO*vec3(.77,.72,.95),vec3(.71,.79,.87),.47+.49*reach);
	NORMAL=shading_normal;
	ROUGHNESS=0.97;
	SPECULAR=0.07;
}
