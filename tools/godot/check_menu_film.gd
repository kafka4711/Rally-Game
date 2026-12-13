extends SceneTree
## Prüft die Filmkamera und den Wechsel zwischen Menü, Fahrzeugwahl und Rennen.
var failed = false

func _initialize():
	call_deferred("run")

func check(ok, description):
	print(("OK  " if ok else "FEHLER  ")+description)
	if not ok: failed = true

func run():
	var game = load("res://main.tscn").instantiate()
	var path = OS.get_temp_dir().path_join("rallye-menue-%d.cfg" % OS.get_process_id())
	var save = ConfigFile.new()
	save.set_value("garage","car","compact")
	save.save(path)
	game.save_path = path
	root.add_child(game)
	var film = game.menu_film
	check(root.get_camera_3d() == film.lens and film.hero.scene_file_path == "res://assets/groupB.scn"
		and game.car.spec.id == "compact","Filmkamera zeigt Gruppe B bei gewähltem Kompaktwagen")
	game._process(1.0/60)
	check(not game.get_node("Sound").playing and not game.get_node("Sound").turbo.playing,
		"Der Menüfilm läuft ohne Motor- und Turbogeräusche")
	var initial_clock = film.clock
	var initial_position = film.hero.position
	var initial_world_time = Engine.time_scale
	for i in 60: film.advance(1.0/60)
	check(is_equal_approx(film.clock-initial_clock,film.SLOW_MOTION) and initial_world_time == Engine.time_scale
		and initial_position.distance_to(film.hero.position) > 20,"Zeitlupe bewegt nur den Menüwagen")
	var driver = film.driver
	check(absf(driver.slip_angle) > deg_to_rad(15) and film.trail.active > 10,
		"Die erste Kehre zeigt Reifenschlupf und Staub")
	var pose = film.hero.position
	film.advance(1.0/144)
	check(film.hero.position.distance_to(pose) > 0.01,"Flüssige Bewegung auch zwischen zwei Physikschritten")
	check_pan(film)
	check_laps(film)
	for action in ["settings","garage","tracks"]:
		await game.menu_action(action)
		check(not film.visible and root.get_camera_3d() == game.camera,"Spielkamera aktiv · "+action)
		await game.menu_action("main")
		check(film.visible and root.get_camera_3d() == film.lens,"Zurück zur Filmkamera · "+action)
	await game.menu_action("drive")
	var stopped = film.clock
	game.get_node("Sound").muted = true
	game._process(0.016)
	check(not film.visible and stopped == film.clock and game.state == "countdown"
		and game.elapsed == 0 and game.car.spec.id == "compact","Rennstart mit gewähltem Fahrzeug und angehaltenem Film")
	game.queue_free()
	await process_frame
	await process_frame
	DirAccess.remove_absolute(path)
	quit(1 if failed else 0)

func check_laps(film):
	var driver = film.driver
	var laps = 0
	var max_error = 0.0
	var max_slip = 0.0
	var accelerated = false
	var braked = false
	var countersteered = false
	var recovered = false
	for i in 60*120:
		var old = driver.progress
		film.simulate_step()
		var car = driver.car
		var point = Vector3(car.x,0,car.y)/driver.S
		max_error = maxf(max_error,point.distance_to(film.road.center(driver.progress)))
		max_slip = maxf(max_slip,absf(driver.slip_angle))
		accelerated = accelerated or (car.throttle > 0.7 and car.ax > 2)
		braked = braked or (car.brake_level > 0.2 and car.ax < -2)
		if absf(driver.slip_angle) > deg_to_rad(12) and car.yaw_rate*car.steer_angle < -0.02:
			countersteered = true
		if countersteered and absf(driver.slip_angle) < deg_to_rad(3): recovered = true
		if driver.progress < old-film.road.length*0.5: laps += 1
		if laps == 5: break
	check(accelerated and braked,"Gas und Betriebsbremse bewirken messbare Beschleunigung und Verzögerung")
	check(countersteered and recovered,"Vorderräder lenken gegen die Gierbewegung und der Wagen fängt den Drift ab")
	check(laps == 5 and max_error < film.road.ROAD_EDGE-driver.car.spec.trackRear/2-0.15,
		"%d Runden · maximal %.2f m Abstand zur Mittellinie · %.1f° Driftwinkel" % [laps,max_error,rad_to_deg(max_slip)])

## Über mehr als eine Filmrunde die horizontalen Schwenks samt Naht am Schleifenende erfassen.
func check_pan(film):
	var old = film.lens.rotation.y
	var last_speed = 0.0
	var max_accel = 0.0
	var max_speed = 0.0
	var composed = true
	for tick in 6400:
		film.advance(1.0/60)
		var heading = film.lens.rotation.y
		var speed = rad_to_deg(angle_difference(old,heading))*60
		if tick>3: max_accel = maxf(max_accel,absf(speed-last_speed)*60)
		max_speed = maxf(max_speed,absf(speed))
		last_speed = speed
		old = heading
		var x = film.lens.unproject_position(film.hero.global_position).x/root.get_visible_rect().size.x
		composed = composed and x>0.60 and x<0.73
	check(composed and max_speed<15 and max_accel<45,"Wagen im rechten Bilddrittel · Schwenk %.1f°/s, Beschleunigung %.1f°/s²" % [max_speed,max_accel])
