#include "res://damage/crumple.gdshaderinc"
uniform float metal = 0.0;
uniform float coat = 0.0;
uniform float coat_roughness = 0.25;
uniform vec3 lamp = vec3(0.0);
uniform float glow = 0.0;
uniform bool single_decal = false;

void fragment() {
	vec4 base = texture(livery, UV) * paint;
	// Randdreiecke der Tür liegen teilweise außerhalb des Startnummernfelds.
	if (single_decal && (any(lessThan(UV,vec2(0.0))) || any(greaterThan(UV,vec2(1.0))))) discard;
	if (base.a < cutout) discard;
	ALBEDO = base.rgb;
	ROUGHNESS = roughness;
	SPECULAR = specular;
	METALLIC = metal;
	CLEARCOAT = coat;
	CLEARCOAT_ROUGHNESS = coat_roughness;
	EMISSION = lamp + glow*base.rgb;
}
