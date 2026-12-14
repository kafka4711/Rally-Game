shader_type spatial;
render_mode cull_disabled;

uniform float dryness = 0.18;
// Weltposition und horizontale Fahrtrichtung. Deren Länge enthält den Fahrtwind.
uniform vec3 vehicle_position = vec3(-1000000.0);
uniform vec2 vehicle_flow = vec2(1.0, 0.0);
uniform float fade_end;
uniform float distant_end;
uniform float range_scale = 1.0;
uniform float width_scale = 1.0;
uniform bool sparse;
uniform bool outer_meadow;
varying float blade_t;
varying float straw;
varying float rib;
varying float seed_head;
varying float pigment;
varying vec3 growth_normal;

uniform bool snow = false;

void vertex() {
	vec3 root = VERTEX;
	vec3 world_root = (MODEL_MATRIX * vec4(root,1.0)).xyz / 10.5;
	float distance_m = length(world_root - MAIN_CAM_INV_VIEW_MATRIX[3].xyz/10.5);
	// Breite statt Wuchshöhe ausblenden. Jede Wurzel hat einen festen Übergang innerhalb des Bands.
	float jitter = fract(dot(world_root.xz,vec2(0.75488,0.56984)));
	float lod_distance = distance_m / range_scale;
	float blend = smoothstep(25.0+12.0*jitter,fade_end-12.0+12.0*jitter,lod_distance);
	float fade = 1.0-blend;
	if (sparse) {
		float dissolve = smoothstep(94.0+35.0*jitter,distant_end-30.0+30.0*jitter,lod_distance);
		fade = (outer_meadow ? 1.0 : blend)*(1.0-dissolve);
	}
	if (fade < 0.001) {
		VERTEX = root;
	} else {
		float t = UV.y;
		seed_head = step(2.0,UV.x);
		float leaf_side = UV.x - 4.0*seed_head;
		pigment = fract(UV2.x*17.73+UV2.y*39.17);
		vec2 axis = vec2(cos(UV2.x*TAU), sin(UV2.x*TAU));
		vec2 wind = normalize(vec2(0.87,0.49));
		// Gemeinsame Böen ziehen durch benachbarte Zellen, feines Flattern bleibt lokal.
		float wave = dot(world_root.xz,wind);
		float gust = 0.53 + 0.28*sin(wave*0.43-TIME*1.65) + 0.19*sin(wave*0.91+world_root.z*0.34-TIME*2.7);
		vec2 local_wind = vec2(dot(normalize(MODEL_MATRIX[0].xz),wind),dot(normalize(MODEL_MATRIX[2].xz),wind));
		vec2 bend = axis*(0.39+0.62*UV2.y) + local_wind*(gust*0.86);
		vec2 from_car = world_root.xz - vehicle_position.xz;
		if (dot(from_car,from_car) < 64.0) {
			float wake = max(0.0,length(vehicle_flow)-1.0);
			vec2 forward = normalize(vehicle_flow);
			vec2 separation = from_car-forward*clamp(dot(from_car,forward),-1.6-wake*3.0,1.3);
			float press = 1.0-smoothstep(0.48,1.35,length(separation));
			vec2 push = normalize(separation - forward*0.5 + vec2(0.001,0.0));
			vec2 local_push = vec2(dot(normalize(MODEL_MATRIX[0].xz),push),dot(normalize(MODEL_MATRIX[2].xz),push));
			press *= 1.0-smoothstep(0.65,1.65,abs(world_root.y-vehicle_position.y));
			bend = mix(bend,local_push*2.35,press);
		}
		float angle = max(length(bend),0.015);
		vec2 lean = bend / angle;
		float arc = t*angle;
		float height = UV2.y;
		if (snow) height *= .12+.27*pigment;
		// Kreisbogen mit konstanter Länge und unbeweglicher Wurzel.
		vec2 offset = lean*((1.0-cos(arc))*height/angle);
		float flutter = sin(TIME*4.6+wave*1.9+UV2.x*7.0)*gust;
		offset += vec2(-lean.y,lean.x)*flutter*(0.014*t*t*t);
		vec2 width_axis = vec2(-axis.y,axis.x);
		float width = (0.0038 + height*0.017) * (1.0-t*0.86);
		width = mix(width,0.011+0.013*(1.0-t),seed_head);
		width *= 1.0+0.68*smoothstep(10.0,36.0,distance_m);
		if (sparse) width *= mix(outer_meadow ? 1.65 : 3.9,5.25,smoothstep(23.0,112.0,distance_m));
		vec2 ribbon = offset+width_axis*width*width_scale*leaf_side*fade;
		VERTEX = root+vec3(ribbon.x, sin(arc)*height/angle, ribbon.y);
		blade_t = t;
		rib = leaf_side;
		float patch = 0.5+0.5*sin(world_root.x*0.42+sin(world_root.z*0.30))*cos(world_root.z*0.53);
		straw = clamp(dryness + (patch-0.5)*0.45 + (UV2.y-0.36)*0.8,0.0,1.0);
		// Leicht gefaltete Blattseiten fangen das Licht unterschiedlich ein.
		vec2 fold = lean*(0.24+0.48*sin(arc)) + width_axis*leaf_side*0.36;
		growth_normal = normalize(MODELVIEW_NORMAL_MATRIX * vec3(fold.x,0.86,fold.y));
	}
}

void fragment() {
	vec3 base = mix(vec3(0.020,0.047,0.009),vec3(0.094,0.074,0.021),straw);
	vec3 tip = mix(vec3(0.125,0.245,0.042),vec3(0.39,0.295,0.135),straw);
	vec3 leaf = mix(base,tip,smoothstep(0.0,1.0,blade_t));
	leaf *= (0.81+0.31*pigment) * (1.0+0.12*(1.0-abs(rib)));
	ALBEDO = mix(leaf,vec3(0.36,0.28,0.13)*(0.72+0.38*pigment),seed_head);
	if (snow) ALBEDO = mix(vec3(.33,.31,.26),vec3(.80,.86,.93),.4+.42*blade_t+.16*pigment);
	NORMAL = normalize(growth_normal);
	BACKLIGHT = ALBEDO*(0.12+0.32*blade_t);
	AO = mix(0.58,1.0,smoothstep(0.0,0.62,blade_t));
	ROUGHNESS = 0.88;
	SPECULAR = 0.14;
}
