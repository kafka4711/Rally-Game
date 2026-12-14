shader_type spatial;
render_mode skip_vertex_transform;

// Stabile Streuung je Dreieck und Gestein, identisch in Tiefen-, Licht- und Schattenpass.
vec3 random3(vec2 key) {
	vec3 p = fract(vec3(key.xyx)*vec3(0.1031,0.1030,0.0973));
	p += dot(p,p.yxz+33.33);
	return fract((p.xxy+p.yzz)*p.zyx);
}
uniform sampler2D grain : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
varying vec2 mineral_uv;
varying flat vec3 mineral;
varying float elevation;

uniform bool snow = false;

void vertex() {
	vec3 sample_a = random3(vec2(UV.x,INSTANCE_CUSTOM.x*809.0));
	vec3 sample_b = random3(vec2(UV.x+40.0,INSTANCE_CUSTOM.x*733.0));
	vec2 bary = sample_a.xy;
	if (bary.x+bary.y>1.0) bary = 1.0-bary;
	vec3 center = MODEL_MATRIX[3].xyz + MODEL_MATRIX[0].xyz*bary.x + MODEL_MATRIX[2].xyz*bary.y;
	vec3 up = normalize(MODEL_MATRIX[1].xyz);
	vec3 across = normalize(cross(up,vec3(0.0,0.0,1.0)));
	vec3 along = cross(across,up);
	float az = TAU*sample_b.x;
	vec3 x_dir = across*cos(az)+along*sin(az);
	vec3 z_dir = cross(x_dir,up);
	float radius = (0.019+0.060*sample_a.z*sample_a.z) * mix(1.0,1.58,INSTANCE_CUSTOM.y);
	float range_m = length(center-MAIN_CAM_INV_VIEW_MATRIX[3].xyz)/10.5;
	float scale = 10.5*radius*(1.0-smoothstep(26.0,48.0,range_m));
	// In Ablagerungen liegen gröbere, in den Zwischenräumen kleinere Körner.
	vec2 m = center.xz/10.5;
	float deposit = sin(dot(m,vec2(0.82,0.54))+sin(m.y*1.35))*cos(m.y*0.74-m.x*0.41);
	scale *= 0.89+0.27*deposit;
	vec3 world = center + scale*(x_dir*VERTEX.x + up*VERTEX.y*(0.63+0.54*sample_b.z) + z_dir*VERTEX.z*(0.48+0.46*sample_b.y));
	elevation = VERTEX.y;
	mineral_uv = (world.xz+world.y*vec2(0.38,0.51))*(0.41/10.5);
	if (snow) world.y -= .35;
	VERTEX = (VIEW_MATRIX*vec4(world,1.0)).xyz;
	NORMAL = mat3(VIEW_MATRIX)*up;
	mineral = mix(vec3(0.073,0.055,0.041),vec3(0.35,0.29,0.22),sample_b.z);
	mineral = mix(mineral,mineral.bgr*vec3(0.86,0.91,0.92),smoothstep(0.54,0.88,sample_a.y)*0.63);
}

void fragment() {
	vec3 facet = normalize(cross(dFdx(VERTEX),dFdy(VERTEX)));
	if (dot(facet,VIEW)<0.0) facet = -facet;
	NORMAL = facet;
	vec3 crystal = texture(grain,mineral_uv).rgb;
	vec3 color = mineral*(0.72+0.87*crystal)*mix(0.60,1.0,smoothstep(-0.10,0.45,elevation));
	ALBEDO = OUTPUT_IS_SRGB ? pow(color,vec3(1.0/2.2)) : color;
	if (snow) ALBEDO = mix(ALBEDO,vec3(.66,.73,.79),smoothstep(-.4,.51,elevation));
	ROUGHNESS = 0.87;
	SPECULAR = 0.21;
}
