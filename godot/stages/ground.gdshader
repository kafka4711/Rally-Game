shader_type spatial;
#include "res://landscape/road_surface.gdshaderinc"
uniform bool asphalt = false;
uniform bool curbed = false;
varying vec2 meters;

void vertex() {
	meters=(MODEL_MATRIX*vec4(VERTEX,1.0)).xz/10.5;
}
void fragment() {
	vec3 base_normal = NORMAL;
	vec3 color, relief;
	// An einer Rinne reicht der Asphalt ohne ausgefransten Schotterrand bis zur Naht.
	float edge = curbed ? -1. : abs(UV.x)-half_width+edge_offset(meters);
	road_sample(meters,UV,edge,float(asphalt),false,color,relief);
	ALBEDO=color;
	ROUGHNESS=relief.g;
	AO=relief.b;
	vec3 dx=dFdx(VERTEX), dy=dFdy(VERTEX);
	vec3 r1=cross(dy,NORMAL), r2=cross(NORMAL,dx);
	float det=dot(dx,r1);
	NORMAL=normalize(max(abs(det),1e-8)*NORMAL-sign(det)*(asphalt ? 0.045 : 0.18)*(dFdx(relief.r)*r1+dFdy(relief.r)*r2));
	SPECULAR=0.19;
	if (snow) {
		snow_ground(meters,UV.x,abs(UV.x)-half_width,1.,base_normal,
			ALBEDO,NORMAL,ROUGHNESS,SPECULAR,AO);
	} else if (raining) {
		wet_ground(meters,1.0,float(asphalt),base_normal,mat3(VIEW_MATRIX),wet_clock,ALBEDO,NORMAL,ROUGHNESS,SPECULAR);
	}
}
