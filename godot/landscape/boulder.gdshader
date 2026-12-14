shader_type spatial;
uniform sampler2D mineral : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 point_m;
varying vec3 axis;
uniform bool snow = false;

void vertex(){
	point_m=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz/10.5;
	axis=abs(normalize(MODEL_NORMAL_MATRIX*NORMAL));
}
void fragment(){
	vec3 w=pow(axis,vec3(4.0));
	w/=max(dot(w,vec3(1)),0.001);
	vec3 grain=texture(mineral,point_m.yz*0.47).rgb*w.x+texture(mineral,point_m.zx*0.47).rgb*w.y+texture(mineral,point_m.xy*0.47).rgb*w.z;
	float seam=abs(sin(dot(point_m,vec3(0.83,1.71,0.31)) + 1.8*sin(point_m.x*0.57+point_m.z*0.31)));
	vec3 granite=mix(grain,vec3(dot(grain,vec3(0.3,0.59,0.11))),0.45);
	ALBEDO=granite*COLOR.rgb*vec3(0.94,0.94,0.93)*(0.86+0.14*smoothstep(0.04,0.27,seam));
	if (snow) {
		float top = dot(NORMAL,VIEW_MATRIX[1].xyz);
		ALBEDO=mix(ALBEDO,vec3(.76,.83,.92)*(.83+.28*grain.r),smoothstep(.06,.53,top+.19*grain.g));
	}
	ROUGHNESS=0.86;
	SPECULAR=0.22;
}
