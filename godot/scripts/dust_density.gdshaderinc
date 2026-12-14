// Blickstrahl und Sonnenstrahl benutzen dasselbe Dichtefeld. Die Fahrfläche liegt bei q.y = -0.14.
uniform sampler3D cells : repeat_enable, filter_linear;

float dust_density(vec3 q, vec2 evolution) {
	float h = q.y+0.14;
	float r = dot(q,q);
	if (r>=1.0 || h<=-0.18) return 0.0;
	vec3 uv=q*0.52+vec3(evolution.x*2.7,evolution.x*1.3-evolution.y*0.045,evolution.x*3.1);
	vec2 noise=textureLod(cells,uv,0.0).rg;
	vec2 detail=textureLod(cells,uv*2.36+vec3(0.13,0.27,evolution.y*0.022),0.0).rg;
	float boundary=0.36+noise.r*0.47+noise.g*0.14+detail.r*0.11-(1.0-detail.g)*0.07;
	float taper=dot(q.xz,q.xz)*0.38*smoothstep(0.0,0.9,h);
	float core=smoothstep(-0.09,0.24,boundary-r-taper);
	float settled=mix(1.48,0.76,smoothstep(0.04,0.91,h))*smoothstep(-0.18,-0.05,h);
	return core*settled*(0.30+0.58*noise.r+0.32*noise.g+0.20*detail.r);
}

vec3 along_ground(vec3 p,vec2 slope) {
	return vec3(p.x,p.y-dot(slope,p.xz),p.z);
}
