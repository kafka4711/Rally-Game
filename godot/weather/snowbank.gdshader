shader_type spatial;
uniform sampler2D crust : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec2 meters;

void vertex() {
	meters = VERTEX.xz/10.5;
}
void fragment() {
	// Bruchkanten im aufgeschobenen Schnee, feines Korn auf der Kruste.
	float granules = texture(crust,meters*1.72).r;
	float clumps = texture(crust,meters*.37).r;
	float height = .19*granules+.59*smoothstep(.22,.74,clumps);
	vec3 dx = dFdx(VERTEX), dy = dFdy(VERTEX);
	vec3 r1 = cross(dy,NORMAL), r2 = cross(NORMAL,dx);
	float det = dot(dx,r1);
	NORMAL = normalize(max(abs(det),1e-8)*NORMAL-sign(det)*.13*(dFdx(height)*r1+dFdy(height)*r2));
	vec3 pigment = COLOR.rgb*(.82+.21*height+.11*granules);
	ALBEDO = OUTPUT_IS_SRGB ? pow(pigment,vec3(.4545)) : pigment;
	ROUGHNESS = .91;
	SPECULAR = .23;
}
