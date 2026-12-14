extends SceneTree
## Vergleichbare Fahraussichten aus dem laufenden Spiel. Das Zielverzeichnis als Argument übergeben.

const SAMPLES = [
	["circuit",0.30,"wald"],["maryhill",0.62,"steppe"],
	["pikes_peak",0.10,"bergwald"],["pikes_peak",0.79,"gipfel"],
	["eifel",410./5200.,"feldweg"],["eifel",905./5200.,"muehlenbach"],["eifel",1510./5200.,"mischwald"]]

func _initialize():
	call_deferred("capture")

func capture():
	var args = OS.get_cmdline_user_args()
	if args.size() != 1 or DisplayServer.get_name() == "headless":
		push_error("Grafikfenster und ein Zielverzeichnis als Argument erforderlich.")
		quit(1)
		return
	var output = ProjectSettings.globalize_path(args[0])
	if DirAccess.make_dir_recursive_absolute(output) != OK:
		push_error("Zielverzeichnis kann nicht angelegt werden.")
		quit(1)
		return
	var game = load("res://main.tscn").instantiate()
	game.save_path = OS.get_temp_dir().path_join("rallye-fotopunkte-%d.cfg" % OS.get_process_id())
	root.add_child(game)
	game.set_physics_process(false)
	var failed = false
	for sample in SAMPLES:
		await game.menu_action("tracks")
		await game.menu_action("stage/"+sample[0])
		await game.menu_action("start")
		game.state = "racing"
		var count = game.course.points.size()
		game.place_car(roundi((count-1 if game.course.open_stage else count)*sample[1]))
		game.message("",0)
		game.ui.set_hud(false)
		for frame in 18: await process_frame
		await RenderingServer.frame_post_draw
		var path = output.path_join(sample[2]+".jpg")
		if root.get_texture().get_image().save_jpg(path,0.93) != OK:
			failed = true
			push_error("Bild konnte nicht gespeichert werden: "+path)
		else: print(path)
	DirAccess.remove_absolute(game.save_path)
	quit(1 if failed else 0)
