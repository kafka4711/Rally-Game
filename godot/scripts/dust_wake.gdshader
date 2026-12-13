shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, depth_test_disabled;
uniform sampler3D cells : repeat_enable, filter_linear;
uniform sampler2D camera_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec4 shape;
uniform vec2 evolution;
uniform vec4 soil : source_color = vec4(0.69,0.61,0.50,1.0);
uniform vec3 sun_direction = vec3(0,1,0);
uniform vec4 sunlight : source_color = vec4(1.0);
uniform float sun_energy = 1.0;
uniform vec4 caster_a;
uniform vec4 caster_b;
uniform vec4 caster_c;
uniform vec3 caster_density;
uniform float shadow_strength = 1.0;
varying vec3 box_position;

void vertex() {
	box_position = VERTEX*shape.xyz;
}

// Dieselbe bewegte Dichte wird entlang des Blickstrahls und auf dem Weg zur Sonne ausgewertet.
float medium(vec3 q) {
	float r = dot(q,q);
	if (r>=1.0) return 0.0;
	vec3 uv=q*0.52+vec3(evolution.x*2.7,evolution.x*1.3-evolution.y*0.045,evolution.x*3.1);
	vec2 noise = textureLod(cells,uv,0.0).rg;
	vec2 detail = textureLod(cells,uv*2.36+vec3(0.13,0.27,evolution.y*0.022),0.0).rg;
	float boundary = 0.30+noise.r*0.51+noise.g*0.15+detail.r*0.11-(1.0-detail.g)*0.08;
	return smoothstep(-0.09,0.26,boundary-r)*(0.23+0.61*noise.r+0.32*noise.g+0.21*detail.r);
}

// Integriert ein parabolisches Dichteprofil von der Probe aus in Richtung Sonne.
float optical_depth(vec3 p, vec4 sphere) {
	if (sphere.w<=0.0) return 0.0;
	vec3 d=sphere.xyz-p;
	float along=dot(d,sun_direction);
	float rr=sphere.w*sphere.w;
	float h2=rr-dot(d,d)+along*along;
	if (h2<=0.0) return 0.0;
	float h=sqrt(h2);
	float lo=clamp(-along,-h,h);
	return ((h-lo)*h2-(h*h*h-lo*lo*lo)/3.0)/rr;
}

void fragment() {
	vec3 eye_ray = PROJECTION_MATRIX[3].w>0.5 ? vec3(0,0,-1) : normalize(VERTEX);
	vec3 ray = mat3(INV_VIEW_MATRIX)*eye_ray;
	vec3 q = box_position/shape.xyz;
	vec3 rd = ray/shape.xyz;
	float a = dot(rd,rd);
	float b = dot(q,rd);
	float disc = b*b-a*(dot(q,q)-1.0);
	if (disc<=0.0) discard;
	float start = max((-b-sqrt(disc))/a,-VERTEX.z/eye_ray.z/10.5);
	float stop = (-b+sqrt(disc))/a;
	float z = textureLod(camera_depth,SCREEN_UV,0.0).r;
	#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		z = z*2.0-1.0;
	#endif
	vec4 h=INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.0-1.0,z,1.0);
	if (abs(h.w)>0.0000001) stop=min(stop,(h.z/h.w-VERTEX.z)/eye_ray.z/10.5);
	if (stop<=start || shape.w<0.003) discard;
	float ds=(stop-start)/12.0;
	float light_step=shape.y*0.47;
	vec3 ld=sun_direction/shape.xyz*light_step;
	float transmit=1.0;
	vec3 sum=vec3(0.0);
	float phase=0.25/pow(max(0.37,1.22-0.82*dot(ray,sun_direction)),1.5);
	for (int i=0;i<12;i++) {
		vec3 p=box_position+ray*(start+(float(i)+0.5)*ds);
		vec3 local=p/shape.xyz;
		float rho=medium(local)*shape.w;
		if (rho<0.004) continue;
		float tau=light_step*shape.w*(medium(local+ld*0.36)*0.74+medium(local+ld*1.28)+medium(local+ld*2.45)*1.3);
		tau+=dot(caster_density,vec3(optical_depth(p,caster_a),optical_depth(p,caster_b),optical_depth(p,caster_c)))*0.68;
		float direct=exp(-0.98*tau*shadow_strength);
		vec3 light=vec3(0.29,0.325,0.39)+sunlight.rgb*sun_energy*(0.78+phase)*direct;
		float opacity=1.0-exp(-ds*rho*0.92);
		sum+=transmit*opacity*light;
		transmit*=1.0-opacity;
		if (transmit<0.02) break;
	}
	float alpha=1.0-transmit;
	if (alpha<0.003) discard;
	ALBEDO=soil.rgb*sum/alpha;
	ALPHA=alpha;
}
