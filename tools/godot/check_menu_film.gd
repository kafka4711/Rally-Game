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
	check_navigation(game)
	check(root.get_camera_3d() == film.lens and film.hero.scene_file_path == "res://assets/compact.scn"
		and game.car.spec.id == "compact","Filmkamera übernimmt den gespeicherten Kompaktwagen")
	game._process(1.0/60)
	check(not game.get_node("Sound").playing and not game.get_node("Sound").turbo.playing,
		"Der Menüfilm läuft ohne Motor- und Turbogeräusche")
	var initial_clock = film.clock
	var initial_position = film.rig.position
	var initial_world_time = Engine.time_scale
	for i in 60: film.advance(1.0/60)
	check(is_equal_approx(film.clock-initial_clock,film.SLOW_MOTION) and initial_world_time == Engine.time_scale
		and initial_position.distance_to(film.rig.position) > 20,"Zeitlupe bewegt nur den Menüwagen")
	await game.menu_action("garage")
	game.switch_car(-1)
	await game.menu_action("main")
	var driver = film.driver
	check(driver.car.spec.id=="groupB" and film.hero.scene_file_path.ends_with("/groupB.scn"),"Garage wechselt Modell und Fahrphysik des Menüwagens")
	for i in 60: film.advance(1.0/60)
	check(absf(driver.slip_angle) > deg_to_rad(15) and film.trail.active > 10,
		"Die erste Kehre zeigt Reifenschlupf und Staub")
	var pose = film.rig.position
	film.advance(1.0/144)
	check(film.rig.position.distance_to(pose) > 0.01,"Flüssige Bewegung auch zwischen zwei Physikschritten")
	check_pan(film)
	check_laps(film)
	for action in ["settings","garage","tracks"]:
		await game.menu_action(action)
		check(not film.visible and not game.ui.home.visible and root.get_camera_3d() == game.camera,"Spielkamera aktiv · "+action)
		await game.menu_action("main")
		check(film.visible and game.ui.home.visible and root.get_camera_3d() == film.lens,"Zurück zur Filmkamera · "+action)
	for id in ["compact","wrc","wrc27","groupB"]:
		await game.menu_action("garage")
		game.switch_car(1)
		await game.menu_action("main")
		check(film.hero.scene_file_path==game.MODELS[id].resource_path and film.driver.car.spec==game.car.spec,
			"Modell und Abstimmung aus der Garage · "+id)
		if id!="groupB": check_laps(film)
		if game.car.spec.has("liveries"):
			var same_driver = film.driver
			await game.menu_action("garage")
			game.next_livery()
			await game.menu_action("main")
			check(same_driver==film.driver and film.paint_index==game.livery_index()
				and matching_paint(game,film.hero),"Folien und Lackfarbe folgen der Auswahl · "+id)
	await game.menu_action("drive")
	var stopped = film.clock
	game.get_node("Sound").muted = true
	game._process(0.016)
	check(not film.visible and not game.ui.home.visible and stopped == film.clock and game.state == "countdown"
		and game.elapsed == 0 and game.car.spec.id == "groupB","Rennstart mit gewähltem Fahrzeug und angehaltenem Film")
	# Der Audiomixer gibt die Klangbank unabhängig von der Bildrate frei.
	var sound = game.get_node("Sound")
	var bank = weakref(sound.bank) if sound.bank else null
	game.queue_free()
	await process_frame
	await process_frame
	if bank:
		var deadline = Time.get_ticks_msec()+1000
		while bank.get_ref() and Time.get_ticks_msec()<deadline:
			await process_frame
		check(bank.get_ref()==null,"Audiomixer gibt die Klangbank nach dem Spielende frei")
	DirAccess.remove_absolute(path)
	quit(1 if failed else 0)

func check_navigation(game):
	var ui = game.ui
	var home = ui.home
	var left = 0.0
	var row = home.visible and not ui.panel.visible
	for b in ui.buttons:
		row = row and b.position.x>=left and b.position.y==ui.buttons[0].position.y and b.position.y>home.size.y*.75
		left = b.get_rect().end.x
	check(row and left<=home.size.x,"Hauptmenü steht vollständig in einer Zeile am unteren Bildrand")
	game.handle_key(KEY_LEFT)
	var wraps = ui.buttons[ui.selected].get_meta("action")=="quit"
	game.handle_key(KEY_D)
	var stick = InputEventJoypadMotion.new()
	stick.axis = JOY_AXIS_LEFT_X
	stick.axis_value = 1.0
	game._input(stick)
	game._input(stick)
	var horizontal = ui.selected==1 and home.active==1
	stick.axis_value = 0.0
	game._input(stick)
	var pad = InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_DPAD_LEFT
	pad.pressed = true
	game._input(pad)
	pad.pressed = false
	game._input(pad)
	check(wraps and horizontal and ui.selected==0 and home.pad,"Pfeile, A/D, Stick und Steuerkreuz wählen horizontal ohne Wiederholung")
	game.handle_key(KEY_F1)
	var opened = home.info.visible
	game.handle_key(KEY_ESCAPE)
	check(opened and not home.info.visible and ui.selected==0,"Steuerungshilfe öffnet und schließt ohne Auswahlwechsel")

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
		var point = film.lens.unproject_position(film.hero.global_position)/root.get_visible_rect().size
		composed = composed and point.x>0.49 and point.x<0.61 and point.y>.4 and point.y<.64
	check(composed and max_speed<15 and max_accel<45,"Wagen mittig über der Menüleiste · Schwenk %.1f°/s, Beschleunigung %.1f°/s²" % [max_speed,max_accel])

func matching_paint(game, hero):
	var scheme = game.car.spec.liveries[game.livery_index()]
	var painted = 0
	for node in hero.find_children("*","MeshInstance3D",true,false):
		for i in node.mesh.get_surface_count():
			var base = node.mesh.surface_get_material(i)
			if not base or not scheme.colors.has(base.resource_name): continue
			var mat = node.get_active_material(i)
			var color = Color.hex((int(scheme.colors[base.resource_name])<<8)|0xff)
			color.a = base.albedo_color.a
			if not mat.albedo_color.is_equal_approx(color) or mat.albedo_texture!=(base.albedo_texture if scheme.get("texture",true) else null): return false
			painted += 1
	return painted>0
