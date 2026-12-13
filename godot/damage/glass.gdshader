shader_type spatial;
render_mode cull_disabled;
#include "res://damage/crumple.gdshaderinc"
uniform bool windscreen = false;
void fragment() {
	vec4 base = texture(livery, UV) * paint;
	ALBEDO = base.rgb;
	ALPHA = base.a;
	if (windscreen) {
		float rim = pow(max(0.0,1.0-abs(dot(normalize(NORMAL),VIEW))),4.0);
		ALPHA = mix(base.a,0.93,rim);
	}
	ROUGHNESS = roughness;
	SPECULAR = specular;
}
