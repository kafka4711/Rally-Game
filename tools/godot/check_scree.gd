extends SceneTree
## Misst ausschließlich Bodenpixel außerhalb der Steinsilhouette, einmal je Schattenverfahren.
const Scree = preload("res://landscape/scree.gd")
var sun = DirectionalLight3D.new()
var debris = Node3D.new()
var contact: Node3D

func _initialize():
	call_deferred("run")

func capture() -> Image:
	for i in 5: await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func run():
	if DisplayServer.get_name() == "headless":
		quit(1)
		return
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(700,460)
	root.use_taa = false
	if "--msaa" in OS.get_cmdline_user_args(): root.msaa_3d = Viewport.MSAA_4X
	var ground = MeshInstance3D.new()
	ground.mesh = PlaneMesh.new()
	ground.mesh.size = Vector2(180,180)
	root.add_child(ground)
	root.add_child(sun)
	sun.rotation = Vector3(-0.45,0.87,0)
	sun.directional_shadow_max_distance = 100
	sun.shadow_bias = 0.01
	var camera = Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3(3,14,24)
	camera.look_at(Vector3.ZERO)
	camera.current = true
	preload("res://rendering/contact_shadows.gd").attach(sun,camera)
	contact = sun.get_node_or_null("Kontaktschatten")
	if contact: contact.hide()
	root.add_child(debris)
	var field = Scree.new()
	var a = Vector3(-12,0,-12)
	var b = Vector3(12,0,-12)
	var c = Vector3(-12,0,12)
	var d = Vector3(12,0,12)
	field.triangle(a,b,c,true)
	field.triangle(b,d,c,true)
	field.flush(debris)
	debris.hide()
	var bare = await capture()
	debris.show()
	var geometry = await capture()
	sun.shadow_enabled = true
	var mapped = await capture()
	sun.shadow_enabled = false
	if contact: contact.show()
	var traced = await capture()
	var silhouette = 0
	var map_shadow = 0
	var screen_shadow = 0
	for y in range(1,bare.get_height()-1,2):
		for x in range(1,bare.get_width()-1,2):
			var ground_value = bare.get_pixel(x,y).get_luminance()
			var value = geometry.get_pixel(x,y).get_luminance()
			if absf(value-ground_value)>0.04: silhouette += 1
			if ground_value<0.24 or absf(value-ground_value)>0.007: continue
			if value-mapped.get_pixel(x,y).get_luminance()>0.025: map_shadow += 1
			if value-traced.get_pixel(x,y).get_luminance()>0.025: screen_shadow += 1
	print("Stichproben · Steine %d, Bodenschatten aus Karte %d, aus Kameratiefe %d" % [silhouette,map_shadow,screen_shadow])
	var forward = RenderingServer.get_current_rendering_method() == "forward_plus"
	quit(0 if silhouette>100 and map_shadow>30 and (not forward or screen_shadow>30) else 1)
