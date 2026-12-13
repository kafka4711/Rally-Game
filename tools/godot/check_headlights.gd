extends SceneTree
## Die Lichtverteilung an einer Wand und beide Schlagschatten auf ebener Straße messen.
var camera = Camera3D.new()
var failed = false

func _initialize():
	call_deferred("run")

func box(pos, dimensions):
	var piece = MeshInstance3D.new()
	piece.mesh = BoxMesh.new()
	piece.mesh.size = dimensions
	piece.position = pos
	piece.material_override = StandardMaterial3D.new()
	piece.material_override.albedo_color = Color(0.42,0.42,0.42)
	root.add_child(piece)
	return piece

func frame():
	for i in 12: await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func sample_at(image, point):
	var p = Vector2i(camera.unproject_position(point))
	var sum = 0.0
	for x in range(-2,3):
		for y in range(-2,3): sum += image.get_pixel(p.x+x,p.y+y).get_luminance()
	return sum/25.0

func check(condition, title):
	print(("OK  " if condition else "FEHLER  ")+title)
	failed = failed or not condition

func run():
	if DisplayServer.get_name() == "headless":
		push_error("Die Lichtmessung benötigt ein Grafikfenster.")
		quit(1)
		return
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1280,720)
	root.use_taa = false
	root.add_child(camera)
	camera.environment = Environment.new()
	camera.environment.background_mode = Environment.BG_COLOR
	camera.environment.background_color = Color("#151522")
	camera.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	camera.environment.ambient_light_color = Color("#242439")
	var model = load("res://assets/groupB.scn").instantiate()
	root.add_child(model)
	var lights = preload("res://rendering/vehicle_lights.gd").new(model,"groupB")
	lights.set_active(true)
	var wall = box(Vector3(222,0,0),Vector3(1,300,480))
	camera.position = Vector3(25,7.44,0)
	camera.look_at(Vector3(222,7.44,0))
	camera.fov = 43
	var image = await frame()
	if RenderingServer.get_current_rendering_method() != "gl_compatibility":
		var left = sample_at(image,Vector3(221.5,9,-30))
		var right = sample_at(image,Vector3(221.5,9,30))
		var below = sample_at(image,Vector3(221.5,0,-30))
		check(right > left+0.15 and below > left+0.15,"Hell-Dunkel-Grenze · links %.3f, rechts %.3f, darunter %.3f" % [left,right,below])
	wall.hide()
	box(Vector3(300,-1,0),Vector3(2100,2,2100))
	camera.position = Vector3(190,350,0)
	camera.look_at(Vector3(190,0,0),Vector3.RIGHT)
	camera.fov = 62
	var clear = await frame()
	var post = box(Vector3(140,12,0),Vector3(6,24,6))
	var blocked = await frame()
	# Beide Lichtquellen werfen den Schatten desselben Pfostens auf verschiedene Seiten.
	for side in [-1,1]:
		var point = Vector3(260,0,side*6.6)
		var lit = sample_at(clear,point)
		var shade = sample_at(blocked,point)
		check(lit > 0.09 and shade < lit*0.91,"Pfostenschatten %d · frei %.3f, verdeckt %.3f" % [side,lit,shade])
	post.hide()
	lights.set_active(false)
	var dark = await frame()
	var center = Vector3(175,0,0)
	check(sample_at(clear,center) > sample_at(dark,center)+0.08,"Abblendlicht erreicht die Straße")
	quit(1 if failed else 0)
