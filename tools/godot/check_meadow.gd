extends SceneTree
## Liest die Silhouette eines vom Spiel erzeugten Halmfelds direkt vom Grafiktreiber.
## Die orthografische Kamera macht die Messhöhe unabhängig vom Abstand zur Wurzel.
const Grass = preload("res://landscape/meadow_grass.gd")
const Habitat = preload("res://stages/landscape.gd")
const S = Habitat.S
var habitat = Habitat.new()
var camera = Camera3D.new()

func _initialize():
	call_deferred("run")

func upper_blades(vehicle_height: float) -> int:
	habitat.bend_grass(Vector3.UP*vehicle_height*S,0,15)
	for i in 6: await process_frame
	await RenderingServer.frame_post_draw
	var img = root.get_texture().get_image()
	var relative_y = camera.unproject_position(Vector3.UP*0.32*S).y / root.get_visible_rect().size.y
	var limit = clampi(floori(relative_y*img.get_height()),0,img.get_height())
	var pixels = 0
	for y in range(0,limit,2):
		for x in range(0,img.get_width(),2):
			if img.get_pixel(x,y).get_luminance() > 0.07: pixels += 1
	return pixels

func run():
	if DisplayServer.get_name() == "headless":
		push_error("Die Silhouettenprüfung benötigt ein Grafikfenster.")
		quit(1)
		return
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(640,420)
	root.use_taa = false
	var world = WorldEnvironment.new()
	var env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	world.environment = env
	root.add_child(world)
	root.add_child(habitat)
	habitat.blade_material = Grass.material(false)
	var node = habitat.instance_batch(Grass.mesh(),[Transform3D(Basis.from_scale(Vector3(S,S,S*0.3)),Vector3.ZERO)])
	node.material_override = habitat.blade_material
	habitat.add_child(node)
	root.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = S*1.35
	camera.position = Vector3(0,0.38,4)*S
	camera.current = true
	var standing = await upper_blades(3.0)
	var flattened = await upper_blades(0.0)
	var recovered = await upper_blades(3.0)
	var ok = standing > 100 and flattened < standing*0.40 and recovered > standing*0.65
	print("Halmsilhouette über 32 cm · frei %d, unter dem Wagen %d, wieder frei %d" % [standing,flattened,recovered])
	# Die gleiche Kameraprojektion misst die Bedeckung vor und hinter der früheren Sichtgrenze.
	habitat.meadow_material = Grass.material(false,true)
	habitat.meshes = {"blades":node.multimesh.mesh,"meadow":Grass.mesh(true)}
	node.free()
	habitat.part("blades",Vector3.ZERO,Vector3(1,1,0.3))
	habitat.flush()
	for meters in [35,50,63,75,105,145,215]:
		camera.position.z = meters*S
		var coverage = await upper_blades(3.0)
		print("Halmfläche bei %d m · %d Proben" % [meters,coverage])
		if meters<150: ok = ok and coverage>standing*0.16
		else: ok = ok and coverage==0
	quit(0 if ok else 1)
