shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, depth_test_disabled;
#include "res://scripts/dust_density.gdshaderinc"
uniform vec2 ground_slope;
uniform sampler2D camera_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec4 shape;
uniform vec2 evolution;
uniform vec4 soil : source_color = vec4(0.69,0.61,0.50,1.0);
uniform float sky_energy = 1.0;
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
	vec3 world_ray = mat3(INV_VIEW_MATRIX)*eye_ray;
	vec3 ray = along_ground(world_ray,ground_slope);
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
	vec3 ld=along_ground(sun_direction,ground_slope)/shape.xyz*light_step;
	float transmit=1.0;
	vec3 sum=vec3(0.0);
	float phase=0.25/pow(max(0.37,1.22-0.82*dot(world_ray,sun_direction)),1.5);
	for (int i=0;i<12;i++) {
		vec3 p=box_position+ray*(start+(float(i)+0.5)*ds);
		vec3 local=p/shape.xyz;
		float rho=dust_density(local,evolution)*shape.w;
		if (rho<0.004) continue;
		float tau=light_step*shape.w*(dust_density(local+ld*0.36,evolution)*0.74+dust_density(local+ld*1.28,evolution)+dust_density(local+ld*2.45,evolution)*1.3);
		p.y+=dot(ground_slope,p.xz);
		tau+=dot(caster_density,vec3(optical_depth(p,caster_a),optical_depth(p,caster_b),optical_depth(p,caster_c)))*0.68;
		float direct=exp(-0.98*tau*shadow_strength);
		vec3 light=vec3(0.29,0.325,0.39)*sky_energy+sunlight.rgb*sun_energy*(0.78+phase)*direct;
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
