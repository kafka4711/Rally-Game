shader_type spatial;
// Metrische Texturkoordinaten pro Balken, Dachfläche und Mauer.
uniform sampler2D grain : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D patina : repeat_enable, filter_linear_mipmap_anisotropic;
uniform bool snow = false;
uniform bool dusk = false;
varying float lit;
varying float up;
varying vec2 base_uv;
void vertex() {
	up = (MODEL_NORMAL_MATRIX*NORMAL).y;
	// Beide Hausseiten haben denselben Maßstab, auch bei gedrehten Häusern.
	float shift = fract(dot(MODEL_MATRIX[3].xz,vec2(.023,.017)));
	base_uv = vec2(VERTEX.x+VERTEX.z+shift*3.,VERTEX.y*length(MODEL_MATRIX[1].xyz)/10.5);
	// Unterschiedlich warme Fenster entlang der Straße.
	lit = sin(dot(MODEL_MATRIX[3].xz/10.5,vec2(.39,-.24))+UV2.y);
}
void fragment() {
	float kind = round(UV2.x);
	vec2 uv = UV;
	vec3 grain_map = texture(grain,uv*.45).rgb;
	vec3 tint = COLOR.rgb*(.76+.35*grain_map.g+.13*grain_map.b);
	float gloss = .0;
	if (kind==1. || kind==2.) {
		// Versetzte Reihen aus Schiefer bzw. unregelmäßige Bruchsteine.
		vec2 tile = uv*(kind==1. ? vec2(3.6,5.6) : vec2(2.6,4.1));
		tile += (grain_map.rg-.5)*(kind==1. ? .045 : .25);
		tile.x += mod(floor(tile.y),2.)*.5;
		vec2 seam = abs(fract(tile)-.5);
		float edge = max(seam.x,seam.y);
		float fade = 1.-smoothstep(.23,1.,length(fwidth(tile)));
		float random = fract(sin(dot(mod(floor(tile),64.),vec2(12.713,19.832)))*4138.);
		tint *= 1.+fade*((random-.5)*.51-.53*smoothstep(.43,.5,edge)+.18*smoothstep(.25,.42,seam.y));
	} else if (kind==3.) {
		tint *= .67+.62*texture(grain,uv*vec2(.52,4.5)).r;
	} else if (kind==4.) {
		gloss = 1.;
		float shine = smoothstep(.2,.8,fract(uv.y*.76));
		tint += vec3(.032,.051,.068)*(.51*shine+pow(1.-abs(dot(NORMAL,VIEW)),2.));
	} else if (kind==5.) {
		tint *= .87+.13*sin(uv.y*112.)+.28*grain_map.x;
	} else if (kind==7.) {
		gloss = .45;
	}
	// Erdiger Spritzsaum mit unregelmäßiger Oberkante, darüber einzelne Tropfen.
	if (kind!=5. && base_uv.y<.62) {
		vec3 soil = texture(patina,base_uv*.59).rgb;
		float contact = 1.-smoothstep(.0,.34,base_uv.y+(soil.r-.5)*.32);
		float spray = 1.-smoothstep(.1,.62,base_uv.y);
		float dirt = contact*(.15+.42*soil.r)+spray*(.27*soil.b+.065*soil.g);
		tint = mix(tint,vec3(.063,.049,.03),dirt);
		gloss *= 1.-dirt;
	}
	if (dusk) {
		if (kind==6.) EMISSION = vec3(5.,2.8,1.);
		if (kind==4.) EMISSION = vec3(.8,.41,.13)*smoothstep(.15,.83,lit)*(.83+.17*uv.y);
	}
	if (snow) tint = mix(tint,vec3(.8,.85,.93),smoothstep(.32,.68,up+grain_map.g*.18));
	ALBEDO = OUTPUT_IS_SRGB ? pow(tint,vec3(.4545)) : tint;
	ROUGHNESS = mix(.84,.16,gloss);
	SPECULAR = mix(.19,.62,gloss);
}
