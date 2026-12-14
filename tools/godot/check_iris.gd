extends SceneTree
## Prüft Eingabesperre, kalten und warmen Garagenbesuch sowie den Rennstart hinter der Blende.
var failed = false

func _initialize(): call_deferred("run")

func check(ok, description):
	print(("OK  " if ok else "FEHLER  ")+description)
	if not ok: failed = true

func run():
	var game = load("res://main.tscn").instantiate()
	game.save_path = OS.get_temp_dir().path_join("rallye-blende-%d.cfg" % OS.get_process_id())
	root.add_child(game)
	var iris = game.iris
	game.ui.select(1)
	var confirm = InputEventJoypadButton.new()
	confirm.button_index = JOY_BUTTON_A
	confirm.pressed = true
	game._input(confirm)
	confirm.pressed = false
	game._input(confirm)
	game.menu_action("drive")
	game.handle_key(KEY_DOWN)
	var closed = false
	var loaded = false
	var assembled = false
	var covered = true
	var input_locked = game.ui.selected == 1 and not game.controls.held(JOY_BUTTON_A)
	var start_view: Transform3D
	var progress = -1.0
	while iris.busy:
		await process_frame
		if iris.aperture == 0: closed = true
		if iris.feedback.visible:
			loaded = true
			covered = covered and iris.aperture == 0 and iris.progress.value >= progress
			progress = iris.progress.value
		if game.state == "garage" and not assembled:
			assembled = true
			covered = covered and closed and iris.aperture == 0
			start_view = game.camera.transform
	check(input_locked and assembled and game.state == "garage","Doppelte Anforderung startet nur die Garage")
	check(closed and loaded and covered and is_equal_approx(progress,1),"Sichtbarer Aufbaufortschritt hinter geschlossener Blende")
	var workshop = game.workshop
	var opening_view = game.camera.position
	game._process(game.GARAGE_SHOT_SECONDS)
	var arrival = game.camera.transform
	game._process(0.1)
	check(start_view.origin.distance_to(opening_view)>0.1 and opening_view.distance_to(arrival.origin)>5
		and arrival.is_equal_approx(game.camera.transform),"Kamerafahrt beginnt beim Öffnen und mündet stetig in den Orbit")
	await game.menu_action("switch")
	check(not iris.busy and game.workshop == workshop and game.garage_shot == 0,"Fahrzeugwechsel bleibt in der Werkstattansicht")
	game.handle_key(KEY_ESCAPE)
	check(iris.busy and game.state=="garage","Escape schließt zuerst die Blende")
	await iris.finished
	game.menu_action("garage")
	var warm_load = false
	while iris.busy:
		await process_frame
		warm_load = warm_load or iris.feedback.visible
	check(game.workshop == workshop and not warm_load and game.garage_shot>0,"Zweiter Besuch nutzt die aufgebaute Garage mit neuer Anfahrt")
	await game.menu_action("main")
	game.menu_action("drive")
	var intact = true
	while iris.busy:
		if game.state=="countdown": intact = intact and is_equal_approx(game.countdown,game.COUNTDOWN)
		await process_frame
	check(intact and game.state=="countdown" and not iris.visible,"Der Countdown läuft erst bei freier Sicht")
	game.handle_key(KEY_ESCAPE)
	await game.menu_action("main")
	check(game.state=="menu" and root.get_camera_3d()==game.menu_film.lens,"Aus dem pausierten Rennen zurück zur Menükamera")
	DirAccess.remove_absolute(game.save_path)
	game.queue_free()
	await process_frame
	quit(1 if failed else 0)
