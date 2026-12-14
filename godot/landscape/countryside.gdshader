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
#include "res://landscape/road_surface.gdshaderinc"
uniform bool roadbed = false;
uniform bool markings = false;
uniform bool paved_verge = false;
uniform bool woodland = false;
uniform bool farmland = false;
uniform vec2 village;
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

void countryside(vec2 loc,vec2 road_uv,vec2 road_info,out vec3 albedo,out vec3 data,out float bump) {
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
	// Unter den Halmen setzt sich die Wiese bis in die Ferne fort. Die gleiche Neigung und
	// Höhenlage wie beim Aussäen lassen Geröll und Hochgebirge offen.
	float cover = (1.0-smoothstep(0.10,0.24,steep))*(alpine ? 1.0-smoothstep(3280.0,3540.0,meters.y) : 1.0);
	float grain = texture(relief_tile,loc*0.68).g;
	vec3 carpet = (woodland || alpine)
		? mix(vec3(0.042,0.067,0.017),vec3(0.118,0.163,0.040),field)
		: mix(vec3(0.109,0.081,0.026),vec3(0.30,0.224,0.087),field);
	carpet *= 0.46+0.52*patch+0.58*grain;
	col = mix(col,carpet,cover*(0.62+0.21*coarse.g));
	if (farmland) {
		float d = abs(road_uv.x);
		float s = road_uv.y;
		float grow = smoothstep(5.1,6.6,d+patch*.65);
		float yard = smoothstep(village.x-9.,village.x,s)*(1.-smoothstep(village.y,village.y+9.,s));
		float woods = smoothstep(1390.,1450.,s)*(1.-smoothstep(1930.,1975.,s));
		// In der Ferne setzen sich die schmalen Schläge beidseits der Straße fort.
		float strip = s + (road_uv.x<0. ? 123. : 0.);
		float crop = mod(floor(strip/160.),3.);
		float row = loc.x*.48+loc.y*.88;
		float furrow = .5+.5*cos(row*13.)*(1.-smoothstep(.08,.45,fwidth(row)));
		float wheel = 1.-smoothstep(.07,.22,abs(abs(mod(row,14.)-7.)-.85));
		vec3 field_color = crop<.5 ? vec3(.328,.203,.048) : (crop<1.5 ? vec3(.088,.047,.024) : vec3(.088,.138,.028));
		field_color *= (.71+.31*patch+.29*grain)*(.85+.24*furrow-.16*wheel);
		field_color *= (.62+.42*coarse.r+.33*field)*(.69+grain*.59);
		field_color = mix(field_color,soil*.66,crop>.5 && crop<1.5 ? .32 : .0);
		col = mix(col,field_color,grow*(1.-smoothstep(70.,128.,d))*(1.-yard));
		col = mix(col,soil*.66,woods*smoothstep(3.9,8.,d));
		// In der Ortslage geht die gepflasterte Gosse in die einzelnen Hofzufahrten über.
		vec2 stones = loc*vec2(4.,6.)+(grain-.5)*.11;
		stones.x += mod(floor(stones.y),2.)*.5;
		vec2 grout = abs(fract(stones)-.5);
		float joint = smoothstep(.41,.5,max(grout.x,grout.y))*(1.-smoothstep(.2,1.1,length(fwidth(stones))));
		vec3 cobbles = rock*vec3(.83,.81,.78)*(.92-.42*joint+.18*hash(floor(stones)));
		float garden = smoothstep(4.3,7.,d+1.5*patch)*smoothstep(.25,.68,field);
		col = mix(col,cobbles,yard*(1.-garden)*(1.-smoothstep(8.,13.,d)));
	}
	float gravel_weight = 0.0;
	vec3 shoulder = vec3(0.4,0.91,1.0);
	float edge = (roadbed ? road_info.x : abs(road_uv.x))-half_width;
	if (verge || (roadbed && edge<2.0)) {
		if (!(farmland && paved_verge)) edge += edge_offset(loc)*(1.0-smoothstep(0.6,1.22,edge));
		gravel_weight = 1.0-smoothstep(0.0,1.22,edge);
		shoulder = texture(shoulder_relief,loc*0.16).rgb;
		if (farmland && paved_verge) {
			// Rinne, helle Randsteine und im Halbverband verlegte Gehwegplatten.
			float station = road_uv.y;
			vec2 slab = vec2((edge-.34)*3.3,station*2.35);
			slab.y += .5*mod(floor(slab.x),2.);
			vec2 joint = abs(fract(slab)-.5);
			float seam = smoothstep(.458,.499,max(joint.x,joint.y));
			float strength = 1.-smoothstep(.22,.82,length(fwidth(slab)));
			float stone = .94+strength*(.18*(hash(floor(slab))-.5)-.52*seam);
			vec3 pavement = vec3(.204,.191,.17)*stone*(.68+.54*grain+.11*patch);
			float split = smoothstep(.475,.499,abs(fract(station)-.5));
			vec3 curb = vec3(.34,.32,.28)*(.78+.36*grain)*(1.-.56*split);
			curb *= .61+.39*smoothstep(.19,.25,edge);
			col = mix(curb,pavement,smoothstep(.32,.35,edge));
			col *= .69+.31*smoothstep(.1,.17,edge);
			vec3 gutter = vec3(.083,.084,.085)*(.62+.52*grain+.16*patch);
			gutter *= .76+.24*smoothstep(.0,.035,abs(fract(station*3.)-.5));
			col = mix(gutter,col,smoothstep(.09,.11,edge));
			// In der Rinne liegen in regelmäßigen Abständen schmale Ablaufroste.
			float grate = abs(mod(station,26.)-13.);
			if (edge<.095 && grate<.23) {
				float slot = smoothstep(.18,.27,abs(fract(station*23.)-.5));
				col = vec3(.018)+vec3(.055,.052,.045)*slot;
			}
			gravel_weight = .0;
			shoulder.r = mix(shoulder.r,.25*grain-.08*seam*strength,smoothstep(.1,.35,edge));
		}
		vec3 bed_color = bank_color(loc,shoulder);
		if (edge<0.0) {
			float paved = roadbed ? clamp(road_info.y,0.0,1.0) : float(paved_verge);
			road_sample(loc,road_uv,edge,paved,markings,bed_color,shoulder);
		}
		col = mix(col,bed_color/0.86,gravel_weight);
	}
	float height = dot(texture(relief_tile,uv).rgb,weights);
	// Die größere Filterstufe liefert das lokale Umfeld jeder kleinen Vertiefung.
	float mean_height = dot(texture(relief_tile,uv,2.0).rgb,weights);
	data.b = mix(1.0-clamp((mean_height-height)*1.25,0.0,0.32),shoulder.b,gravel_weight);
	height = mix(height,shoulder.r,gravel_weight);
	bump = mix(0.15,0.41,exposed)*(1.0-smoothstep(0.12,0.8,length(fwidth(uv))));
	albedo = col*0.86;
	data.r = height;
	data.g = mix(0.91,shoulder.g,gravel_weight);
}

void fragment() {
	vec3 base_normal = NORMAL;
	vec3 color, data;
	float bump;
	float edge = UV2.x-half_width;
	if (snow && face.y>.89) {
		// Unter der geschlossenen Decke genügt das Relief. An Steilhängen
		// bleibt das vollständige Fels- und Bodenmaterial sichtbar.
		color = vec3(.12,.13,.14);
		data = texture(shoulder_relief,meters.xz*.16).rgb;
		bump = .15;
	} else if (roadbed && edge < -1.55) {
		road_sample(meters.xz,UV,edge,clamp(UV2.y,0.0,1.0),markings,color,data);
		bump = mix(0.18,0.045,clamp(UV2.y,0.0,1.0));
	} else {
		countryside(meters.xz,UV,UV2,color,data,bump);
	}
	vec3 dx = dFdx(VERTEX), dy = dFdy(VERTEX);
	vec3 r1 = cross(dy,NORMAL), r2 = cross(NORMAL,dx);
	float det = dot(dx,r1);
	NORMAL = normalize(max(abs(det),1e-8)*NORMAL-sign(det)*bump*(dFdx(data.r)*r1+dFdy(data.r)*r2));
	ALBEDO = color;
	ROUGHNESS = data.g;
	AO = data.b;
	SPECULAR = 0.19;
	if (snow) {
		snow_ground(meters.xz,UV.x,roadbed ? edge : 10.,face.y,base_normal,
			ALBEDO,NORMAL,ROUGHNESS,SPECULAR,AO);
	} else if (raining) {
		float lane = roadbed ? 1.0-smoothstep(-.4,.65,edge) : 0.0;
		float paved_fraction = roadbed ? clamp(UV2.y,0.0,1.0) : 0.0;
		wet_ground(meters.xz,lane,paved_fraction,base_normal,mat3(VIEW_MATRIX),wet_clock,ALBEDO,NORMAL,ROUGHNESS,SPECULAR);
	}
}
