// Weltfeste Kornstruktur auf Straße und Bankett, einschließlich identischer Reflexion am Nahtpunkt.
uniform sampler2D aggregate : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D surface_relief : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D paved_tile : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D paved_relief : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D shoulder_relief : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float half_width = 4.0;

float edge_noise(vec2 p) {
	vec2 cell=floor(p), f=fract(p);
	f=f*f*(3.0-2.0*f);
	vec4 v=vec4(cell.x+cell.y*57.0)+vec4(0.0,1.0,57.0,58.0);
	vec4 n=fract(sin(mod(v,8192.0))*4375.3);
	return mix(mix(n.x,n.y,f.x),mix(n.z,n.w,f.x),f.y);
}
float edge_offset(vec2 p) {
	return (edge_noise(p*0.73)-0.5)*0.63+(edge_noise(p*4.3)-0.5)*0.21;
}
vec3 bank_color(vec2 p,vec3 relief) {
	float mottling = edge_noise(p*1.35);
	vec3 rgb = mix(vec3(0.34,0.294,0.238),vec3(0.51,0.465,0.390),relief.r*0.76+mottling*0.24);
	return OUTPUT_IS_SRGB ? rgb : pow(rgb,vec3(2.2));
}
void road_sample(vec2 p,vec2 road_uv,float edge,float paved,bool markings,out vec3 albedo,out vec3 data) {
	vec2 stone_uv=p*0.235;
	vec3 grain=texture(aggregate,stone_uv).rgb;
	vec3 relief=texture(surface_relief,stone_uv).rgb;
	vec3 fines=texture(aggregate,p*0.83+vec2(0.17,0.61)).rgb;
	float grit=dot(grain,vec3(0.30,0.59,0.11));
	float tracks=1.0-smoothstep(0.14,0.59,abs(abs(road_uv.x-0.18*sin(dot(p,vec2(0.081,0.046))))-0.82));
	vec3 col=vec3(0.475,0.433,0.386)*(0.59+0.91*grit)*(0.58+0.87*grain)*(0.86+0.32*fines);
	col *= (1.0-tracks*0.11)*(0.88+0.12*edge_noise(p*0.022)+0.15*edge_noise(p*0.29));
	if (paved>0.0) {
		vec2 tile=vec2(road_uv.x/(2.0*half_width)+0.5,1.0-road_uv.y/13.33);
		vec3 tarmac_color=texture(paved_tile,tile).rgb;
		vec3 pore=texture(paved_relief,tile).rgb;
		vec3 base=markings ? tarmac_color : vec3(0.245,0.250,0.245)*(0.70+0.56*pore.r+0.10*edge_noise(p*0.47));
		col=mix(col,base*(1.0-tracks*0.07),paved);
		relief=mix(relief,pore,paved);
	}
	albedo=OUTPUT_IS_SRGB ? col : pow(col,vec3(2.2));
	vec3 bank=texture(shoulder_relief,p*0.16).rgb;
	float feather=smoothstep(mix(-1.05,-0.48,paved),0.0,edge);
	albedo=mix(albedo,bank_color(p,bank),feather);
	data=mix(relief,bank,feather);
}

uniform bool raining = false;
uniform float wet_clock = 0.0;
uniform sampler2D hollows : filter_linear, repeat_enable;
uniform vec2 rain_origin = vec2(0.0);
uniform float wet_period = 54.0;

// Wandernde Ringe um zeitlich versetzte Tropfeneinschläge.
vec2 rings(vec2 p,float t) {
	vec2 cell = floor(p);
	float seed = fract(dot(fract(cell * vec2(.1031,.11369)),vec2(23.37,37.71)));
	vec2 delta = fract(p)-.5-.43*(fract(vec2(seed*13.4,seed*29.7))-.5);
	float r = length(delta);
	float age = fract(t+seed);
	float d = r-.30*age;
	return delta/max(r,.001)*sin(108.0*d)*exp(-65.0*abs(d))*(1.0-age);
}

void wet_ground(vec2 meters_local, float lane, float asphalt_mix, vec3 base_normal,
		mat3 view_basis, float seconds, inout vec3 pigment, inout vec3 normal,
		inout float rough, inout float spec) {
	vec2 p = meters_local-rain_origin;
	float hollow = texture(hollows,p/wet_period).r;
	float pool = smoothstep(.605,.78,hollow)*lane;
	float cover = smoothstep(.0,.48,pool);
	vec3 stain = mix(vec3(.48,.39,.31),vec3(.39,.42,.46),asphalt_mix);
	stain = mix(vec3(.73,.76,.76),stain,lane);
	stain *= 1.10-.34*hollow;
	pigment *= OUTPUT_IS_SRGB ? sqrt(stain) : stain;
	vec3 mud = mix(vec3(.075,.049,.028),vec3(.014,.019,.024),asphalt_mix);
	pigment = mix(pigment,OUTPUT_IS_SRGB ? pow(mud,vec3(.4545)) : mud,pool*.83);
	rough = mix(rough,mix(.51,.32,asphalt_mix)-hollow*.17,lane*.92);
	rough = mix(rough,.075,cover);
	spec = mix(.23,.48,lane);
	if (cover>.001) {
		vec2 hit = rings(p*2.7,seconds*1.52)+rings(p.yx*3.1+4.0,seconds*1.22).yx;
		vec3 ripple = view_basis*vec3(hit.x,0.0,hit.y);
		normal = normalize(mix(normal,base_normal,cover*.985)+ripple*.17*cover);
	}
}

uniform bool snow = false;

// Verdichtete Spurrinnen in der Fahrlinie, lockerer Schnee am Rand.
// Dieselbe Senkenkarte wie im Reifenmodell bestimmt die tiefen Stellen.
void snow_ground(vec2 meters_local, float across, float edge, float slope_y,
		vec3 base_normal, inout vec3 pigment, inout vec3 normal, inout float rough,
		inout float spec, inout float occlusion) {
	vec2 p = meters_local-rain_origin;
	float hollow = texture(hollows,p/wet_period).r;
	float depth = smoothstep(.605,.78,hollow);
	float coarse = texture(shoulder_relief,p*.153).r;
	float fine = texture(shoulder_relief,p*1.17).r;
	float wind = edge_noise(p*vec2(.085,.17));
	float lane = 1.-smoothstep(-1.15,.22,edge+.76*(coarse-.5)+.46*(wind-.5));
	float shift = (wind-.5)*.62+(coarse-.5)*.16;
	float path = abs(abs(across+shift)-.83);
	float rut = 1.-smoothstep(.06,.48,path+(fine-.5)*.15);
	float packed = lane*clamp(.34+.23*coarse+.45*rut-.31*depth,.0,.98);
	float cover = smoothstep(.32,.86,slope_y+(coarse-.5)*.22);
	vec3 powder = vec3(.77,.85,.93)*(.81+.16*wind+.11*coarse+.07*fine);
	vec3 ice = vec3(.25,.292,.32)*(.59+.44*coarse+.25*fine);
	vec3 snow_color = mix(powder,ice,packed);
	pigment = mix(pigment,OUTPUT_IS_SRGB ? pow(snow_color,vec3(.4545)) : snow_color,cover*(.985-.13*packed));
	rough = mix(rough,.91-.48*packed,cover);
	spec = mix(spec,.27+.16*packed,cover);
	occlusion = mix(occlusion,1.-.14*packed,cover*.88);
	normal = normalize(mix(normal,base_normal,cover*(.77-.22*packed)));
}
