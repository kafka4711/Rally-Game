shader_type spatial;

uniform vec4 pigment : source_color;
uniform float metal = 0.0;
uniform float rough = 0.7;
uniform int finish = 0;
uniform vec3 room_origin;
uniform sampler2D floor_visibility : hint_default_white, repeat_disable, filter_linear;
varying vec3 p;
varying vec3 n;
varying float edge;

float hash(vec2 p0) {
	vec3 h = fract(vec3(p0.xyx) * vec3(0.1031,0.1030,0.0973));
	h += dot(h,h.yzx+33.33);
	return fract((h.x+h.y)*h.z);
}

float noise2(vec2 v) {
	vec2 i = floor(v), f = fract(v);
	f = f*f*(3.0-2.0*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),
		mix(hash(i+vec2(0,1)),hash(i+vec2(1)),f.x),f.y);
}

// Aus der Ferne verschwinden feine Linien allmählich in ihrer mittleren Deckung.
float grooves(float x, float half_width) {
	float footprint = max(fwidth(x),0.0001);
	float d = abs(fract(x+0.5)-0.5);
	return mix(1.0-smoothstep(half_width,half_width+min(0.5,footprint),d),
		half_width*2.0,smoothstep(0.18,0.8,footprint));
}

void vertex() {
	p = ((MODEL_MATRIX*vec4(VERTEX,1.0)).xyz-room_origin)/10.5;
	n = normalize(MODEL_NORMAL_MATRIX*NORMAL);
	edge = 1.0-COLOR.r;
}

void fragment() {
	vec3 an = abs(n);
	vec2 uv = an.y > max(an.x,an.z) ? p.xz : (an.x > an.z ? p.zy : p.xy);
	float cloud = noise2(uv*0.68);
	float grain = noise2(uv*86.0);
	float detail = grain-0.5;
	float tint = 1.0;
	float gloss = rough;
	float metallic = metal;
	float cavity = 0.0;
	float height = detail*0.04;
	if (finish == 1) {
		// Geschnittener, versiegelter Hallenboden mit Zuschlag, Fugen und Fahrspuren.
		float seam = max(grooves(uv.x/3.6,0.0008),grooves(uv.y/3.0,0.0009));
		float aggregate = noise2(uv*18.0);
		float sweep = noise2(uv*vec2(1.0,5.3));
		float wheels = (1.0-smoothstep(0.05,0.27,abs(abs(uv.y)-0.79)))*smoothstep(2.4,3.8,abs(uv.x));
		wheels *= smoothstep(0.24,0.78,sweep);
		tint = 0.86+0.14*cloud+0.075*aggregate+0.055*detail-0.20*seam-0.21*wheels;
		gloss += 0.17*(cloud-0.5)-0.09*wheels;
		// Kosinusgewichtete Sichtbarkeit des Halbraums aus dem Offline-Bake.
		float visibility = texture(floor_visibility,p.xz/vec2(18.0,15.0)+0.5).r;
		cavity = 1.0-visibility*(1.0-0.38*seam);
		height = 0.16*detail+0.09*aggregate-0.28*seam;
	} else if (finish == 2) {
		// Kalkfarbe mit unregelmäßiger Deckung und dunklerem Sockelansatz.
		float lift = smoothstep(0.0,0.55,p.y);
		float seam = max(grooves(uv.y/0.28,0.005),grooves(uv.x/0.62+0.5*mod(floor(uv.y/0.28),2.0),0.003));
		tint = 0.85+0.10*cloud+0.08*lift-0.13*seam+0.035*detail;
		cavity = 0.28*seam;
		height = detail*0.09-seam*0.22;
	} else if (finish == 3) {
		// Verleimte Buchenriegel mit gekrümmten Jahresringen.
		float slat = floor(uv.y*13.0);
		float stripe = sin(uv.y*270.0+cloud*13.0+4.0*noise2(vec2(uv.x*0.8,slat)));
		tint = 0.86+0.17*hash(vec2(slat,2.0))+0.08*stripe+0.07*detail;
		gloss += 0.05*stripe;
		height = 0.13*stripe;
	} else if (finish == 4) {
		float brush = noise2(vec2(uv.x*5.0,uv.y*260.0));
		tint = 0.92+0.12*brush;
		gloss += 0.15*(brush-0.5)+0.05*(cloud-0.5);
		height = 0.04*brush;
	} else if (finish == 5) {
		// Geprägtes Riffelblech mit abwechselnd geneigten Stegen.
		vec2 tile = uv*27.0;
		vec2 q = fract(tile)-0.5;
		q.x *= mod(floor(tile.x)+floor(tile.y),2.0)*2.0-1.0;
		float rib = 1.0-smoothstep(0.75,1.05,length(vec2((q.x+q.y)*1.8,(q.x-q.y)*8.0)));
		rib *= 1.0-smoothstep(0.22,0.8,max(fwidth(tile.x),fwidth(tile.y)));
		height = 0.7*rib;
		tint = 0.83+0.21*rib;
		gloss -= 0.14*rib;
	} else if (finish == 6) {
		float hole = 1.0-smoothstep(0.10,0.19,length(fract(uv*23.0)-0.5));
		hole *= 1.0-smoothstep(0.2,0.7,fwidth(uv.x)*23.0);
		tint = 1.0-0.69*hole;
		height = -0.5*hole;
		cavity = 0.8*hole;
	} else {
		// Orangenhaut im Pulverlack und sanfte Rauheitsunterschiede.
		gloss += detail*0.09+0.04*(cloud-0.5);
	}
	// Polierte Stellen an Schubladen und Bühnenkanten geben das Metall frei.
	float wear = finish == 0 ? edge*step(0.05,metal)*smoothstep(0.54,0.82,grain+0.12*(cloud-0.5)) : 0.0;
	ALBEDO = mix(pigment.rgb*tint,vec3(0.43,0.42,0.38),0.60*wear);
	gloss = mix(gloss,0.28,wear);
	metallic = mix(metallic,0.77,wear);
	ROUGHNESS = clamp(gloss,0.09,0.98);
	METALLIC = metallic;
	AO = 1.0-cavity;
	AO_LIGHT_AFFECT = 0.43;
	vec3 dx = dFdx(VERTEX), dy = dFdy(VERTEX);
	vec3 a = cross(dy,NORMAL), b = cross(NORMAL,dx);
	float det = dot(dx,a);
	NORMAL = normalize(NORMAL-sign(det)*0.012*(dFdx(height)*a+dFdy(height)*b)/max(abs(det),0.000001));
}
