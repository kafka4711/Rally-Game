extends SceneTree
## Mit Grafikfenster starten. Gemessen wird der erste Baumkontakt jedes Wagenmodells.
const SAMPLE_FRAMES = 31

func _initialize():
	if DisplayServer.get_name() == "headless":
		printerr("Diese Messung benötigt einen aktiven Grafikrenderer.")
		quit(1)
		return
	call_deferred("run")

func run():
	var game = load("res://main.tscn").instantiate()
	game.save_path = OS.get_temp_dir().path_join("rallye-aufprall-%d.cfg" % OS.get_process_id())
	root.add_child(game)
	game.set_physics_process(false)
	var failed = false
	for id in ["groupB","compact"]:
		game.select_car(id)
		game.start_race()
		var car = game.car
		var tree = game.course.data.colliders[0]
		var position = Vector2(tree[0]-tree[2]-car.spec.length*0.5+0.12*car.SCALE,tree[1]+0.25*car.SCALE)
		car.reset(position,0)
		game.state = "racing"
		car.z = game.course.height_at(car.x,car.y)
		game.pose(0)
		for frame in 45: await RenderingServer.frame_post_draw
		var typical = PackedFloat64Array()
		var last = Time.get_ticks_usec()
		for frame in SAMPLE_FRAMES:
			await RenderingServer.frame_post_draw
			var now = Time.get_ticks_usec()
			typical.append((now-last)/1000.0)
			last = now
		car.vx = 17*car.SCALE
		var start = Time.get_ticks_usec()
		game.course.collide(car)
		var contact_done = Time.get_ticks_usec()
		game.pose(0)
		var pose_done = Time.get_ticks_usec()
		var impact = PackedFloat64Array()
		for frame in 5:
			await RenderingServer.frame_post_draw
			var now = Time.get_ticks_usec()
			impact.append((now-last)/1000.0)
			last = now
		typical.sort()
		print("%s: Kontakt %d µs, Darstellung %d µs, Stauchung %.3f m" % [
			id,contact_done-start,pose_done-contact_done,car.damage.worst])
		print("Bildzeit vor Treffer (Median) %.2f ms, fünf Bilder ab Treffer (ms) %s" % [
			typical[SAMPLE_FRAMES >> 1],impact])
		failed = failed or car.damage.worst <= 0
	quit(1 if failed else 0)
