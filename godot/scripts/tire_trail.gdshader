shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha;
uniform sampler2D grit : repeat_enable, filter_linear_mipmap;
uniform sampler2D aggregate : repeat_enable, filter_linear_mipmap_anisotropic;
varying vec2 world_m;
varying float pressure;
varying float travel;
varying flat float surface;

void vertex() {
	vec3 axis = MODEL_MATRIX[0].xyz;
	vec3 lateral = MODEL_MATRIX[2].xyz + UV.x*(MODEL_MATRIX[1].xyz-vec3(0,1,0));
	vec3 center = MODEL_MATRIX[3].xyz+axis*UV.x;
	vec2 ground = (center.xz+lateral.xz*UV.y)/10.5;
	float loose = step(0.5,INSTANCE_CUSTOM.w);
	float waviness = sin(dot(ground,vec2(16.7,5.3)))+0.58*sin(dot(ground,vec2(-7.3,28.5)));
	vec3 p = center+lateral*UV.y*(1.0+0.105*loose*waviness);
	world_m = p.xz/10.5;
	pressure = mix(INSTANCE_CUSTOM.y,INSTANCE_CUSTOM.z,UV.x);
	travel = INSTANCE_CUSTOM.x+UV.x*length(axis)/10.5;
	surface = INSTANCE_CUSTOM.w;
	float grains = textureLod(grit,world_m*1.39,1.0).r;
	float ridge = max(0.0,1.0-abs(abs(UV.y)-0.72)*5.5);
	float irregular = 0.48+0.22*waviness+0.51*grains;
	float height = surface < 0.5 ? 0.0 : (0.004+0.042*pressure)*ridge*irregular;
	p.y += (0.004+height)*10.5;
	VERTEX = p;
	MODELVIEW_MATRIX = VIEW_MATRIX;
}

void fragment() {
	float u = UV.y;
	float v = abs(u);
	float grain = texture(grit,world_m*1.39).r;
	float edge = 1.0-smoothstep(0.71+0.19*grain,1.0,v);
	if (edge<0.015) discard;
	// Versetzte Stollen auf jedem halben Reifen. Bei starkem Schlupf verschmiert der Abdruck.
	float pitch = travel*12.5-v*0.68+step(0.0,u)*0.46;
	float contrast = 1.0-smoothstep(0.20,0.65,fwidth(pitch));
	float lug = smoothstep(0.15,0.78,cos(pitch*6.28318)*0.5+0.5)*contrast;
	float tread = lug*(1.0-pressure*0.83)*(1.0-smoothstep(0.40,0.65,v));
	float crest = max(0.0,1.0-abs(v-0.72)*5.5);
	vec3 coarse = texture(aggregate,world_m*0.235).rgb;
	vec3 fines = texture(aggregate,world_m*0.83+vec2(0.17,0.61)).rgb;
	float grey = dot(coarse,vec3(0.30,0.59,0.11));
	vec3 soil = vec3(0.475,0.433,0.386)*(0.59+0.91*grey)*(0.58+0.87*coarse)*(0.86+0.32*fines);
	soil *= (0.89-0.17*pressure-0.18*tread+0.24*crest)*(0.82+0.35*grain);
	if (surface>1.5) soil *= vec3(0.80,0.85,0.63);
	vec3 col = surface<0.5 ? vec3(0.086,0.083,0.079)*(0.74+0.55*grain) : soil;
	if (surface>2.5) {
		col = mix(vec3(.48,.54,.59),vec3(.94,.97,.99),crest);
		col *= .94+.12*grain-.23*tread-.10*pressure;
	}
	ALBEDO = OUTPUT_IS_SRGB ? col : pow(col,vec3(2.2));
	vec3 n = normalize(cross(dFdx(VERTEX),dFdy(VERTEX)));
	NORMAL = dot(n,VIEW)<0.0 ? -n : n;
	ROUGHNESS = surface<0.5 ? 0.84 : 0.96;
	SPECULAR = 0.16;
	float grooves = 0.5+0.5*cos(u*34.0+1.6*grain);
	float rubber = 0.48+0.56*grain+0.16*grooves+0.18*lug*(1.0-pressure);
	float opacity = surface<0.5 ? (0.18+0.52*pressure)*rubber
		: mix(0.28+0.42*pressure+0.23*tread,1.0,crest);
	if (surface>2.5) opacity = .77+.21*tread;
	ALPHA = clamp(edge*opacity,0.0,1.0);
}
