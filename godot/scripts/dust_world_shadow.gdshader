shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, fog_disabled;
#include "res://scripts/dust_density.gdshaderinc"
uniform sampler2D camera_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec3 sun_direction;
uniform int count;
uniform vec3 lower_bound;
uniform vec3 upper_bound;
uniform vec4 origins[32];
uniform vec4 dimensions[32];
uniform vec4 ground_phase[32];

void vertex() {
	POSITION=vec4(VERTEX.xy,1.0,1.0);
}

void fragment() {
	float depth=textureLod(camera_depth,SCREEN_UV,0.0).r;
	if (depth<=0.000001) discard;
	#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		depth=depth*2.0-1.0;
	#endif
	vec4 h=INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.0-1.0,depth,1.0);
	vec3 view=h.xyz/h.w;
	vec3 point=((INV_VIEW_MATRIX*vec4(view,1.0)).xyz-NODE_POSITION_WORLD)/10.5;
	vec3 normal=normalize(cross(dFdx(view),dFdy(view)));
	if (dot(normal,-view)<0.0) normal=-normal;
	float incidence=dot(mat3(INV_VIEW_MATRIX)*normal,sun_direction);
	if (incidence<=0.0) discard;
	// Der Strahl startet am sichtbaren Weltpunkt. Der Werfer darf außerhalb des Kamerabilds liegen.
	vec3 dir=sign(sun_direction+vec3(1e-10))*max(abs(sun_direction),vec3(1e-7));
	vec3 low=(lower_bound-point)/dir;
	vec3 high=(upper_bound-point)/dir;
	vec3 entry=min(low,high), exit_t=max(low,high);
	if (max(max(entry.x,entry.y),max(entry.z,0.0))>min(min(exit_t.x,exit_t.y),exit_t.z)) discard;
	float tau=0.0;
	for (int i=0;i<count;i++) {
		vec4 src=origins[i], dim=dimensions[i], state=ground_phase[i];
		vec3 o=along_ground(point-src.xyz,state.xy)/dim.xyz;
		vec3 d=along_ground(sun_direction,state.xy)/dim.xyz;
		float a=dot(d,d);
		float b=dot(o,d);
		float disc=b*b-a*(dot(o,o)-1.0);
		if (disc<=0.0) continue;
		float half_chord=sqrt(disc);
		float begin=max(0.0,(-b-half_chord)/a);
		float end=(-b+half_chord)/a;
		if (end<=begin) continue;
		float ds=(end-begin)/6.0;
		for (int j=0;j<6;j++) {
			tau+=ds*src.w*dust_density(o+d*(begin+(float(j)+0.5)*ds),state.zw);
		}
		if (tau>8.0) break;
	}
	// Das diffuse Himmelslicht bleibt auch im Kernschatten erhalten.
	float shadow=(1.0-exp(-0.69*tau))*0.64*smoothstep(0.0,0.45,incidence);
	if (shadow<0.001) discard;
	ALBEDO=vec3(0.0);
	ALPHA=shadow;
}
