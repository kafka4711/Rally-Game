shader_type spatial;

uniform sampler2D stone_tile : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D meadow_tile : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D soil_tile : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D relief_tile : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D regional_color : source_color, repeat_disable, filter_linear_mipmap;
uniform vec2 extent = vec2(1.0);
uniform bool with_map = false;
uniform bool alpine = false;
uniform bool verge = false;
uniform float ribbon_width = 0.0;
uniform sampler2D shoulder_relief : repeat_enable, filter_linear_mipmap_anisotropic;
uniform float half_width = 4.0;
uniform bool woodland = false;
varying vec3 meters;
varying vec3 face;

void vertex() {
	meters = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz / 10.5;
	face = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

vec3 blend_material(vec3 rock, vec3 straw, vec3 soil, vec3 mix_weights) {
	return rock*mix_weights.x + straw*mix_weights.y + soil*mix_weights.z;
}

float hash(vec2 p) {
	vec3 v=fract(vec3(p.xyx)*0.1031);
	v+=dot(v,v.yzx+33.33);
	return fract((v.x+v.y)*v.z);
}
float patch_noise(vec2 p) {
	vec2 cell=floor(p), f=fract(p);
	f=f*f*(3.0-2.0*f);
	return mix(mix(hash(cell),hash(cell+vec2(1,0)),f.x),mix(hash(cell+vec2(0,1)),hash(cell+vec2(1)),f.x),f.y);
}

void fragment() {
	// Das breite Rundkurs-Bankett schneidet an Kuppen durch die Fahrbahn.
	// Nur seine beiden außen liegenden Streifen gehören zur sichtbaren Oberfläche.
	if (ribbon_width>0.0 && abs(UV.x-0.5)*ribbon_width < half_width-0.015) discard;
	vec2 loc = meters.xz;
	vec2 uv = loc * 0.31;
	vec3 aerial = texture(regional_color,loc/extent).rgb;
	vec3 coarse = texture(relief_tile,loc*0.009).rgb;
	float steep = 1.0 - clamp(face.y,0.0,1.0);
	float talus = alpine ? smoothstep(3350.0,3670.0,meters.y+coarse.g*140.0) : 0.0;
	float exposed = clamp(talus*0.84+smoothstep(0.06,0.35,steep)*0.63+0.12*coarse.r,0.0,1.0);
	float forest = (woodland ? 0.78 : (alpine ? 0.88 : 0.12)) + (coarse.g-0.5)*0.55;
	vec3 weights = vec3(exposed,(1.0-exposed)*(1.0-forest),(1.0-exposed)*forest);
	vec3 rock = texture(stone_tile,uv).rgb;
	vec3 straw = texture(meadow_tile,uv).rgb;
	vec3 soil = texture(soil_tile,uv).rgb;
	vec3 col = blend_material(rock,straw,soil,weights);
	float patch = texture(relief_tile,loc*0.041+coarse.rg*0.17).b;
	col *= 0.81 + 0.31*coarse.g+0.18*patch;
	if (with_map) {
		// Die Luftbildfarbe steuert großflächige Unterschiede. Die Nahstruktur bleibt im Maßstab der Straße.
		vec3 tint = mix(aerial, vec3(dot(aerial,vec3(0.299,0.587,0.114))),0.30);
		tint = mix(tint,vec3(0.40,0.38,0.36),exposed*0.24);
		float shade = dot(col,vec3(0.299,0.587,0.114));
		col = mix(col, tint*(0.55+0.82*shade), 0.68);
	}
	// Schuttzungen laufen durch die alpinen Matten. In der Steppe wechseln trockenes Gras und offener Boden.
	vec2 bed=vec2(loc.x+0.55*loc.y,loc.y-0.42*loc.x);
	float warp=patch_noise(loc*0.042)*0.76;
	float field=0.64*patch_noise(bed*vec2(0.054,0.12)+warp)+0.36*patch_noise(bed*0.24);
	if (alpine) {
		float debris=smoothstep(0.37,0.64,field+steep*0.38)*talus;
		col=mix(col,rock*vec3(0.79,0.80,0.82),debris*0.63);
		col*=mix(vec3(0.86,0.93,0.83),vec3(1.05,1.02,0.97),smoothstep(0.25,0.69,field));
	} else if (!woodland) {
		col=mix(col,straw*vec3(1.04,0.94,0.73),smoothstep(0.32,0.74,field)*0.48);
	} else {
		col*=mix(vec3(0.74,0.82,0.69),vec3(1.05,1.03,0.95),field);
	}
	float gravel_weight = 0.0;
	vec3 shoulder = vec3(0.4,0.91,1.0);
	if (verge) {
		float lateral = ribbon_width > 0.0 ? abs(UV.x-0.5)*ribbon_width : abs(UV.x);
		gravel_weight = 1.0-smoothstep(0.04,1.48,lateral-half_width+(patch-0.5)*0.58);
		shoulder = texture(shoulder_relief,loc*0.16).rgb;
		vec3 grit = rock*vec3(0.83,0.79,0.74);
		col = mix(col,grit*(0.78+0.50*shoulder.r),gravel_weight);
	}
	float height = dot(texture(relief_tile,uv).rgb,weights);
	// Die größere Filterstufe liefert das lokale Umfeld jeder kleinen Vertiefung.
	float mean_height = dot(texture(relief_tile,uv,2.0).rgb,weights);
	AO = mix(1.0-clamp((mean_height-height)*1.25,0.0,0.32),shoulder.b,gravel_weight);
	height = mix(height,shoulder.r,gravel_weight);
	vec3 dx = dFdx(VERTEX), dy = dFdy(VERTEX);
	vec3 r1 = cross(dy,NORMAL), r2 = cross(NORMAL,dx);
	float det = dot(dx,r1);
	float bump = mix(0.15,0.41,exposed)*(1.0-smoothstep(0.12,0.8,length(fwidth(uv))));
	NORMAL = normalize(abs(det)*NORMAL-sign(det)*bump*(dFdx(height)*r1+dFdy(height)*r2));
	ALBEDO = col*0.86;
	ROUGHNESS = mix(0.91,shoulder.g,gravel_weight);
	SPECULAR = 0.19;
}
