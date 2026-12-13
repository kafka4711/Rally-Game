shader_type spatial;
// Alle Winkel hängen an der Simulationszeit. So friert die Menge in der Pause ein.
uniform vec3 jackets[12];
uniform vec3 denim[5];
uniform vec3 faces[6];

mat2 turn(float a) {
	float c = cos(a), s = sin(a);
	return mat2(vec2(c,s),vec2(-s,c));
}
void vertex() {
	int joint = int(UV.x+0.5);
	float side = UV.y;
	int seed = int(INSTANCE_CUSTOM.w+0.5);
	int fabric = int(UV2.x+0.5);
	vec3 dye = vec3(1.0);
	if (fabric == 1) dye = jackets[seed%12];
	if (fabric == 2) dye = denim[(seed/12)%5];
	if (fabric == 3) dye = faces[(seed/60)%6];
	vec3 tint = COLOR.rgb*dye;
	COLOR.rgb = OUTPUT_IS_SRGB ? tint : pow(tint,vec3(2.2));

	float phase = INSTANCE_CUSTOM.x;
	float cheer = INSTANCE_CUSTOM.y;
	float step_phase = INSTANCE_CUSTOM.z;
	float leap = step_phase > 0.0 ? sin(PI*step_phase) : 0.0;
	float walk = step_phase < 0.0 ? sin(-step_phase) : 0.0;
	float wave = sin(phase);
	vec3 p = VERTEX;
	vec3 n = NORMAL;
	// Bindepose in Metern. Lokales +X ist die Blickrichtung.
	if (joint == 5 || joint == 6) {
		float stride = side*(walk*0.43+leap*0.63);
		if (joint == 6) {
			mat2 knee = turn(-0.09-0.18*max(0.0,-side*walk)-leap*(0.78+side*0.31));
			p.xy = knee*(p.xy-vec2(0.019,0.493))+vec2(0.019,0.493);
			n.xy = knee*n.xy;
		}
		mat2 leg = turn(0.045+stride+0.37*leap);
		p.xy = leg*(p.xy-vec2(0.0,0.90))+vec2(0.0,0.90);
		n.xy = leg*n.xy;
	} else if (joint > 0) {
		if (joint == 2) {
			mat2 neck = turn(0.12*sin(phase*0.4)-0.07*cheer);
			p.xz = neck*p.xz;
			n.xz = neck*n.xz;
		}
		if (joint == 3 || joint == 4) {
			float both = float(seed%5 == 0);
			float preferred = seed%2 == 0 ? -1.0 : 1.0;
			float pulse = 0.5+0.5*sin(phase*0.4+float(seed));
			float raise = cheer*(side == preferred ? 0.68+0.32*pulse : mix(0.13,both,0.86));
			if (seed%7 == 0) raise *= 0.28;
			float bend = float((seed/3)%4)*0.13;
			float beat = sin(phase+side*0.75);
			if (joint == 4) {
				mat2 elbow = turn(0.35+bend+raise*(0.86+0.33*beat)+0.72*leap);
				p.xy = elbow*(p.xy-vec2(0.0,1.115))+vec2(0.0,1.115);
				n.xy = elbow*n.xy;
			}
			vec3 socket = vec3(0,1.425,side*0.218);
			p -= socket;
			mat2 spread = turn(-side*(0.105+raise*(0.56+0.21*beat)+leap*0.68));
			p.yz = spread*p.yz;
			n.yz = spread*n.yz;
			mat2 shoulder = turn(-0.095+raise*(2.27+0.29*wave)-side*(0.59*walk+leap*0.87));
			p.xy = shoulder*p.xy;
			n.xy = shoulder*n.xy;
			p += socket;
		}
		mat2 lean = turn(-0.026-0.19*leap+0.025*cheer*wave);
		p.xy = lean*(p.xy-vec2(0,0.94))+vec2(0,0.94);
		n.xy = lean*n.xy;
	}
	VERTEX = p;
	NORMAL = n;
}
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = UV2.y;
	SPECULAR = mix(0.52,0.18,ROUGHNESS);
}
