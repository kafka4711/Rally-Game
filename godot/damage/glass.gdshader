shader_type spatial;
render_mode cull_disabled;
#define LENS
uniform vec3 lamp = vec3(0.0);
uniform bool front_lens = false;
varying float longitudinal;
#include "res://damage/crumple.gdshaderinc"
uniform bool windscreen = false;
void fragment() {
	vec4 base = texture(livery, UV) * paint;
	ALBEDO = base.rgb;
	ALPHA = base.a;
	// Bei den älteren Modellen teilen sich Front- und Rückfahrglas eine Fläche.
	if (lamp.r > 0.0 && (!front_lens || longitudinal > 0.0)) {
		EMISSION = lamp;
		ALPHA = max(ALPHA,0.86);
	}
	if (windscreen) {
		float rim = pow(max(0.0,1.0-abs(dot(normalize(NORMAL),VIEW))),4.0);
		ALPHA = mix(base.a,0.93,rim);
	}
	ROUGHNESS = roughness;
	SPECULAR = specular;
}
