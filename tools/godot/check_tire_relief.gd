extends SceneTree
## Eine waagerechte Kamera misst, ob die GPU tatsächlich Material über den Boden hebt.
const S = 10.5
var trail = preload("res://scripts/tire_trail.gd").new()
var camera = Camera3D.new()

func _initialize(): call_deferred("run")

func silhouette(surface: int, pressure: float) -> int:
	trail.clear()
	for i in 12:
		trail.stamp(0,Vector3((i-6)*0.25*S,0,0),Vector3.BACK*0.17*S,pressure,surface)
	for i in 5: await process_frame
	await RenderingServer.frame_post_draw
	var img = root.get_texture().get_image()
	var limit = floori(camera.unproject_position(Vector3.UP*0.022*S).y/root.get_visible_rect().size.y*img.get_height())
	var count = 0
	for y in range(limit):
		for x in range(0,img.get_width(),2):
			if img.get_pixel(x,y).get_luminance()>0.012: count+=1
	return count

func run():
	if DisplayServer.get_name()=="headless":
		push_error("Die Messung der Spurkante benötigt ein Grafikfenster.")
		quit(1)
		return
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(640,360)
	root.use_taa = false
	var world = WorldEnvironment.new()
	var env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	world.environment = env
	root.add_child(world)
	root.add_child(trail)
	root.add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = S*0.35
	camera.position = Vector3(0,0.12,3)*S
	camera.current = true
	var rubber = await silhouette(0,1.0)
	var rolling = await silhouette(1,0.18)
	var churned = await silhouette(1,1.0)
	print("Silhouette über 22 mm · Asphalt %d, Rollspur %d, gleitender Schotterreifen %d" % [rubber,rolling,churned])
	quit(0 if rubber==0 and rolling==0 and churned>90 else 1)
