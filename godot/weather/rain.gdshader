shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform float seconds;
uniform bool snow;
uniform float light;
varying float opacity;

void vertex() {
	vec3 box = vec3(34.,16.,34.);
	vec3 velocity = vec3(1.6,-7.3,-.74)*(.82+.34*INSTANCE_CUSTOM.w);
	if (snow) velocity = vec3(.79,-1.62,-.41)*(.60+.81*INSTANCE_CUSTOM.w);
	vec3 origin = CAMERA_POSITION_WORLD/10.5;
	vec3 drop = INSTANCE_CUSTOM.xyz*box+velocity*seconds;
	if (snow) {
		float beat = seconds*(1.15+INSTANCE_CUSTOM.x)+INSTANCE_CUSTOM.z*71.;
		drop.xz += vec2(sin(beat),cos(beat*.83))*.26;
	}
	vec3 rel = mod(drop-origin+.5*box,box)-box*.5;
	float d = length(rel);
	vec3 ray = normalize(rel);
	vec3 edge = normalize(cross(velocity,ray));
	float width = max(.003,d*.00135);
	vec3 p = rel+edge*VERTEX.x*width+velocity*VERTEX.y*(.020+.016*INSTANCE_CUSTOM.w);
	opacity = smoothstep(1.5,3.8,d)*(1.-smoothstep(11.,17.,d))*(.21+.34*INSTANCE_CUSTOM.w);
	vec3 eye = mat3(VIEW_MATRIX)*p;
	if (snow) {
		float size = (.010+.032*INSTANCE_CUSTOM.w)*max(1.,.12*d);
		eye = mat3(VIEW_MATRIX)*rel;
		eye.xy += VERTEX.xy*size;
		opacity = smoothstep(.65,2.4,d)*(1.-smoothstep(12.,17.,d))*(.62+.37*INSTANCE_CUSTOM.w);
	}
	POSITION = PROJECTION_MATRIX*vec4(eye*10.5,1.0);
}
void fragment() {
	ALBEDO = vec3(.76,.85,.96)*light;
	if (snow) ALPHA = opacity*(1.-smoothstep(.07,.49,length(UV-.5)));
	else ALPHA = opacity*(1.-abs(UV.x*2.-1.))*(1.-abs(UV.y*2.-1.));
}
