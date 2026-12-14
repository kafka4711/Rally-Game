shader_type spatial;
render_mode cull_disabled;
uniform sampler2D heads : source_color, filter_linear_mipmap, repeat_enable;
uniform bool snow = false;
varying float shade;

void vertex() {
	vec3 p = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz/10.5;
	float wind = sin(p.x*.91+p.z*.47+TIME*1.7)+sin(p.z*2.7+TIME*2.9)*.3;
	float fade = 1.-smoothstep(62.,140.,distance(CAMERA_POSITION_WORLD/10.5,p));
	float variation = sin(p.x*3.47+p.z*2.7)*.07+sin(p.z*.64-p.x*.75)*.09;
	VERTEX.y *= fade*(snow ? .05 : .91+variation);
	VERTEX.x += .048*wind*UV.y*UV.y;
	shade = (.71+wind*.062+variation*.41)*mix(.27,.97,UV.y);
}
void fragment() {
	vec4 c = texture(heads,vec2(UV.x,1.-UV.y));
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = .43;
	ALBEDO = snow ? vec3(.76,.79,.86) : c.rgb*shade*vec3(.85,.96,1.05);
	NORMAL = normalize((VIEW_MATRIX*vec4(0.,1.,0.,0.)).xyz+NORMAL*.18);
	ROUGHNESS = .92;
	SPECULAR = .1;
}
