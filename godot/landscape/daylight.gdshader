shader_type sky;
uniform bool overcast = false;
uniform bool twilight = false;
uniform vec3 sun_direction = vec3(1.0,0.0,0.0);

float hash(vec2 p) {
	vec3 v = fract(vec3(p.xyx)*0.1031);
	v += dot(v,v.yzx+33.33);
	return fract((v.x+v.y)*v.z);
}
float noise2(vec2 xy) {
	vec2 i=floor(xy),f=fract(xy);
	f=f*f*(3.0-2.0*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1)),f.x),f.y);
}
float clouds(vec2 p) {
	mat2 turn=mat2(vec2(1.62,1.18),vec2(-1.18,1.62));
	float sum=0.0,w=0.52;
	for(int i=0;i<5;i++){
		sum+=w*noise2(p); p=turn*p+vec2(11.9,5.2); w*=0.5;
	}
	return sum;
}
void sky() {
	vec3 ray=EYEDIR;
	float up=max(ray.y,0.0);
	vec3 blue=mix(vec3(0.81,0.86,0.89),vec3(0.19,0.43,0.69),pow(up,0.48));
	vec2 p=ray.xz/(up+0.095)*1.48;
	float mass=clouds(p);
	float layer=smoothstep(0.445,0.635,mass)*smoothstep(0.0,0.09,up);
	float lit=clamp(0.59+3.1*(mass-clouds(p+vec2(-0.15,0.10))),0.0,1.0);
	vec3 cloud=mix(vec3(0.61,0.67,0.74),vec3(1.0,0.975,0.91),lit);
	vec3 color=mix(blue,cloud,layer);
	if (twilight) {
		float separation = length(ray-sun_direction);
		float west = exp(-1.65*separation*separation);
		vec3 horizon = mix(vec3(0.55,0.42,0.53),vec3(1.0,0.53,0.24),west);
		vec3 zenith = vec3(0.062,0.103,0.245);
		vec3 dusk = mix(zenith,vec3(0.29,0.31,0.55),exp(-3.6*up));
		dusk = mix(dusk,horizon,exp(-9.0*up));
		float halo = exp(-6.5*separation);
		dusk += vec3(1.0,0.59,0.19)*(halo+2.6*(1.0-smoothstep(0.009,0.012,separation)));
		vec3 cloud_dusk = mix(vec3(0.16,0.14,0.25),vec3(0.94,0.45,0.31),lit*(0.17+0.83*west));
		color = mix(dusk,cloud_dusk,layer*0.94);
	}
	if (overcast) {
		float low = clouds(p*.72+vec2(2.4,-3.1));
		float thickness = smoothstep(.27,.76,.58*mass+.42*low);
		vec3 bank = mix(vec3(.68,.72,.76),vec3(.21,.25,.30),thickness);
		bank += (lit-.55)*.17;
		color = mix(vec3(.64,.68,.72),bank,smoothstep(.035,.38,up));
		if (twilight) color *= vec3(.43,.45,.54);
	}
	#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	COLOR=color;
#else
	COLOR=pow(color,vec3(2.2));
#endif
}
