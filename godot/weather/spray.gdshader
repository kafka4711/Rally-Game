shader_type spatial;
render_mode specular_disabled, cull_disabled,depth_draw_never,shadows_disabled,skip_vertex_transform;
uniform float clock;
uniform bool snow;
varying vec4 tint;
varying float mist;
varying float seed;

void vertex() {
	float t = max(0.,clock-INSTANCE_CUSTOM.x);
	float power = INSTANCE_CUSTOM.y;
	float pool = INSTANCE_CUSTOM.z;
	bool mud = !snow && INSTANCE_CUSTOM.w<0.;
	if (snow) pool = .32+.55*pool;
	vec3 r = fract(vec3(UV2.x,UV2.y*17.,UV2.x*9.31)+abs(INSTANCE_CUSTOM.w)*vec3(.39,.21,.85));
	seed = r.x;
	// Ein Teil der Tröpfchen bleibt als feiner Nebel in der Wirbelschleppe.
	mist = float(UV2.y<.24);
	bool water = !mud || (pool>.1 && fract(r.z*3.13+r.x)<pool*.43);
	float kick = (.55+power*(water ? 3.8 : 4.65)+pool*2.85)*(.26+.82*r.y);
	float lift = kick*t-4.905*t*t;
	float age = t/(.55+.55*r.z);
	float fade = max(0.,1.-age);
	vec3 forward = MODEL_MATRIX[2].xyz;
	vec3 side = MODEL_MATRIX[0].xyz;
	vec3 drift = forward*(r.x*3.-(water ? 1.65 : 4.2))*power
		+side*(.35+4.8*pool+2.65*power)*(.18+.82*r.z);
	vec3 center = MODEL_MATRIX[3].xyz+10.5*(drift*t+vec3(0.,.045+lift,0.));
	float size = mix(.007,.035,r.x)*(.70+power+.43*pool)*(water ? .55+.17*pool : 1.24);
	vec2 shape = vec2(size,size*1.35);
	vec3 hue = water ? vec3(.54,.59,.63) : mix(vec3(.025,.010,.003),vec3(.21,.105,.043),r.z);
	float a = (water ? .60 : .95)*smoothstep(-.02,.08,lift+.04)*min(1.,power*2.);
	if (mist>.5) {
		// Feiner Sprühnebel bremst in der Luft ab. Tiefes Wasser schießt höher.
		float flow = 1.-exp(-3.1*t);
		float plume = (.23+.94*power+1.67*pool)*(.18+.82*r.y);
		center = MODEL_MATRIX[3].xyz+10.5*(drift*flow*.35+vec3(0.,.13+flow*plume,0.));
		shape = vec2(1.43,1.14)*(.29+1.35*age)*(.66+power+.55*pool);
		hue = water ? vec3(.49,.50,.51) : mix(vec3(.066,.031,.013),vec3(.23,.144,.075),r.x);
		a = (4.8+1.7*age)*((mud ? .141 : .098)+.070*pool)*fade*fade*power;
	}
	if (snow) {
		hue = mix(vec3(.56,.65,.76),vec3(.93,.97,1.),r.y);
		a *= mist>.5 ? .96 : 1.3;
		shape *= mist>.5 ? 1.04 : 1.8;
	}
	if (OUTPUT_IS_SRGB) hue = pow(hue,vec3(.4545));
	vec3 eye = (VIEW_MATRIX*vec4(center,1.)).xyz;
	// Bei Verfolger- und Filmkamera den Blick durch die nahe Gischt freihalten.
	a *= smoothstep(.7,3.8,-eye.z/10.5);
	tint = vec4(hue,a);
	vec2 motion = (mat3(VIEW_MATRIX)*(drift+vec3(0.,kick-9.81*t,0.))).xy;
	vec2 dir = normalize(motion+vec2(.0001));
	vec2 local = VERTEX.xy*shape;
	if (mist<.5 && water && !snow) local.y *= 1.+length(motion)*.35;
	eye.xy += 10.5*(dir*local.y+vec2(-dir.y,dir.x)*local.x);
	POSITION = a<.002 ? vec4(2.,2.,2.,1.) : PROJECTION_MATRIX*vec4(eye,1.);
	VERTEX = eye;
	NORMAL = vec3(0.,0.,1.);
}
void fragment() {
	vec2 p = UV*2.-1.;
	float d = dot(p,p);
	float turbulence = sin(p.x*11.+seed*21.)*sin(p.y*8.+seed*7.);
	float vapor = clamp(1.-d+.12*turbulence,0.,1.);
	float edge = smoothstep(.18,.92,vapor);
	ALPHA = min(.98,tint.a*mix(edge,vapor*vapor*(.78+.22*turbulence),mist));
	ALBEDO = tint.rgb;
	ROUGHNESS = .65;
}
