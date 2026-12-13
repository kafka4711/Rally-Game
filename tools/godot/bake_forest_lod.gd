extends SceneTree
## Acht Azimute. Oben stehen die unbeleuchteten Farben, unten die Normalen im Kameraraum.
const Canopy = preload("res://landscape/canopy.gd")
const SIZE = 384

func _initialize(): call_deferred("bake")

func bake():
	if DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":
		push_error("Die Fernansichten benötigen ein Grafikfenster mit Forward+.")
		quit(1)
		return
	var original = load("res://assets/track.scn").instantiate()
	var view = SubViewport.new()
	view.size = Vector2i(SIZE,SIZE)
	view.transparent_bg = true
	view.own_world_3d = true
	view.msaa_3d = Viewport.MSAA_4X
	root.add_child(view)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var camera = Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = Canopy.FRAME
	view.add_child(camera)
	var shape = MeshInstance3D.new()
	view.add_child(shape)
	var shader = Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D diffuse_map : source_color, filter_linear_mipmap_anisotropic;
uniform vec4 tint : source_color;
uniform bool normals;
uniform bool leaves;
varying vec3 crown_normal;
void vertex() { crown_normal = MODELVIEW_NORMAL_MATRIX*NORMAL; }
void fragment() {
	vec4 tex = texture(diffuse_map, UV)*tint;
	if (leaves && tex.a<0.32) discard;
	ALBEDO = normals ? normalize(crown_normal)*0.5+0.5 : tex.rgb*(leaves ? COLOR.rgb : vec3(1.0));
}
"""
	for kind in Canopy.FORMS:
		var atlas = Image.create_empty(SIZE*4,SIZE*4,false,Image.FORMAT_RGBA8)
		shape.mesh = Canopy.tree(kind,original)
		for layer in 2:
			var base = shape.mesh.surface_get_material(layer)
			var mat = ShaderMaterial.new()
			mat.shader = shader
			mat.set_shader_parameter("tint",base.albedo_color)
			mat.set_shader_parameter("diffuse_map",base.albedo_texture)
			mat.set_shader_parameter("leaves",layer==1)
			shape.set_surface_override_material(layer,mat)
		for pass_index in 2:
			for layer in 2: shape.get_surface_override_material(layer).set_shader_parameter("normals",pass_index==1)
			for i in Canopy.VIEWS:
				var pivot = Vector3.UP*Canopy.MID_HEIGHT
				camera.look_at_from_position(pivot+Vector3.BACK.rotated(Vector3.UP,TAU*i/Canopy.VIEWS)*2.0,pivot)
				for frame in 3: await RenderingServer.frame_post_draw
				var img = view.get_texture().get_image()
				img.convert(Image.FORMAT_RGBA8)
				img.fix_alpha_edges()
				var tile = Vector2i(i%4,floori(i/4.0)+pass_index*2)
				atlas.blit_rect(img,Rect2i(0,0,SIZE,SIZE),tile*SIZE)
		if atlas.save_png("res://landscape/"+kind+"_fern.png") != OK:
			quit(1)
			return
	original.free()
	quit()
