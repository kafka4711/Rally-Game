extends SceneTree
## Misst Staubdichte am Hang und den Schatten auf mehreren unabhängigen Empfängern.
const Wake = preload("res://scripts/dust_wake.gd")
const S = Wake.S
var wake = Wake.new()
var camera = Camera3D.new()
var sun = DirectionalLight3D.new()
var failed = false

func _initialize(): call_deferred("run")

func capture() -> Image:
	for frame in 5: await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func luminance(im: Image, point: Vector3):
	var uv = camera.unproject_position(point*S)/root.get_visible_rect().size
	var p = Vector2i(uv*Vector2(im.get_size()))
	var sum = 0.0
	for y in range(-2,3):
		for x in range(-2,3): sum += im.get_pixel(p.x+x,p.y+y).get_luminance()
	return sum/25.0

func check(ok, label):
	print(("OK  " if ok else "FEHLER  ")+label)
	failed = failed or not ok

func ground(x, _z):
	return Vector3(0.10,x*0.10,0)

func block(size_m, position_m):
	var body = MeshInstance3D.new()
	var box = BoxMesh.new()
	box.size = size_m*S
	body.mesh = box
	body.position = position_m*S
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(body)
	return body

func run():
	if DisplayServer.get_name()=="headless":
		push_error("Die Staubmessung benötigt ein Grafikfenster.")
		quit(1)
		return
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(640,360)
	root.use_taa = false
	var env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	camera.environment = env
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 10*S
	root.add_child(camera)
	root.add_child(sun)
	root.add_child(wake)
	camera.current = true
	wake.ground_at = ground
	wake.rng.seed = 6345
	wake.spawn(0.0,Vector3.ZERO,Vector2.ZERO,1.0,Color("#bdaa93"))
	wake.clock = 2.45
	sun.look_at_from_position(Vector3(1,0.42,0.02)*S,Vector3.ZERO)
	wake.set_sun(sun)
	await capture()
	var c: Vector3 = wake.centers[0]
	var r: Vector3 = wake.radii[0]
	camera.position = Vector3(c.x,c.y+0.9,c.z+15)*S
	var profile = await capture()
	var floor_y = ground(c.x*S,0).y/S
	var widths = []
	for fraction in [0.04,0.66]:
		var width = 0
		for i in range(-50,51):
			var x = r.x*i/50
			var point = Vector3(c.x+x,floor_y+0.10*x+r.y*fraction,c.z)
			if luminance(profile,point)>0.12: width+=1
		widths.append(width)
	check(widths[0]>50 and widths[0]>widths[1]*1.18,"Breite des sichtbaren Wirbels am Hang, bodennah und weiter oben: %s"%str(widths))
	# Den Werfer aus der Kamera ausblenden. So misst jedes Pixel ausschließlich das ankommende Licht.
	for body in wake.bodies: body.layers = 2
	camera.cull_mask = 1
	var floor_mesh = block(Vector3(80,0.2,60),Vector3(0,-0.1,0))
	floor_mesh.rotation.z = atan(0.10)
	var base = Vector3(c.x-2.0,(c.x-2.0)*0.10,c.z)
	var raised = Vector3(c.x-2.0,base.y+1,c.z+0.7)
	block(Vector3(1,1,0.8),raised-Vector3.UP*0.5)
	var high = Vector3(c.x-2.0,base.y+5,c.z-1.6)
	block(Vector3(0.8,0.2,0.8),high-Vector3.UP*0.1)
	var lit = Vector3(c.x+6,(c.x+6)*0.10,c.z)
	camera.look_at_from_position((c+Vector3(0,14,4))*S,c*S)
	camera.size = 15*S
	var on = await capture()
	wake.world_shadows = false
	var off = await capture()
	var diff = []
	for point in [base,raised,high,lit]:
		diff.append(luminance(off,point)-luminance(on,point))
	check(diff[0]>0.05 and diff[1]>0.04 and absf(diff[2])<0.015 and absf(diff[3])<0.015,
		"Helligkeitsverlust auf Hang, erhöhtem Block, über der Wolke und auf der Sonnenseite: %s"%str(diff))
	wake.world_shadows = true
	wake.clock = Wake.LIFE+0.1
	await capture()
	check(not wake.projector.visible,"Schattenpass endet mit dem letzten Wirbel")
	quit(1 if failed else 0)
