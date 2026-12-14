extends SceneTree
## Mit --fixed-fps 120 starten: zwei sichtbare Bilder je Physikschritt.
var failed = false
var path = OS.get_temp_dir().path_join("rallye-fahrbild-%d.cfg" % OS.get_process_id())

func _initialize():
	call_deferred("run")

func check(ok, caption):
	print(("OK  " if ok else "FEHLER  ")+caption)
	failed = failed or not ok

func press(key, down):
	var event = InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func run():
	var game = load("res://main.tscn").instantiate()
	game.save_path = path
	root.add_child(game)
	game.start_race()
	game.state = "racing"
	game.options.camera_shake = 0
	for mode in 4:
		game.place_car(3)
		game.camera_mode = mode
		var car = game.car
		var velocity = Vector2.from_angle(car.heading)*13*car.SCALE
		car.vx = velocity.x
		car.vy = velocity.y
		car.wheel_omega.fill(13/car.spec.tireRadius)
		for frame in 30: await process_frame
		press(KEY_W,true)
		var last = game.model.position
		var last_tick = Engine.get_physics_frames()
		var intermediate = 0
		var stalls = 0
		var mount_error = 0.0
		var steered = false
		for frame in 120:
			if frame == 60: press(KEY_D,true)
			if frame == 90: press(KEY_D,false)
			await process_frame
			if Engine.get_physics_frames() == last_tick: intermediate += 1
			if game.model.position.distance_to(last) < 0.001: stalls += 1
			steered = steered or (game.inputs.gas > 0 and absf(car.steer_angle) > 0.005)
			if mode >= 2:
				var eye = game.views.eye if mode == 2 else game.views.hoodEye
				mount_error = maxf(mount_error,game.camera.position.distance_to(game.body.to_global(eye)))
			last_tick = Engine.get_physics_frames()
			last = game.model.position
		check(intermediate > 0 and stalls == 0 and steered and mount_error < 0.001,
			"%s: %d Zwischenbilder, %d stehende Bilder bei fahrendem Auto" % [game.CAMERAS[mode],intermediate,stalls])
		press(KEY_W,false)
	game.place_car(150)
	var target = Vector3(game.car.x,game.car.z,game.car.y)
	game.motion.draw(game,0.25)
	check(game.model.position.is_equal_approx(target),"Checkpoint-Reset versetzt den Wagen ohne Zwischenfahrt")
	game.landing_shake = 1.0
	game.pose(0)
	game.options.camera_shake = 1
	game.camera_mode = 0
	game.snap = true
	game._process(0.01)
	var rest = game.chase_position
	for i in 30: game._process(0.01)
	check(game.chase_position.distance_to(rest) < 0.001 and absf(game.camera.position.y-rest.y) <= 1.001,
		"Landestoß wird einmal auf die ruhende Verfolgerkamera angewandt")
	game.free()
	if FileAccess.file_exists(path): DirAccess.remove_absolute(path)
	quit(1 if failed else 0)
