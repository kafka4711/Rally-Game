extends SceneTree
## Vergleichstafel mit identischer Projektion und Beleuchtung für alle WRC-Lackierungen.
const Game = preload("res://scripts/game.gd")
const Bodywork = preload("res://damage/bodywork.gd")
const VIEWS = [Vector3.BACK,Vector3.RIGHT,Vector3.UP,Vector3.LEFT]
var view = SubViewport.new()
var camera = Camera3D.new()

func _initialize():
	call_deferred("run")

func lamp(direction, tint, energy, shadows):
	var sun = DirectionalLight3D.new()
	view.add_child(sun)
	sun.look_at(-direction)
	sun.light_color = tint
	sun.light_energy = energy
	sun.shadow_enabled = shadows
	sun.directional_shadow_max_distance = 145
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.shadow_bias = 0.035

func studio():
	view.size = Vector2i(1200,600)
	view.own_world_3d = true
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	view.add_child(camera)
	var env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#969ea7")
	env.sky = Sky.new()
	env.sky.sky_material = ProceduralSkyMaterial.new()
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#dce4ef")
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 4
	env.ssao_enabled = RenderingServer.get_current_rendering_method()=="forward_plus"
	env.ssao_radius = 1.8
	camera.environment = env
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	lamp(Vector3(0.7,1,0.55),Color("#fff5ea"),1.65,true)
	lamp(Vector3(-0.9,0.7,-0.6),Color("#dfedff"),1.05,false)
	var floor_mesh = MeshInstance3D.new()
	floor_mesh.mesh = PlaneMesh.new()
	floor_mesh.mesh.size = Vector2(220,220)
	floor_mesh.position.y = -0.035
	var finish = StandardMaterial3D.new()
	finish.albedo_color = Color("#858b92")
	floor_mesh.material_override = finish
	view.add_child(floor_mesh)

func render_car(game, id, index, folder):
	var model = Game.MODELS[id].instantiate()
	view.add_child(model)
	game.configure_physics(id)
	game.save_data.set_value("garage","livery_"+id,index)
	Bodywork.new(model.find_child("Body"),10.5)
	game.apply_livery(model)
	var sheet = Image.create_empty(1900,1200,false,Image.FORMAT_RGB8)
	var center = Vector3(-1.4,8.2,0)
	for i in VIEWS.size():
		camera.size = 25.8 if i%2==0 else 21.3
		camera.look_at_from_position(center+VIEWS[i]*78,center,Vector3.FORWARD if i==2 else Vector3.UP)
		for j in 5: await RenderingServer.frame_post_draw
		var img = view.get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		var clip = Rect2i(0,0,1200,600) if i%2==0 else Rect2i(250,0,700,600)
		sheet.blit_rect(img,clip,Vector2i(i%2*1200,floori(i/2.0)*600))
	var path = folder.path_join("%s-%d.jpg" % [id,index])
	print(path)
	model.free()
	return sheet.save_jpg(path,0.97)==OK

func run():
	var args = OS.get_cmdline_user_args()
	if args.is_empty() or DisplayServer.get_name()=="headless" or DirAccess.make_dir_recursive_absolute(args[0])!=OK:
		push_error("Grafikfenster und Zielordner erforderlich.")
		quit(1)
		return
	studio()
	var game = Game.new()
	game.options = Game.Preferences.new(game)
	var ok = true
	for id in ["wrc","wrc27"]:
		for index in 2:
			if not await render_car(game,id,index,args[0]): ok = false
	game.ghost.free()
	game.preview.free()
	game.updater.free()
	game.free()
	quit(0 if ok else 1)
