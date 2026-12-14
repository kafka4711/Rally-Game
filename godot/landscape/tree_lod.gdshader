shader_type spatial;
render_mode cull_disabled;
uniform sampler2D diffuse_map : source_color, hint_default_white, filter_linear_mipmap_anisotropic;
uniform vec4 tint : source_color = vec4(1.0);
uniform bool vertex_tint = false;
uniform bool billboard = false;
uniform bool distant_only = false;
uniform float cutout = 0.0;
uniform float roughness = 1.0;
uniform float specular = 0.5;
uniform vec2 transition;
uniform float forest_end;
varying flat float shed;
varying flat float far_weight;
varying flat float azimuth;
varying flat vec3 pigment;
varying vec3 crown_normal;
varying flat vec3 view_right;
varying flat vec3 view_up;
varying float height;

uniform bool snow = false;

void vertex() {
	vec3 stem = MODEL_MATRIX[3].xyz;
	shed = distant_only ? 0. : INSTANCE_CUSTOM.x;
	vec3 eye = MAIN_CAM_INV_VIEW_MATRIX[3].xyz-stem;
	float distance_to_eye = length(eye);
	far_weight = distant_only ? 1.0 : smoothstep(transition.x,transition.y,distance_to_eye);
	// Nur die Fernansicht ausblenden. Die maximale Nahstufe reicht bis 192 m.
	if (billboard && !distant_only) {
		far_weight *= 1.0-smoothstep(0.8*forest_end,forest_end,distance_to_eye);
	}
	if ((billboard && far_weight<=0.0) || (!billboard && far_weight>=1.0)) {
		VERTEX = vec3(0.0);
	} else {
		height = clamp(VERTEX.y,0.0,1.0);
		vec2 field = stem.xz/10.5;
		float seed = fract(sin(dot(field,vec2(0.318,0.673)))*715.19);
		pigment = mix(vec3(0.74,0.83,0.88),vec3(1.17,1.06,0.81),seed);
		// Dieselbe Biegung für Stamm, Krone und Fernansicht. Die Wurzel bleibt fest.
		float gust = sin(dot(field,vec2(0.17,0.23))+TIME*0.9)+0.4*sin(TIME*1.72+seed*TAU);
		float size_y = length(MODEL_MATRIX[1].xyz);
		vec3 sway = vec3(0.81,0.0,0.49)*size_y*height*height*(0.006*gust+0.046*(seed-0.5)+(distant_only ? 0. : .035*INSTANCE_CUSTOM.y));
		if (billboard) {
			vec3 up = vec3(0,1,0);
			vec3 front = normalize(vec3(eye.x,0.0,eye.z)+vec3(0.00001,0,0));
			vec3 right = cross(up,front);
			vec2 local = vec2(dot(front,normalize(MODEL_MATRIX[0].xyz)),dot(front,normalize(MODEL_MATRIX[2].xyz)));
			azimuth = fract(atan(local.x,local.y)/TAU)*8.0;
			MODELVIEW_MATRIX = VIEW_MATRIX*mat4(vec4(right*length(MODEL_MATRIX[0].xyz),0.0),
				vec4(up*size_y,0.0),vec4(front,0.0),vec4(stem+sway,1.0));
			view_right = mat3(VIEW_MATRIX)*right;
			view_up = mat3(VIEW_MATRIX)*up;
		} else {
			MODELVIEW_MATRIX[3].xyz += mat3(VIEW_MATRIX)*sway;
			if (vertex_tint) {
				float flutter = sin(TIME*2.7+dot(VERTEX.xz,vec2(25.0,18.0))+seed*TAU);
				VERTEX.y += flutter*length(VERTEX.xz)*0.016*fract(1.0-UV.y*3.0);
			}
		}
	}
	crown_normal = MODELVIEW_NORMAL_MATRIX*NORMAL;
}

void fragment() {
	float mask = fract(52.9829189*fract(dot(floor(FRAGCOORD.xy),vec2(0.06711056,0.00583715))));
	if (billboard ? mask>=far_weight : mask<far_weight) discard;
	vec4 sample_color;
	vec3 n = normalize(crown_normal);
	if (billboard) {
		// Nachbaransichten mit einer zweiten Pixelmaske überblenden. Mipstufe vor der Kachelwahl bestimmen.
		float pick = fract(0.75487766*floor(FRAGCOORD.x)+0.56984029*floor(FRAGCOORD.y));
		float frame = mod(floor(azimuth)+step(pick,smoothstep(0.15,0.85,fract(azimuth))),8.0);
		vec2 tile = vec2(mod(frame,4.0),floor(frame/4.0));
		vec2 uv = (tile+UV)*0.25;
		vec2 dx = dFdx(UV)*0.25, dy = dFdy(UV)*0.25;
		sample_color = textureGrad(diffuse_map,uv,dx,dy);
		if (sample_color.a<cutout) discard;
		vec3 baked = textureGrad(diffuse_map,uv+vec2(0.0,0.5),dx,dy).rgb;
		#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
			// Der Atlas wurde in Forward+ geschrieben. OpenGL liefert hier noch sRGB-Werte.
			baked = mix(baked/12.92,pow((baked+0.055)/1.055,vec3(2.4)),step(vec3(0.04045),baked));
			sample_color.rgb *= 0.81;
		#endif
		baked = baked*2.0-1.0;
		n = normalize(mat3(view_right,view_up,cross(view_right,view_up))*baked);
	} else {
		sample_color = texture(diffuse_map,UV)*tint;
		if (sample_color.a<cutout) discard;
		if (vertex_tint) sample_color.rgb *= COLOR.rgb;
	}
	ALBEDO = sample_color.rgb*pigment;
	if (snow) {
		// Auch die Fernansicht liefert die Richtung der Zweige aus ihrem Normalenatlas.
		float top = dot(n,VIEW_MATRIX[1].xyz);
		float lightness = dot(sample_color.rgb,vec3(.24,.62,.14));
		float cap = smoothstep(.03,.81,top+.15+lightness*.48);
		if (!vertex_tint && !billboard) cap *= .24;
		vec3 frost = vec3(.68,.76,.83)*(.52+.39*height+.35*lightness);
		// Auf flacheren Zweigen bleiben nach dem Stoß kleine Schneekappen.
		float residue = 1.-smoothstep(.0,1.,shed+(.54-top)*shed*(1.-shed)*2.);
		ALBEDO = mix(ALBEDO*vec3(.62,.67,.91),frost,cap*residue);
	}
	NORMAL = n;
	if (billboard || vertex_tint) {
		BACKLIGHT = ALBEDO*0.28;
		AO = mix(0.66,1.0,smoothstep(0.15,0.91,height));
	}
	ROUGHNESS = roughness;
	SPECULAR = specular;
}
