shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform sampler2D volume_atlas : repeat_disable, filter_linear_mipmap;
uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform float plume_clock = 0.0;
uniform float sky_energy = 1.0;
uniform vec3 sun_direction = vec3(0.35,0.76,0.55);
uniform vec4 sunlight : source_color = vec4(1.0,0.94,0.85,1.0);
uniform float sun_energy = 1.0;
varying flat vec4 plume;
varying flat vec3 view_light;
varying flat float depth_feather;
varying flat float phase_light;
varying flat float sky_fill;

void vertex() {
	float age=mod(plume_clock-INSTANCE_CUSTOM.x+16.0,16.0);
	float seed=fract(INSTANCE_CUSTOM.y);
	float layer=floor(INSTANCE_CUSTOM.y);
	float t=age/max(INSTANCE_CUSTOM.z,0.01);
	bool coarse=layer<0.5;
	bool smoke=layer>1.5;
	float drag=coarse ? 2.8 : 1.55+0.62*seed;
	float size_m=(coarse ? 0.30 : 0.67)+sqrt(age)*(coarse ? 1.02 : (smoke ? 1.58 : 2.24))+age*(smoke ? 0.90 : 1.22);
	size_m *= 0.83+0.38*seed;
	vec3 center=MODEL_MATRIX[3].xyz;
	vec3 travel=normalize(vec3(MODEL_MATRIX[0].x,0.0,MODEL_MATRIX[0].z));
	float wind=0.76+0.22*sin(dot(center.xz,vec2(0.002,0.003)));
	vec3 shift=travel*INSTANCE_CUSTOM.w*(1.0-exp(-age*drag))/drag;
	shift.xz+=vec2(0.79+0.60*seed,0.11+0.54*seed)*wind*age*(1.0+0.28*age);
	float lift=smoke ? 0.17+0.89*age+0.26*sin(age*2.7+seed*3.0)*min(age,1.0) : (coarse ? 0.04+0.23*sin(clamp(t,0.0,1.0)*PI) : 0.13+(0.16+0.12*seed)*age);
	shift.y+=lift;
	shift.xz+=vec2(travel.z,-travel.x)*(sin(age*2.7+seed*6.28)-sin(seed*6.28))*age*0.26;
	vec2 slope=MODEL_MATRIX[0].xz*MODEL_MATRIX[0].y+MODEL_MATRIX[2].xz*MODEL_MATRIX[2].y;
	if (!smoke) shift.y+=dot(shift.xz,slope);
	depth_feather=smoke ? max(0.45,size_m*2.5) : max(0.16,size_m*0.42);
	MODELVIEW_MATRIX=mat4(vec4(1,0,0,0),vec4(0,1,0,0),vec4(0,0,1,0),VIEW_MATRIX*vec4(center+shift*10.5,1.0));
	float angle=(seed-0.5)*4.0+(seed-0.5)*0.82*age;
	vec2 cs=vec2(cos(angle),sin(angle));
	mat2 spin=mat2(vec2(cs.x,cs.y),vec2(-cs.y,cs.x));
	VERTEX.xy=spin*VERTEX.xy;
	VERTEX.xy *= size_m*10.5*vec2(coarse ? 1.22 : 1.05,coarse ? 0.64 : 1.0);
	float near_fade=smoothstep(0.12,0.70,-MODELVIEW_MATRIX[3].z/(size_m*10.5));
	if (t>=1.0 || COLOR.a<0.001 || near_fade<=0.001) VERTEX.xy=vec2(0.0);
	plume=vec4(clamp(t,0.0,1.0),min(3.0,floor(seed*4.0)),size_m,near_fade);
	sky_fill = smoke ? 1.0 : mix(0.64+0.18*seed,1.1,smoothstep(0.04,0.65,t));
	vec3 light=mat3(VIEW_MATRIX)*sun_direction;
	view_light=vec3(transpose(spin)*light.xy,light.z);
	float cos_theta=dot(normalize(-MODELVIEW_MATRIX[3].xyz),light);
	phase_light=0.15/pow(max(0.32,1.20+0.88*cos_theta),1.5);
}
void fragment() {
	vec2 q=clamp(UV,vec2(0.005),vec2(0.995));
	float phase=plume.x*7.0;
	vec2 atlas_uv=(vec2(floor(phase),plume.y)+q)/vec2(8,4);
	vec3 density=mix(texture(volume_atlas,atlas_uv).rgb,texture(volume_atlas,atlas_uv+vec2(step(floor(phase),6.0)/8.0,0)).rgb,fract(phase));
	if (density.r<0.008) discard;
	// Weicher Kontakt mit Straße, Böschung und Fahrzeug aus der tatsächlichen Kameratiefe.
	float depth=textureLod(scene_depth,SCREEN_UV,0.0).r;
	#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		depth=depth*2.0-1.0;
	#endif
	vec4 h=INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.0-1.0,depth,1.0);
	float separation=VERTEX.z-h.z/h.w;
	float soft=smoothstep(0.0,depth_feather,separation);
	vec2 n=density.gb*2.0-1.0;
	// Vorintegrierte Dichte und Oberflächennormale approximieren die Lichtstreuung.
	vec3 puff_normal=normalize(vec3(n*0.82,0.68));
	float lit=clamp(dot(puff_normal,view_light)*0.5+0.5,0.0,1.0);
	float transmission=exp(-2.3*density.r*(1.0-lit));
	vec3 sky=vec3(0.45,0.49,0.55);
	vec3 irradiance=sky*sky_fill*sky_energy+sunlight.rgb*sun_energy*(0.19+0.54*lit+phase_light)*transmission;
	ALBEDO=COLOR.rgb*irradiance;
	float envelope=smoothstep(0.0,0.038,plume.x)*(1.0-smoothstep(0.34,1.0,plume.x));
	ALPHA=density.r*(0.62+0.38*density.r)*COLOR.a*envelope*soft*plume.w;
}
