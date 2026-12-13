extends SceneTree
## Misst die Eigenverschattung und die Abschattung durch eine zweite Wolke neben dem Bildausschnitt.
const Wake = preload("res://scripts/dust_wake.gd")
var wake = Wake.new()
var camera = Camera3D.new()
var sun = DirectionalLight3D.new()

func _initialize(): call_deferred("run")

func capture() -> Image:
	for frame in 5: await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func run():
	if DisplayServer.get_name()=="headless":
		push_error("Die Messung der Lichtdurchlässigkeit benötigt ein Grafikfenster.")
		quit(1)
		return
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(640,360)
	root.use_taa = false
	var env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	camera.environment = env
	root.add_child(camera)
	root.add_child(sun)
	root.add_child(wake)
	sun.look_at_from_position(Vector3(1,0.04,0.04)*60,Vector3.ZERO)
	wake.set_sun(sun)
	wake.rng.seed = 6345
	var pigment = Color("#ad9e8e")
	wake.spawn(0.0,Vector3.ZERO,Vector2.ZERO,1.0,pigment)
	wake.clock = 1.65
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 7*Wake.S
	camera.position = Vector3(1.0,2.4,16)*Wake.S
	camera.current = true
	var single = await capture()
	wake.bodies[0].material_override.set_shader_parameter("shadow_strength",0.0)
	var unshadowed = await capture()
	wake.bodies[0].material_override.set_shader_parameter("shadow_strength",1.0)
	wake.spawn(0.0,Vector3(5.3,0,0),Vector2.ZERO,1.0,pigment)
	# Nur den Empfänger abbilden, damit die breitere Silhouette des Werfers keine Pixel verdeckt.
	wake.bodies[1].layers = 2
	camera.cull_mask = 1
	var pair = await capture()
	wake.source[1].x -= 10.6
	wake.last_draw = -INF
	var downstream = await capture()
	var false_shadows = 0
	var internal = 0
	var mutual = 0
	var sampled = 0
	# Nur die linke Hälfte des Empfängers messen, weit außerhalb der Silhouette des zweiten Körpers.
	var center = camera.unproject_position(wake.bodies[0].position)/root.get_visible_rect().size
	var cx = int(center.x*single.get_width())
	var cy = int(center.y*single.get_height())
	for y in range(cy-45,cy+45):
		for x in range(cx-54,cx):
			var bright = unshadowed.get_pixel(x,y).get_luminance()
			var alone = single.get_pixel(x,y).get_luminance()
			if bright<0.08: continue
			sampled+=1
			if bright-alone>0.035: internal+=1
			if alone-downstream.get_pixel(x,y).get_luminance()>0.012: false_shadows+=1
			if alone-pair.get_pixel(x,y).get_luminance()>0.012: mutual+=1
	wake.clock = Wake.LIFE+0.5
	await capture()
	print("Beleuchtete Proben %d · im Eigenschatten %d · zusätzlich durch Nachbarwolke verdunkelt %d · auf der Gegenseite %d" % [sampled,internal,mutual,false_shadows])
	var expired = wake.living.is_empty()
	var peak = await camera_retreat()
	print("Größte mediane Helligkeitsänderung im Kern bei der Kamerarückfahrt: %.5f" % peak)
	quit(0 if peak<0.007 and sampled>400 and internal>sampled*0.5 and mutual>150 and false_shadows<sampled*0.02 and expired else 1)

## Eine eingefrorene Fahne trennt Sprünge bei der Kamerabewegung von der Entwicklung der Wolke.
func camera_retreat():
	wake.clear()
	wake.bodies[1].layers = 1
	wake.rng.seed = 743
	camera.environment.background_color = Color("#555762")
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	sun.look_at_from_position(Vector3(4,4,0.2)*10,Vector3.ZERO)
	wake.set_sun(sun)
	for i in 12:
		var offset = Vector3((i%4)*1.15-1.6,0,floori(i/4.0)*1.1-1.0)
		wake.spawn(0.06*i,offset,Vector2.ZERO,1.0,Color("#a69785"))
	wake.clock = 2.7
	var previous = PackedFloat32Array()
	var peak = 0.0
	var target = Vector3(2,1.1,1)*Wake.S
	for frame in 201:
		var t = frame/200.0
		var angle = (t-0.5)*1.4
		var arm = Vector3(sin(angle),0.20,cos(angle))*(10+t*16)*Wake.S
		camera.look_at_from_position(target+arm,target)
		if frame==0: await capture()
		await process_frame
		await RenderingServer.frame_post_draw
		var image = root.get_texture().get_image()
		image.resize(128,72,Image.INTERPOLATE_BILINEAR)
		var values = PackedFloat32Array()
		var differences = PackedFloat32Array()
		for y in range(32,40):
			for x in range(58,70):
				var value = image.get_pixel(x,y).get_luminance()
				if not previous.is_empty(): differences.append(absf(value-previous[values.size()]))
				values.append(value)
		if not differences.is_empty():
			differences.sort()
			peak = maxf(peak,differences[differences.size()>>1])
		previous = values
	return peak
