extends SceneTree
## Startet die konfigurierte Einstiegsszene mit einem isolierten Spielstand.
var save_path = OS.get_temp_dir().path_join("rallye-start-%d.cfg" % OS.get_process_id())

func _initialize():
	node_added.connect(isolate_save)
	call_deferred("run")

func isolate_save(node):
	if node.scene_file_path == "res://startup/loading.tscn":
		node.save_path = save_path

func run():
	var ok = await start_once("circuit")
	if ok: ok = await start_once("pikes_peak")
	unload_current_scene()
	await process_frame
	await process_frame
	if FileAccess.file_exists(save_path): DirAccess.remove_absolute(save_path)
	quit(0 if ok else 1)

func start_once(track: String) -> bool:
	var config = ConfigFile.new()
	config.set_value("rennen","strecke",track)
	if config.save(save_path) != OK: return false
	var entry = ProjectSettings.get_setting("application/run/main_scene")
	if change_scene_to_file(entry) != OK: return false
	var saw_loading = false
	var saw_complete = false
	var last_progress = 0.0
	var deadline = Time.get_ticks_msec() + 60000
	while Time.get_ticks_msec() < deadline:
		await process_frame
		if not current_scene or not current_scene.is_node_ready(): continue
		if current_scene.scene_file_path == "res://main.tscn":
			var game = current_scene
			if not saw_loading or not saw_complete or not game.can_process(): break
			if game.state != "menu" or game.course.id != track: break
			game.handle_key(KEY_ENTER)
			await game.iris.finished
			await process_frame
			if game.state != "countdown": break
			print("OK  Ladebildschirm, Spielstand und Rennstart · ",track)
			return true
		if not current_scene is CanvasLayer: continue
		saw_loading = true
		var bar = current_scene.progress
		if bar.value < last_progress: break
		last_progress = bar.value
		saw_complete = is_equal_approx(bar.value,bar.max_value)
	push_error("Startprüfung fehlgeschlagen: "+track)
	return false
