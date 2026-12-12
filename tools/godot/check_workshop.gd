extends SceneTree
## Prüft Garage, wirksame Abstimmung und Messläufe mit einem eigenen Spielstand.
const Setup = preload("res://workshop/setup.gd")
const Dyno = preload("res://workshop/dyno.gd")
const Car = preload("res://scripts/car.gd")
var game
var failed = false
var path = OS.get_temp_dir().path_join("rallye-werkstatt-%d.cfg" % OS.get_process_id())

func _initialize():
	call_deferred("run")

func check(ok, description):
	print(("OK  " if ok else "FEHLER  ")+description)
	if not ok: failed = true

func open_game():
	game = load("res://main.tscn").instantiate()
	game.save_path = path
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	await game.menu_action("garage")

func complete(bench, dt):
	for i in ceili(120/dt):
		bench.advance(dt)
		if not bench.running: break

func dynamics(base):
	var s = Setup.build(base,{"springFront":3,"arbRear":2,"dampingRatio":2,"toeFront":2,"brakeFront":-4})
	var tuned = Car.new(s)
	var stock = Car.new(base)
	tuned.body_roll = 0.02
	stock.body_roll = tuned.body_roll
	tuned.update_loads()
	stock.update_loads()
	check(tuned.wheel_load[1] > stock.wheel_load[1] and tuned.wheel_load[3] > stock.wheel_load[3],
		"Härtere Vorderfedern und hinterer Stabilisator ändern Radlasten")
	check(tuned.damping[0] > stock.damping[0] and tuned.damping[2] > stock.damping[2],
		"Dämpfungsmaß und Federrate bestimmen Nick- und Wankdämpfung")
	var input = {"steer":0,"gas":0,"brake":1,"handbrake":false}
	for c in [tuned,stock]:
		c.reset(Vector2.ZERO,0)
		c.vx = 20*Car.SCALE
		c.wheel_omega.fill(20/base.tireRadius)
		c.brake_level = 1
		c.step(Dyno.H,input,game.course.data.surfaces.road,Vector2.ZERO)
	check(tuned.steer_wheel[0] > 0 and is_equal_approx(tuned.steer_wheel[0],-tuned.steer_wheel[1]),"Vorspur wirkt gegensinnig auf die Vorderräder")
	check(tuned.wheel_omega[2] < stock.wheel_omega[2],"Mehr Bremsmoment hinten verzögert das Hinterrad stärker")
	var open = Car.new(Setup.build(base,{"diffLockFront":-10,"centerLock":-10}))
	var locked = Car.new(Setup.build(base,{"diffLockFront":5,"centerLock":-10}))
	for c in [open,locked]:
		c.gear = 4
		c.throttle = 1
		c.wheel_omega.fill(70)
		c.wheel_omega[0] += 5
		c.drivetrain(Dyno.H)
	check(locked.wheel_torque[1] > open.wheel_torque[1] and locked.wheel_torque[0] < open.wheel_torque[0],"Differentialsperre verteilt Antriebsmoment um")

func run():
	await open_game()
	var gi = game.workshop.get_node("Raumlicht")
	var bindings = gi.light_data.get_user_count()
	var bound = 0
	for i in bindings:
		var panel = gi.get_node_or_null(gi.light_data.get_user_path(i))
		if panel is MeshInstance3D and panel.mesh is BoxMesh and panel.mesh.add_uv2: bound += 1
	check(bound > 0 and bound == bindings and not gi.light_data.get_lightmap_textures().is_empty(),
		"Der Werkstatt-Lichtatlas erreicht alle beim Backen gespeicherten Flächen")
	# Der Headless-Treiber speichert keine Lichtproben im RenderingServer.
	if DisplayServer.get_name() != "headless":
		check(not gi.light_data.get("probe_data").points.is_empty(),"Lichtproben für das Fahrzeug geladen")
	var base = Car.VEHICLES.data.groupB
	check(game.workshop.is_visible_in_tree() and not game.get_node("Track").visible and game.camera.environment == game.workshop.environment,"Werkstatt, Fahrzeug und Innenbeleuchtung aktiv")
	game.handle_key(KEY_DOWN)
	game.handle_key(KEY_ENTER)
	game.handle_key(KEY_ENTER)
	game.handle_key(KEY_RIGHT)
	check(game.service.draft.get("springFront",0) == 1 and game.car.spec.springFront == base.springFront,"Fahrwerk per Tastatur als Entwurf geändert")
	# Echte Schaltfläche bedienen und anschließend mit dem Gamepad zurücknavigieren.
	var plus = game.ui.buttons[0].get_parent().get_child(2)
	plus.pressed.emit()
	check(game.service.draft.springFront == 2,"Plus-Schaltfläche ändert genau einen Schritt")
	var back = InputEventJoypadButton.new()
	back.button_index = JOY_BUTTON_B
	back.pressed = true
	game._input(back)
	game.menu_action("drive_setup")
	game.menu_action("plus/finalDrive")
	game.handle_key(KEY_ESCAPE)
	game.menu_action("apply")
	check(game.car.spec.springFront == base.springFront+4000 and is_equal_approx(game.car.spec.finalDrive,base.finalDrive+0.1),"Übernehmen aktiviert beide Baugruppen im Fahrmodell")
	game.menu_action("setup")
	game.menu_action("standard")
	game.handle_key(KEY_ESCAPE)
	check(game.car.spec.springFront == base.springFront+4000,"Verwerfen erhält die bisherige Abstimmung")
	game.menu_action("switch")
	check(game.car.spec.id == "compact" and game.car.spec.springFront == Car.VEHICLES.data.compact.springFront,"Getrennte Abstimmung je Fahrzeug")
	game.menu_action("setup")
	game.menu_action("drive_setup")
	check(game.ui.buttons.size() == 4,"Fronttriebler zeigt nur die angetriebene Vorderachse an")
	game.menu_action("cancel")
	game.menu_action("dyno")
	game.menu_action("run")
	game._physics_process(1.0/60)
	game._process(0.1)
	var sound = game.get_node("Sound")
	check(sound.current_id == "compact" and sound.load_amount > 0.1 and sound.rpm > game.car.rpm,
		"Prüfstand gibt Drehzahl und Last der laufenden Messung an den Kompaktmotor")
	game.handle_key(KEY_ESCAPE)
	check(not game.service.bench.running and game.service.last_runs.is_empty(),"Abgebrochener Lauf wird nicht als Vergleich gespeichert")
	game.handle_key(KEY_LEFT)
	check(game.car.spec.id == "groupB","Fahrzeugwechsel mit ← zurück")
	game.menu_action("dyno")
	game.menu_action("run")
	for i in 7200:
		game._physics_process(1.0/60)
		if not game.service.bench.running: break
	var bench = game.service.bench
	check(bench.samples.size() > 80 and not bench.running and bench.peak_power.y > 0 and game.service.last_runs.has(base.id),"Vollständiger Messlauf mit Kurven und Spitzenwerten")
	check(absf(bench.motor.rpm-base.maxRpm) < 20 and is_equal_approx(bench.power,bench.torque*bench.drum_speed/1000),"Messende am Begrenzer und P = M · ω an der Rolle")
	print("Gruppe B, Achse %.2f · %.1f kW bei %.0f 1/min · %.0f Nm bei %.0f 1/min · %.2f s" % [game.car.spec.finalDrive,bench.peak_power.y,bench.peak_power.x,bench.peak_torque.y,bench.peak_torque.x,bench.elapsed])
	game.menu_action("run")
	check(game.service.chart.previous.size() > 80 and bench.samples.is_empty(),"Neuer Lauf behält die abgeschlossene Vergleichskurve")
	game.start_race()
	check(game.state == "countdown" and not bench.running and game.get_node("Track").visible and not game.workshop.visible and not game.camera.environment and game.car.rpm == base.idleRpm,"Rennstart beendet die Messung und stellt Strecke und Fahrzeug wieder her")
	dynamics(base)
	for id in ["compact","groupB","wrc","wrc27"]:
		var car_base = Car.VEHICLES.data[id]
		var factory = Dyno.new()
		var repeat = Dyno.new()
		var short_axle = Dyno.new()
		factory.start(car_base)
		repeat.start(car_base)
		short_axle.start(Setup.build(car_base,{"finalDrive":5}))
		complete(factory,1.0/30)
		complete(repeat,1.0/90)
		complete(short_axle,1.0/60)
		check(factory.samples == repeat.samples and not factory.running,"%s · wiederholbare Kurve unabhängig von der Bildrate" % car_base.name)
		check(short_axle.peak_torque.y > factory.peak_torque.y and short_axle.elapsed < factory.elapsed,"%s · kürzere Achse erhöht Rollenmoment und verkürzt den Hochlauf" % car_base.name)
	check(Setup.clean(base,{"brakeFront":999,"toeRear":"kaputt","xyz":3}) == {"brakeFront":8},"Ungültige Spielstandwerte werden begrenzt oder ignoriert")
	game.free()
	await open_game()
	check(game.car.spec.springFront == base.springFront+4000,"Abstimmung aus Spielstand nach Neustart geladen")
	game.menu_action("setup")
	game.menu_action("standard")
	game.menu_action("apply")
	check(game.car.spec == base,"Werkszustand vollständig wiederhergestellt")
	game.free()
	DirAccess.remove_absolute(path)
	quit(1 if failed else 0)
