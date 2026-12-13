shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform float seconds;
uniform float light;
varying float opacity;

void vertex() {
	vec3 box = vec3(34.,16.,34.);
	vec3 velocity = vec3(1.6,-7.3,-.74)*(.82+.34*INSTANCE_CUSTOM.w);
	vec3 origin = CAMERA_POSITION_WORLD/10.5;
	vec3 rel = mod(INSTANCE_CUSTOM.xyz*box+velocity*seconds-origin+.5*box,box)-box*.5;
	float d = length(rel);
	vec3 ray = normalize(rel);
	vec3 edge = normalize(cross(velocity,ray));
	float width = max(.003,d*.00135);
	vec3 p = rel+edge*VERTEX.x*width+velocity*VERTEX.y*(.020+.016*INSTANCE_CUSTOM.w);
	opacity = smoothstep(1.5,3.8,d)*(1.-smoothstep(11.,17.,d))*(.21+.34*INSTANCE_CUSTOM.w);
	POSITION = PROJECTION_MATRIX*vec4(mat3(VIEW_MATRIX)*p*10.5,1.0);
}
void fragment() {
	ALBEDO = vec3(.76,.85,.96)*light;
	ALPHA = opacity*(1.-abs(UV.x*2.-1.))*(1.-abs(UV.y*2.-1.));
}
