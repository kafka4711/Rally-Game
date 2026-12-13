shader_type spatial;
render_mode cull_disabled,depth_draw_never,shadows_disabled,skip_vertex_transform;
uniform float clock;
varying vec4 tint;
varying float mist;
varying float seed;

void vertex() {
	float t = max(0.,clock-INSTANCE_CUSTOM.x);
	float power = INSTANCE_CUSTOM.y;
	float pool = INSTANCE_CUSTOM.z;
	bool mud = INSTANCE_CUSTOM.w<0.;
	vec3 r = fract(vec3(UV2.x,UV2.y*17.,UV2.x*9.31)+abs(INSTANCE_CUSTOM.w)*vec3(.39,.21,.85));
	seed = r.x;
	mist = float(UV2.y<.14);
	bool water = !mud || (pool>.1 && fract(r.z*3.13+r.x)<pool*.68);
	float kick = (.7+2.7*power+2.14*pool)*(.23+.88*r.y);
	if (!water) kick += power*r.y*.98;
	float lift = kick*t-4.905*t*t;
	float age = t/(.38+.58*r.z);
	float fade = max(0.,1.-age);
	vec3 forward = MODEL_MATRIX[2].xyz;
	vec3 side = MODEL_MATRIX[0].xyz;
	vec3 drift = forward*(r.x*2.-(water ? 1.55 : 3.2))*power+side*(.58+3.65*pool+1.95*power)*r.z;
	vec3 center = MODEL_MATRIX[3].xyz+10.5*(drift*t+vec3(0.,.045+lift,0.));
	float size = mix(.005,.033,r.x)*(.70+power+.43*pool)*(water ? .55+.17*pool : 1.25);
	vec2 shape = vec2(size,size*1.35);
	vec3 hue = water ? vec3(.43,.48,.52) : mix(vec3(.025,.010,.003),vec3(.24,.116,.039),r.z);
	float a = (water ? .60 : .95)*smoothstep(-.02,.08,lift+.04)*min(1.,power*2.);
	if (mist>.5) {
		center.y += 10.5*(.11+age*(.54+.7*pool)-lift);
		shape = vec2(1.2,.83)*(.16+1.38*age)*(.64+power+.76*pool);
		hue = water ? vec3(.40,.45,.48) : vec3(.103,.051,.021);
		a = ((mud ? .12 : .061)+.085*pool)*fade*fade*power;
	}
	if (OUTPUT_IS_SRGB) hue = pow(hue,vec3(.4545));
	tint = vec4(hue,a);
	vec3 eye = (VIEW_MATRIX*vec4(center,1.)).xyz;
	vec2 motion = (mat3(VIEW_MATRIX)*(drift+vec3(0.,kick-9.81*t,0.))).xy;
	vec2 dir = normalize(motion+vec2(.0001));
	vec2 local = VERTEX.xy*shape;
	if (mist<.5 && water) local.y *= 1.+length(motion)*.35;
	eye.xy += 10.5*(dir*local.y+vec2(-dir.y,dir.x)*local.x);
	POSITION = a<.002 ? vec4(2.,2.,2.,1.) : PROJECTION_MATRIX*vec4(eye,1.);
	VERTEX = eye;
	NORMAL = vec3(0.,0.,1.);
}
void fragment() {
	vec2 p = UV*2.-1.;
	float d = dot(p,p);
	float edge = smoothstep(.18,.92,1.-d+.13*sin(p.x*11.+seed*21.)*sin(p.y*8.));
	ALPHA = tint.a*mix(edge,max(0.,1.-d)*max(0.,1.-d),mist);
	ALBEDO = tint.rgb;
	ROUGHNESS = .65;
}
