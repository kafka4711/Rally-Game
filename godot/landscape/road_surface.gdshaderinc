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
