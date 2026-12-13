extends SceneTree
## Misst den zusätzlichen Schattenwurf bei ausgeschalteter Schattenkarte.
## Mit Forward+ und Grafikfenster ausführen. Die Szene verwendet keinen Spielstand.
var sun = DirectionalLight3D.new()
var effect: MeshInstance3D

func _initialize():
	call_deferred("run")

func block(size: Vector3, pos: Vector3):
	var object = MeshInstance3D.new()
	object.mesh = BoxMesh.new()
	object.mesh.size = size
	object.position = pos
	root.add_child(object)

func frame(show_shadow: bool) -> Image:
	effect.visible = show_shadow
	for i in 6: await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func centroid(yaw: float) -> float:
	sun.rotation = Vector3(-0.49,yaw,0)
	var before = await frame(false)
	var after = await frame(true)
	var sum_x = 0.0
	var count = 0
	for y in range(0,after.get_height(),2):
		for x in range(0,after.get_width(),2):
			if before.get_pixel(x,y).get_luminance()-after.get_pixel(x,y).get_luminance() > 0.012:
				sum_x += x
				count += 1
	print("Verdunkelte Stichproben bei %.0f°: %d" % [rad_to_deg(yaw),count])
	if count < 30 or count > after.get_width()*after.get_height()*0.02: return -1
	return sum_x/count

func run():
	if DisplayServer.get_name() == "headless" or RenderingServer.get_current_rendering_method() != "forward_plus":
		push_error("Die Bildprüfung benötigt ein Forward+-Grafikfenster.")
		quit(1)
		return
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(850,500)
	root.use_taa = false
	block(Vector3(90,1,90),Vector3(0,-0.5,0))
	block(Vector3(3.2,3.8,2.4),Vector3(0,1.9,0))
	root.add_child(sun)
	preload("res://rendering/contact_shadows.gd").attach(sun)
	effect = sun.get_node("Kontaktschatten")
	var camera = Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3(6,9,16)
	camera.look_at(Vector3.ZERO)
	camera.current = true
	var right = await centroid(-1.38)
	var left = await centroid(1.38)
	var ok = right > left+12 and left >= 0
	print("Kontaktschatten wandert mit der Sonne: ",ok)
	quit(0 if ok else 1)
