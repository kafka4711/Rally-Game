shader_type spatial;
// Die Gesteinskörnung moduliert die Helligkeit vor der Farbraumumrechnung.
uniform sampler2D aggregate : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D surface_relief : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float half_width = 4.0;
uniform bool asphalt = false;
varying vec3 p;

float hash(vec2 xy) {
	vec3 v = fract(vec3(xy.xyx)*0.1031);
	v += dot(v,v.yzx+33.33);
	return fract((v.x+v.y)*v.z);
}
float noise2(vec2 xy) {
	vec2 i=floor(xy), f=fract(xy);
	f=f*f*(3.0-2.0*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1)),f.x),f.y);
}
void vertex() {
	p=VERTEX/10.5;
}
void fragment() {
	vec2 uv=p.xz;
	float broad=noise2(uv*0.015), mid=noise2(uv*0.27);
	float grit=noise2(uv*17.0);
	float detail=grit*(1.0-smoothstep(0.055,0.28,length(fwidth(uv))));
	vec3 col=asphalt ? vec3(0.19,0.20,0.20) : vec3(0.49,0.40,0.34);
	vec2 tile = vec2(UV.x*0.11+0.5, UV.y*0.105);
	vec3 chips = texture(aggregate,tile).rgb;
	vec3 relief = texture(surface_relief,tile).rgb;
	// Der Asphalt hat auf den Bergprüfungen keine gemalten Fahrstreifen.
	float grains = asphalt ? relief.r : dot(chips,vec3(0.30,0.59,0.11));
	col*=mix(0.55+grains,0.37+1.4*grains,asphalt ? 0.18 : 0.88);
	float lateral=abs(UV.x-0.18*sin(UV.y*0.042));
	float tracks=1.0-smoothstep(0.14,0.59,abs(lateral-0.82));
	col*=1.0-tracks*(asphalt ? 0.07 : 0.13)*(0.6+0.4*mid);
	col*=0.80+0.12*broad+0.12*mid+0.16*detail;
	float edge=smoothstep(half_width-0.47,half_width+0.07,abs(UV.x)+(mid-0.5)*0.5);
	col=mix(col,vec3(0.39,0.35,0.30)*(0.85+0.25*grit),edge);
	ALBEDO=OUTPUT_IS_SRGB ? col : pow(col,vec3(2.2));
	ROUGHNESS = clamp(relief.g - tracks * 0.06, 0.57, 1.0);
	AO = relief.b;
	// Höhengradient in der Tangentialebene der Straße, auch in Steilkurven.
	vec3 dx = dFdx(VERTEX), dy = dFdy(VERTEX);
	vec3 r1 = cross(dy, NORMAL), r2 = cross(NORMAL, dx);
	float det = dot(dx, r1);
	float depth_scale = asphalt ? 0.045 : 0.18;
	NORMAL = normalize(max(abs(det), 1e-8)*NORMAL - sign(det)*depth_scale*(dFdx(relief.r)*r1 + dFdy(relief.r)*r2));
}
