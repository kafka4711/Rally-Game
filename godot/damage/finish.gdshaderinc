#include "res://damage/crumple.gdshaderinc"
uniform float metal = 0.0;
uniform float coat = 0.0;
uniform float coat_roughness = 0.25;
uniform vec3 lamp = vec3(0.0);
uniform float glow = 0.0;
uniform bool single_decal = false;

uniform sampler2D silt : filter_linear_mipmap, repeat_enable;
uniform vec4 sediment = vec4(0.0);

// Unregelmäßige Kleckse mit kleinen Satellitentropfen in Fahrzeugkoordinaten.
float spatter(vec2 uv, float coverage) {
	vec2 cell = floor(uv);
	vec3 h = fract(vec3(cell.xyx)*vec3(.1031,.1030,.0973));
	h += dot(h,h.yzx+33.33);
	h = fract((h.xxy+h.yzz)*h.zyx);
	vec2 d = fract(uv)-.5-(h.xy-.5)*.49;
	float radius = min(.43,.025+.31*h.z*h.z)*smoothstep(h.y*.55,h.y*.55+.33,coverage);
	float aa = clamp(length(fwidth(uv))*.42,.016,.25);
	return smoothstep(-aa,aa,radius-length(d))*smoothstep(.0,.13,radius);
}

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
	if (dot(sediment,vec4(1.0))>0.0 && glow==0.0 && dot(lamp,lamp)==0.0) {
		float rear = 1.-smoothstep(-1.78,-.60,shell_m.x);
		float side = smoothstep(-.30,.30,shell_m.z);
		vec2 layer = mix(sediment.xz,sediment.yw,side);
		float amount = mix(layer.x,layer.y,rear);
		float height = shell_m.y;
		float flank = smoothstep(.44,.80,abs(shell_m.z));
		float outside = max(flank,.88*rear);
		// Nach hinten ansteigende Spritzbahnen ab beiden Radhäusern.
		float streak = height+.29*shell_m.x;
		float fan = exp(-abs(streak-.68)*4.) + exp(-abs(streak+.09)*5.)*rear;
		vec2 uv = vec2(shell_m.x+shell_m.z*.79,streak+.1*shell_m.z);
		float coarse = texture(silt,uv*vec2(.62,2.4)).r;
		float grain = texture(silt,uv*vec2(2.3,4.)).r;
		float level = amount*(.27+.79*outside+.30*fan);
		float falloff = 1.-smoothstep(.26,1.28+.24*rear,height);
		float dirt = level*falloff;
		float spots = spatter(uv*vec2(9.,13.),dirt)+spatter(uv*vec2(33.,37.),dirt+.03);
		float crust = smoothstep(.42,.85,dirt+coarse*.43+grain*.19-.24);
		float mask = clamp(.35*dirt+.67*crust+.96*spots*smoothstep(.02,.24,dirt),0.,.97);
		vec3 soil = vec3(.115,.062,.030)*(.44+.68*coarse+.51*grain);
		ALBEDO = mix(ALBEDO,OUTPUT_IS_SRGB ? pow(soil,vec3(.4545)) : soil,mask);
		ROUGHNESS = mix(ROUGHNESS,.54+.32*grain,mask);
		METALLIC *= 1.-mask;
		CLEARCOAT *= 1.-mask;
	}
}
