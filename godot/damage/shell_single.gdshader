shader_type spatial;
render_mode cull_back;
#include "res://damage/crumple.gdshaderinc"
void fragment() {
	vec4 base = texture(livery, UV) * paint;
	if (base.a < cutout) { discard; }
	ALBEDO = base.rgb;
	ROUGHNESS = roughness;
	SPECULAR = specular;
}
