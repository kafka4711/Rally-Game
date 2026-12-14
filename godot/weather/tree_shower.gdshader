shader_type spatial;
render_mode cull_disabled,depth_draw_never,shadows_disabled,skip_vertex_transform,specular_disabled;

uniform float clock;
varying flat vec4 tint;
varying flat float softness;

void vertex() {
	float age = clock-INSTANCE_CUSTOM.x;
	float force = INSTANCE_CUSTOM.y;
	float kind = INSTANCE_CUSTOM.z;
	bool snow = INSTANCE_CUSTOM.w>.5;
	float height = MODEL_MATRIX[1].y/10.5;
	vec4 r = COLOR;
	float delay = .04+.32*r.z*r.z;
	float t = max(0.,age-delay);
	// Die Fichte trägt Äste fast bis zum Boden, die Kiefer vor allem weiter oben.
	float base = kind<.5 ? .155 : (kind<1.5 ? .35 : .235);
	float level = mix(base,.98,r.x);
	float spread = .025+.195*pow(1.-r.x,.74);
	if (kind>.5) spread *= .56+.74*sin(PI*pow(r.x,.72));
	float angle = TAU*r.y;
	vec2 outward = vec2(cos(angle),sin(angle));
	bool powder = snow && UV2.x<.085;
	float speed = (.15+force*(snow ? 1.6 : .77))*(.35+r.w);
	vec2 offset = outward*(height*spread*(.43+.75*UV2.y)+speed*t);
	offset += vec2(.71,-.32)*t*(powder ? 1.5 : .6);
	float lift = snow ? speed*(r.z-.38) : -1.6;
	float fall = lift*t-4.905*t*t;
	if (powder) fall *= .48;
	float y = height*level+fall;
	float above = y-dot(offset,vec2(MODEL_MATRIX[0].y,MODEL_MATRIX[2].y));
	vec3 world = MODEL_MATRIX[3].xyz+vec3(offset.x,y,offset.y)*10.5;
	vec3 eye = (VIEW_MATRIX*vec4(world,1.)).xyz;
	float alpha = smoothstep(0.,.065,t)*smoothstep(0.,.28,above)*(1.-smoothstep(2.6,3.15,age));
	alpha *= smoothstep(.3,1.3,-eye.z/10.5);
	vec2 size = vec2(.021+.024*r.w,.13+.38*t);
	vec3 col = vec3(.78,.89,.98);
	if (snow) {
		col = mix(vec3(.63,.74,.87),vec3(.99),r.w);
		size = vec2(.032+.116*r.w*r.w)*(.56+.6*force)*vec2(.84+UV2.y*.48,1.+.42*t);
		if (powder) {
			size = vec2(1.,.86)*(.48+1.98*t);
			alpha *= .46*force*(1.-smoothstep(.2,1.58,t));
		}
	} else {
		alpha *= .71;
		size.y = min(size.y,.39);
	}
	softness = powder ? 1. : 0.;
	vec2 dir = normalize((mat3(VIEW_MATRIX)*vec3(outward.x*speed,lift-9.81*t,outward.y*speed)).xy+vec2(.0001));
	vec2 local = size*VERTEX.xy;
	eye.xy += 10.5*(dir*local.y+vec2(-dir.y,dir.x)*local.x);
	tint = vec4(OUTPUT_IS_SRGB ? pow(col,vec3(.4545)) : col,alpha);
	bool hidden = alpha<.002 || UV2.x>(snow ? .14+.86*force : .28+.68*force);
	POSITION = hidden ? vec4(2.,2.,2.,1.) : PROJECTION_MATRIX*vec4(eye,1.);
	VERTEX = eye;
	NORMAL = vec3(0.,0.,1.);
}

void fragment() {
	vec2 p = UV*2.-1.;
	float d = max(0.,1.-dot(p,p));
	ALPHA = tint.a*mix(smoothstep(.04,.65,d),d*d,softness);
	ALBEDO = tint.rgb;
	ROUGHNESS = .78;
}
