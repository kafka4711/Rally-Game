extends SceneTree
## Ein Profil pro Aufruf, damit alle Messungen mit demselben Fahrzeugzustand beginnen.
const Preferences = preload("res://settings/preferences.gd")

func _initialize():
	call_deferred("run")

func run():
	var args = OS.get_cmdline_user_args()
	var dusk = args.has("--daemmerung")
	if dusk: args.remove_at(args.find("--daemmerung"))
	var weather = 0
	for flag in ["--regen","--schnee"]:
		if args.has(flag):
			weather = 1 if flag=="--regen" else 2
			args.remove_at(args.find(flag))
			break
	if DisplayServer.get_name()=="headless" or args.size()!=1 or args[0] not in Preferences.PROFILES:
		push_error("Grafikfenster und Profil als Argument erforderlich (Leistung, Ausgewogen oder Hoch).")
		quit(1)
		return
	var game = load("res://main.tscn").instantiate()
	game.save_path = OS.get_temp_dir().path_join("rallye-grafiktest-%d.cfg" % OS.get_process_id())
	root.add_child(game)
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1280,720)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	game.options.change("graphics_profile",args[0])
	game.get_node("Sound").muted = true
	if weather: game.set_weather(weather)
	if dusk: game.set_dusk(true)
	game.ui.root.hide()
	await game.menu_action("drive")
	game.set_physics_process(false)
	game.set_process(false)
	game.state = "racing"
	game.place_car(150)
	var car = game.car
	var course = game.course
	var effects = game.get_node("Effects")
	var samples = PackedFloat64Array()
	var inputs = {"gas":0.0,"brake":0.0,"handbrake":false,"steer":0.0}
	var previous = Time.get_ticks_usec()
	for tick in 330:
		var near = int(course.nearest(car.x,car.y).x)
		var aim = course.points[(near+7)%course.points.size()]-Vector2(car.x,car.y)
		inputs.steer = clampf(angle_difference(car.heading,aim.angle())*2.9,-1.0,1.0)
		inputs.gas = clampf((16.0-car.speed/car.SCALE)*0.45,0.0,1.0)
		inputs.handbrake = tick>=208 and tick<226
		car.drive_on(course,1.0/60,inputs)
		game.scenery.update_people(1.0/60,car)
		effects.update(1.0/60,car)
		game.pose(1.0/60)
		game._process(1.0/60)
		await RenderingServer.frame_post_draw
		var now = Time.get_ticks_usec()
		if tick>=70: samples.append((now-previous)/1000.0)
		previous = now
	var total = 0.0
	var late = 0
	for ms in samples:
		total += ms
		if ms>1000.0/60: late += 1
	samples.sort()
	print("%s · %.1f FPS · %d Bilder über 16,67 ms · P99 %.2f ms" % [game.WEATHER_NAMES[weather],1000*samples.size()/total,late,samples[257]])
	if dusk: print("Abenddämmerung mit Fahrzeuglicht")
	print("%s · %s · %d Bilder · Median %.2f ms · P90 %.2f ms" % [game.options.value("graphics_profile"),root.size,samples.size(),samples[130],samples[234]])
	var path = game.save_path
	game.free()
	DirAccess.remove_absolute(path)
	quit()
