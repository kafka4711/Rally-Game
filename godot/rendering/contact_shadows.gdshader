shader_type spatial;
render_mode unshaded, blend_mul, fog_disabled, cull_disabled, depth_draw_never, depth_test_disabled;

uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
varying flat vec3 sun_view;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
	sun_view = normalize(MODELVIEW_MATRIX[2].xyz);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	float raw = textureLod(scene_depth, uv, 0.0).r;
	vec4 h = INV_PROJECTION_MATRIX * vec4(uv * 2.0 - 1.0, raw, 1.0);
	vec3 origin = h.xyz / h.w;
	vec3 dx = dFdx(origin), dy = dFdy(origin);
	vec3 geometric = normalize(cross(dx, dy));
	if (dot(geometric, origin) > 0.0) geometric = -geometric;
	float facing = smoothstep(0.025, 0.42, dot(geometric, sun_view));
	float range_fade = 1.0 - smoothstep(270.0, 620.0, -origin.z);
	if (raw <= 0.0 || facing * range_fade <= 0.001) discard;

	// Eine Einheit entspricht 1/10,5 m. Den Start um einen Teil eines Pixels abheben.
	float footprint = clamp(min(length(dx), length(dy)), 0.025, 0.8);
	vec3 start = origin + geometric * (0.025 + 0.45 * footprint);
	vec4 a = PROJECTION_MATRIX * vec4(start, 1.0);
	// Gleichmäßige Abstände in Pixeln verhindern Streifen an nahen Silhouetten.
	float reach = min(12.6, (a.w - 0.1) / max(sun_view.z, 0.001));
	if (reach <= 0.0) discard;
	vec4 b = PROJECTION_MATRIX * vec4(start + sun_view * reach, 1.0);
	vec3 ndc_start = a.xyz / a.w;
	vec3 ndc_delta = b.xyz / b.w - ndc_start;
	float pixels = length(ndc_delta.xy * VIEWPORT_SIZE * 0.5);
	if (pixels < 0.8) discard;
	float fraction = min(1.0, 30.0 / pixels);
	int steps = int(clamp(ceil(pixels * fraction), 1.0, 24.0));
	float shadow = 0.0;
	for (int i = 1; i <= steps; i++) {
		float along = float(i) / float(steps);
		vec3 sample_ndc = ndc_start + ndc_delta * (along * fraction);
		vec2 sample_uv = sample_ndc.xy * 0.5 + 0.5;
		vec2 edge = min(sample_uv, 1.0 - sample_uv);
		if (min(edge.x, edge.y) <= 0.0) break;
		float z = textureLod(scene_depth, sample_uv, 0.0).r;
		float ray_distance = PROJECTION_MATRIX[3].z / (sample_ndc.z + PROJECTION_MATRIX[2].z);
		float surface_distance = PROJECTION_MATRIX[3].z / (z + PROJECTION_MATRIX[2].z);
		float gap = ray_distance - surface_distance;
		float bias = 0.035 + footprint * 0.35;
		float thickness = 0.80 + 1.2 * along + footprint;
		float hit = smoothstep(bias, bias + 0.15, gap) * (1.0 - smoothstep(thickness * 0.60, thickness, gap));
		float edge_fade = smoothstep(0.0, 0.012, min(edge.x, edge.y));
		shadow = max(shadow, hit * edge_fade * (1.0 - smoothstep(0.18, 1.0, along)));
		if (shadow > 0.98) break;
	}
	if (shadow < 0.002) discard;
	ALBEDO = vec3(1.0) - vec3(0.42, 0.39, 0.34) * shadow * facing * range_fade;
	ALPHA = 1.0;
}
