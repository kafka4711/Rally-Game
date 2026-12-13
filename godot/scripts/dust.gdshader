shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
void vertex() {
	float size = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	VERTEX *= size;
}
void fragment() {
	ALBEDO = COLOR.rgb;
	ALPHA = COLOR.a * max(0.0, 1.0 - 2.0 * length(UV - vec2(0.5)));
}
