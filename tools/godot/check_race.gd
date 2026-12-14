extends SceneTree
## Integrationstest mit Tastatureingaben und einem eigenen temporären Spielstand.

var game
var failed = false
var keys = {}
const DT = 1.0/60
var save_file = OS.get_temp_dir().path_join("rallye-test-%d.cfg" % OS.get_process_id())


func _initialize():
	call_deferred("run")

func check(condition, title):
	print(("OK  " if condition else "FEHLER  ")+title)
	if not condition: failed = true

func press(key, enabled):
	# Godot lässt beim Fokusverlust des Fensters alle Tasten los: dann erneut drücken
	if keys.get(key,false) == enabled and Input.is_key_pressed(key) == enabled: return
	keys[key] = enabled
	var event = InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = enabled
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func tap(key):
	press(key,true)
	press(key,false)

func pad(button, pressed = true):
	var event = InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func pad_tap(button):
	pad(button,true)
	pad(button,false)

func axis(which, value):
	var event = InputEventJoypadMotion.new()
	event.axis = which
	event.axis_value = value
	Input.parse_input_event(event)
	Input.flush_buffered_events()

## Gamepad: Pedale, Stick, Handbremse, Schalten, Kamera, Menüs (im laufenden Rennen aufrufen).
func check_gamepad():
	var g = game
	axis(JOY_AXIS_TRIGGER_RIGHT,0.5)
	axis(JOY_AXIS_LEFT_X,-1.0)
	pad(JOY_BUTTON_A)
	g._physics_process(DT)
	check(absf(g.inputs.gas-0.45/0.95) < 0.001 and g.inputs.steer == -1 and g.inputs.handbrake,"Gamepad: Gaspedal stufenlos, Stick lenkt, ✕ Handbremse")
	axis(JOY_AXIS_TRIGGER_RIGHT,0.0)
	axis(JOY_AXIS_TRIGGER_LEFT,1.0)
	axis(JOY_AXIS_LEFT_X,0.1)
	pad(JOY_BUTTON_A,false)
	g._physics_process(DT)
	check(g.inputs.brake == 1 and g.inputs.gas == 0 and g.inputs.steer == 0 and not g.inputs.handbrake,"Gamepad: Bremspedal, Totzone am Stick")
	axis(JOY_AXIS_TRIGGER_LEFT,0.0)
	axis(JOY_AXIS_LEFT_X,0.0)
	var mode = g.camera_mode
	pad_tap(JOY_BUTTON_DPAD_RIGHT)
	var next_mode = g.camera_mode
	pad_tap(JOY_BUTTON_DPAD_LEFT)
	pad(JOY_BUTTON_DPAD_DOWN)
	var back = g.controls.look_back()
	pad(JOY_BUTTON_DPAD_DOWN,false)
	check(next_mode == (mode+1)%4 and g.camera_mode == mode and back,"Gamepad: Kamera mit dem Kreuz, Rückblick mit ↓")
	# Automatik: Schultertasten schalten nicht
	g.place_car(150)
	pad_tap(JOY_BUTTON_RIGHT_SHOULDER)
	check(g.car.gear == 1 and g.ui.notice.text.begins_with("Schaltung"),"Gamepad: Schalten nur mit Schaltung „Manuell“")
	# Kreuz ↑ öffnet die Einstellungen, dort Schaltung auf Manuell, zurück und weiterfahren
	pad_tap(JOY_BUTTON_DPAD_UP)
	var opened = g.state == "settings" and g.settings_parent == "paused"
	pad_tap(JOY_BUTTON_DPAD_DOWN)
	pad_tap(JOY_BUTTON_DPAD_DOWN)
	pad_tap(JOY_BUTTON_A)
	var manual = g.car.manual and g.save_data.get_value("settings","manual",false)
	pad_tap(JOY_BUTTON_B)
	var paused = g.state == "paused"
	pad_tap(JOY_BUTTON_START)
	check(opened and manual and paused and g.state == "racing","Gamepad: Einstellungen über ↑, Schaltung umgestellt, Start fährt weiter")
	pad_tap(JOY_BUTTON_RIGHT_SHOULDER)
	var up = g.car.gear
	g.car.shift_timer = 0
	pad_tap(JOY_BUTTON_LEFT_SHOULDER)
	var down = g.car.gear
	g.car.shift_timer = 0
	pad_tap(JOY_BUTTON_LEFT_SHOULDER)
	var reverse = g.car.gear
	g.car.shift_timer = 0
	pad_tap(JOY_BUTTON_RIGHT_SHOULDER)
	check(up == 2 and down == 1 and reverse == -1 and g.car.gear == 1,"Gamepad: R1 / L1 schalten, im Stand bis in den Rückwärtsgang")
	# Mit manueller Schaltung bleibt der Gang drin, der Motor läuft in den Begrenzer
	g.place_car(150)
	axis(JOY_AXIS_TRIGGER_RIGHT,1.0)
	var top_rpm = 0.0
	for i in 300:
		g._physics_process(DT)
		top_rpm = maxf(top_rpm,g.car.rpm)
	axis(JOY_AXIS_TRIGGER_RIGHT,0.0)
	check(g.car.gear == 1 and top_rpm >= g.car.spec.maxRpm-1,"Manuell: kein automatisches Hochschalten, Drehzahlbegrenzer")
	for i in 4:
		g.car.shift_timer = 0
		g.car.shift(1)
	g.car.shift_timer = 0
	var refused = not g.car.shift(-1) or g.car.gear >= 4
	var forward = Vector2.from_angle(g.car.heading)
	g.car.vx = forward.x*150/3.6*g.car.SCALE
	g.car.vy = forward.y*150/3.6*g.car.SCALE
	g.car.gear = 2
	g.car.shift_timer = 0
	check(refused and not g.car.shift(-1) and g.car.gear == 2,"Manuell: kein Herunterschalten, das den Motor überdreht")
	# Zurück auf Automatik für das restliche Rennen (über die Tastatur)
	g.car.manual = false
	g.save_data.set_value("settings","manual",false)
	g.place_car(150)
	pad_tap(JOY_BUTTON_Y)
	check(g.last_checkpoint == 150 and g.course.nearest(g.car.x,g.car.y).x == 152,"Gamepad: △ setzt auf den Checkpoint zurück")

func load_game():
	game = load("res://main.tscn").instantiate()
	game.save_path = save_file
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.voice = ""   # Test ohne Sprachausgabe

func screen(index, pos, down = null):
	var e
	if down == null:
		e = InputEventScreenDrag.new()
	else:
		e = InputEventScreenTouch.new()
		e.pressed = down
	e.index = index
	# Fensterkoordinaten: ohne Bildschirm (--headless) ist das Fenster klein und wird hochskaliert.
	e.position = root.get_final_transform() * pos
	Input.parse_input_event(e)
	Input.flush_buffered_events()

## Touch-Steuerung: erscheint nach der ersten Berührung im Rennen, Lenken, Pedale, Pause.
func check_touch():
	var touch = game.ui.touch
	var hidden = not touch.active or not touch.visible
	game.start_race()
	for i in 181: game._physics_process(DT)
	game._process(DT)
	var no_overlay = not touch.visible
	screen(5,Vector2(640,360),true)
	screen(5,Vector2(640,360),false)
	game._process(DT)
	var shown = touch.active and touch.visible
	var b = touch.buttons()
	var home = Vector2(200,500)
	screen(0,home,true)
	screen(0,home+Vector2(touch.STEER_RANGE*0.5,0))
	screen(1,b.gas[0],true)
	game.controls.read(game.inputs,true)
	var steer_gas = is_equal_approx(game.inputs.steer,0.5) and game.inputs.gas == 1.0
	screen(1,b.brake[0])
	game.controls.read(game.inputs,true)
	var slide = game.inputs.gas == 0.0 and game.inputs.brake == 1.0
	screen(0,home,false)
	screen(1,b.brake[0],false)
	game.controls.read(game.inputs,true)
	var released = game.inputs.steer == 0.0 and game.inputs.brake == 0.0
	screen(2,b.pause[0],true)
	screen(2,b.pause[0],false)
	game._process(DT)
	var paused = game.state == "paused" and not touch.visible
	check(hidden and no_overlay and shown and steer_gas and slide and released and paused,
		"Touch: nach erster Berührung sichtbar, Lenken, Gas, Pedalwechsel, Pause")
	game.menu_action("resume")
	touch.active = false
	game._process(DT)

## Aufschrieb der Strecke und Einstellung „Beifahrer“.
func check_pacenotes():
	var notes = game.pacenotes
	var texts = " ".join(notes.calls.map(func(c): return c.text))
	print("Aufschrieb · ",texts)
	check(texts.count("Sprung") >= 3 and texts.count("Asphalt") == 2 and texts.count("Schotter") == 2
		and texts.contains("Links") and texts.contains("Rechts"),"Aufschrieb mit Kurven, Sprüngen und Belagswechseln")
	game.start_race()
	notes.said.clear()
	for i in 181: game._physics_process(DT)
	game._physics_process(DT)
	var shown = game.ui.codriver_panel.visible and game.ui.codriver.text == notes.calls[0].text
	game.options.change("codriver","Aus")
	game.place_car(3)
	game._physics_process(DT)
	game.ui.race_hud(game)
	var silent = notes.said.size() == 2 and not game.ui.codriver_panel.visible
	game.options.change("codriver","Stimme und Text")
	check(shown and silent,"Erste Ansage am Start im Bild, Beifahrer abschaltbar")

func check_track_features():
	var course = game.course
	var car = game.car
	var surface = course.surface(Vector2(0,200))
	check(surface.name == "Wiese" and surface.roll > course.data.surfaces.road.roll,"Rollwiderstand abseits der Piste")
	var tree = course.data.colliders[0]
	car.damage.repair()
	car.reset(Vector2(tree[0]+tree[2]+car.spec.length/2-1,tree[1]),PI)
	car.vx = -50
	course.collide(car)
	check(car.vx > 0,"Baumkontakt lenkt das Auto ab")
	var base = game.scenery.bases[0].origin
	car.x = base.x
	car.y = base.z
	car.vx = 100
	car.vy = 0
	for i in 360: game.scenery.update_posts(DT,car)
	check(game.scenery.fallen.has(0) and game.scenery.fallen[0].down,"Leitpfosten fällt und bleibt liegen")
	game.scenery.reset()
	check(game.scenery.fallen.is_empty(),"Leitpfosten steht nach Neustart")
	for person in game.scenery.people:
		if not person.has("road"): continue
		car.x = person.road.x
		car.y = person.road.y
		for i in 120: game.scenery.update_people(DT,car)
		check(person.state == "crowd","Zuschauer springt hinter das Band")
		break
	game.place_car(80)
	var forward = Vector2.from_angle(car.heading)
	car.vx = -forward.x*140
	car.vy = -forward.y*140
	car.wheel_omega.fill(-140/car.SCALE/car.spec.tireRadius)
	game.message("",0)
	for i in 70: game._physics_process(DT)
	check(game.wrong_way > 1 and game.ui.notice.text == "Falsche Richtung!","Falschfahrwarnung")
	# Das Auto mit definierter Vertikalgeschwindigkeit freigeben, dann über den
	# regulären Rennschritt Flug, Wiederkontakt und Ausschwingen beobachten.
	game.place_car(3)
	car.vz = 4*car.SCALE
	var jumped = false
	var landed = false
	for i in 150:
		game._physics_process(DT)
		jumped = jumped or car.airborne
		landed = landed or car.landing_speed > 1
	check(jumped,"Ausfedern bis zum Kontaktverlust")
	var ground_speed = Vector2(car.vx,car.vy).dot(course.gradient(car.x,car.y))
	check(landed and not car.airborne and absf(car.vz-ground_speed) < car.SCALE*0.15,"Landung und Ausschwingen auf dem Gelände")
	for i in 4:
		game.camera_mode = i
		game._process(DT)
		press(KEY_V,true)
		game._process(DT)
		check(game.looking_back and game.camera.transform.is_finite(),"Rückblick · "+game.CAMERAS[i])
		press(KEY_V,false)
		game._process(DT)

## Mitte der Lenkradgeometrie im Raum der Lenksäule (Meter).
func steering_hub(wheel):
	var column = wheel.get_parent().global_transform.affine_inverse()
	var box = AABB()
	var first = true
	for mesh in wheel.find_children("*","MeshInstance3D",true,false):
		var part = (column*mesh.global_transform)*mesh.get_aabb()
		box = part if first else box.merge(part)
		first = false
	return box.get_center()

## Lenkrad des gewählten Autos: dreht beim Lenken mit und bleibt dabei auf seiner Nabe.
func check_steering_wheel():
	var wheel = game.steering
	if wheel == null:
		check(false,"Lenkrad vorhanden")
		return
	wheel.rotation.x = 0
	var hub = steering_hub(wheel)
	wheel.rotation.x = PI/2
	var turned = steering_hub(wheel)
	game.start_race()
	for i in 181: game._physics_process(DT)
	press(KEY_D,true)
	for i in 40:
		game._physics_process(DT)
		game._process(DT)
	var right = wheel.rotation.x
	press(KEY_D,false)
	press(KEY_A,true)
	for i in 80:
		game._physics_process(DT)
		game._process(DT)
	var left = wheel.rotation.x
	press(KEY_A,false)
	print("Lenkrad %s · rechts %.2f rad, links %.2f rad, Versatz der Nabe %.4f m" % [game.car.spec.id,right,left,hub.distance_to(turned)])
	check(absf(right) > 0.5 and absf(left) > 0.5 and signf(right) != signf(left) and hub.distance_to(turned) < 0.01,
		"Lenkrad des %s dreht beim Lenken um die eigene Nabe" % game.car.spec.name)

## Lackfarbe (Material „carpaint“) des Modells nach der Lackierung.
func livery_paint(model):
	for node in model.find_children("*","MeshInstance3D",true,false):
		for i in node.mesh.get_surface_count():
			var base = node.mesh.surface_get_material(i)
			if not base or base.resource_name != "carpaint": continue
			var mat = node.get_surface_override_material(i)
			if mat is ShaderMaterial: return mat.get_shader_parameter("paint")
			return mat.albedo_color if mat else base.albedo_color
	return Color.TRANSPARENT

## Folie (Textur auf dem Material „carpaint“) nach der Lackierung sichtbar?
func livery_foil(model):
	for node in model.find_children("*","MeshInstance3D",true,false):
		for i in node.mesh.get_surface_count():
			var base = node.mesh.surface_get_material(i)
			if not base or base.resource_name != "carpaint": continue
			var mat = node.get_surface_override_material(i)
			if mat is ShaderMaterial: return mat.get_shader_parameter("livery") != null
			return (mat if mat else base).albedo_texture != null
	return false

func run():
	load_game()
	await create_timer(0.15).timeout
	tap(KEY_DOWN)
	tap(KEY_ENTER)
	await game.iris.finished
	check(game.state == "garage","Garage über Hauptmenü")
	tap(KEY_RIGHT)
	check(game.car.spec.id == "compact","Fahrzeugwechsel")
	tap(KEY_ESCAPE)
	await game.iris.finished
	pad_tap(JOY_BUTTON_DPAD_UP)
	axis(JOY_AXIS_LEFT_Y,1.0)
	axis(JOY_AXIS_LEFT_Y,0.0)
	var stick_menu = game.ui.selected == 1
	pad_tap(JOY_BUTTON_A)
	await game.iris.finished
	var pad_garage = game.state == "garage"
	pad_tap(JOY_BUTTON_DPAD_RIGHT)
	var pad_wrc = game.car.spec.id == "wrc"
	pad_tap(JOY_BUTTON_DPAD_LEFT)
	var pad_car = pad_wrc and game.car.spec.id == "compact"
	pad_tap(JOY_BUTTON_B)
	await game.iris.finished
	check(stick_menu and pad_garage and pad_car and game.state == "menu","Gamepad im Menü: Kreuz, Stick, ✕ und ○")
	game.start_race()
	tap(KEY_P)
	game._physics_process(DT)
	check(game.state == "paused" and game.countdown == game.COUNTDOWN,"Pause im Countdown")
	tap(KEY_DOWN)
	tap(KEY_DOWN)
	tap(KEY_ENTER)
	tap(KEY_RIGHT)
	tap(KEY_ESCAPE)
	check(game.state == "paused" and not game.car.steer_assist,"Lenkhilfe im Pausemenü")
	tap(KEY_ENTER)   # „Einstellungen“ ist nach der Rückkehr noch markiert
	tap(KEY_DOWN)
	tap(KEY_RIGHT)
	var ghost_off = not game.ghost.enabled and not game.save_data.get_value("settings","ghost",true)
	tap(KEY_ENTER)
	tap(KEY_ESCAPE)
	check(ghost_off and game.ghost.enabled and game.state == "paused","Geisterauto im Pausemenü aus- und eingeschaltet")
	tap(KEY_ENTER)
	tap(KEY_TAB)
	var detail_row = game.options.page(1).find("tree_detail_m")
	for i in detail_row: tap(KEY_DOWN)
	var woods = preload("res://landscape/woodland.gd")
	check(woods.detail_metres == woods.DEFAULT_DETAIL,"Alter Spielstand erhält die Standard-Sichtweite")
	tap(KEY_LEFT)
	game.settings_screen.rows[detail_row].arrows[1].pressed.emit()
	pad_tap(JOY_BUTTON_DPAD_RIGHT)
	var band = woods.fade_range()
	var cells = get_nodes_in_group("tree_lod")
	var covered = not cells.is_empty()
	for habitat in cells:
		for pair in habitat.tree_batches:
			covered = covered and pair[0].custom_aabb == pair[1].custom_aabb and is_equal_approx(pair[0].visibility_range_end,band.y+pair[2]) and pair[1].visibility_range_begin <= band.x-pair[2]+0.01
	for material in woods.lod_materials:
		covered = covered and material.get_shader_parameter("transition") == band
	check(covered and woods.detail_metres == 84,"Tastatur, Maus und Gamepad aktualisieren beide Baumstufen und ihre Zellgrenzen")
	tap(KEY_ESCAPE)
	tap(KEY_ESCAPE)
	for i in 181: game._physics_process(DT)
	check(game.state == "racing","Countdown abgeschlossen")
	for i in [0,450]:
		game.stage_progress(game.course.points[posmod(i-1,game.course.points.size())],game.course.points[i])
	check(game.laps.is_empty() and game.next_checkpoint == 0,"Abkürzungen zählen nicht")
	game.stage_progress(game.course.points[149],game.course.points[150])
	game.place_car(150)
	game._physics_process(DT)
	tap(KEY_R)
	check(game.last_checkpoint == 150 and game.course.nearest(game.car.x,game.car.y).x == 152,"Checkpoint-Reset")
	tap(KEY_C)
	tap(KEY_M)
	check(game.camera_mode == 1 and game.get_node("Sound").muted,"Kamera und Ton umgeschaltet")
	for camera in 4:
		game.camera_mode = camera
		game.ui.race_hud(game)
		check(game.ui.instruments.visible==(camera!=2) and game.ui.dash_panel.visible==(camera==2),"Instrumente in "+game.CAMERAS[camera])
	game.camera_mode = 1
	check_gamepad()
	check_track_features()
	check_pacenotes()
	check_touch()
	game.start_race()
	game.pacenotes.said.clear()
	var said = 0
	var late_calls = 0
	var record_laps = 0
	var prev_gate = 0
	var gates = 0
	var had_asphalt = false
	var lap1 = {}
	var ghost_checks = 0
	var ghost_error = 0.0
	var ghost_after_lap1 = false
	for i in 24000:
		var c = game.car
		var course = game.course
		var nearest = course.nearest(c.x,c.y)
		var idx = int(nearest.x)
		var target = idx
		var distance = 0.0
		while distance < 50.0:
			var following = (target+1)%course.points.size()
			distance += course.points[target].distance_to(course.points[following])
			target = following
		var aim = course.points[target] - Vector2(c.x,c.y)
		var error = angle_difference(c.heading,aim.angle())
		press(KEY_LEFT,error < -0.025)
		press(KEY_RIGHT,error > 0.025)
		press(KEY_UP,c.speed < 95)
		game._physics_process(DT)
		if i % 600 == 0: await process_frame
		if game.pacenotes.said.size() > said:
			said = game.pacenotes.said.size()
			var call = game.pacenotes.said.back()
			var here = game.pacenotes.arc[int(game.course.nearest(game.car.x,game.car.y).x)]
			if game.pacenotes.ahead(here,call.s) > game.pacenotes.LEAD_MAX+5: late_calls += 1
		if game.state == "finished": break
		if game.next_checkpoint > prev_gate: gates += 1
		prev_gate = game.next_checkpoint
		had_asphalt = had_asphalt or game.surface.name == "Asphalt"
		# Geisterauto: in Runde 1 die eigene Spur merken, in Runde 2 mit dem Geist vergleichen
		var lap_frame = roundi((game.elapsed-game.lap_start)/DT)
		if game.laps.is_empty() and game.state == "racing": lap1[lap_frame] = Vector2(c.x,c.y)
		if game.laps.size() == 1 and i % 20 == 0 and lap1.has(lap_frame):
			game._process(DT)
			if game.ghost.model.visible:
				ghost_checks += 1
				ghost_error = maxf(ghost_error,lap1[lap_frame].distance_to(Vector2(game.ghost.state.x,game.ghost.state.y)))
		if game.laps.size() > record_laps:
			record_laps = game.laps.size()
			if record_laps == 1:
				ghost_after_lap1 = game.ghost.best != null and is_equal_approx(game.ghost.best.time,game.laps[0]) \
					and FileAccess.file_exists(game.ghost.file_path("compact"))
			print("Runde ",record_laps," · ",game.elapsed)

	for key in keys: press(key,false)
	check(game.state == "finished" and gates == 9 and game.laps.size() == 3,"Vollständiges Rennen mit neun Checkpoints")
	check(game.car.speed==0 and game.car.wheel_omega[0]==0 and game.ui.results.visible,"Wagen und Räder im Ziel gestoppt")
	check(game.splits.size()==9 and game.ui.results.pages==3 and game.max_kmh>0 and game.distance_m>0,"Zeitnahme und Geschwindigkeit aller drei Runden")
	game.handle_key(KEY_RIGHT)
	check(game.ui.results.page==1,"Zwischenzeiten der zweiten Runde erreichbar")
	check(had_asphalt,"Belagswechsel")
	var notes = game.pacenotes
	var in_order = true
	for i in range(1,notes.said.size()):
		if notes.calls.find(notes.said[i]) != (notes.calls.find(notes.said[i-1])+1) % notes.calls.size(): in_order = false
	print("Beifahrer · ",notes.said.size()," Ansagen im Rennen, ",notes.calls.size()," je Runde")
	check(in_order and late_calls == 0 and notes.said.size() >= 3*notes.calls.size()-1,"Beifahrer sagt jede Stelle der Reihe nach rechtzeitig an")
	check(ghost_after_lap1,"Geist nach der ersten Runde gespeichert")
	print("Geist · Vergleiche ",ghost_checks," · größte Abweichung ",ghost_error)
	check(ghost_checks > 50 and ghost_error < 8.0,"Geist fährt die Spur der Bestrunde nach")
	check(is_equal_approx(game.ghost.best.time,game.laps.min()),"Geist ist die schnellste Runde")
	game._process(DT)
	check(not game.ghost.model.visible,"Geist im Ziel ausgeblendet")
	var result = game.elapsed
	game.queue_free()
	await create_timer(0.5).timeout
	load_game()
	await create_timer(0.15).timeout
	check(woods.detail_metres == 84,"Baumdetaildistanz nach Neustart")
	check(game.car.spec.id == "compact" and not game.car.steer_assist,"Fahrzeug und Einstellung nach Neustart")
	check(is_equal_approx(game.record("best_race"),result) and game.record("best_lap") > 0,"Rekorde nach Neustart")
	check(game.ghost.best != null and is_equal_approx(game.ghost.best.time,game.record("best_lap")),"Geist nach Neustart geladen")
	game.start_race()
	for i in 181: game._physics_process(DT)
	game._process(DT)
	var ghost_seen = game.ghost.model.visible
	game.ghost.set_enabled(false)
	game._process(DT)
	check(ghost_seen and not game.ghost.model.visible,"Geist im Rennen sichtbar, abschaltbar")
	game.ghost.set_enabled(true)
	game.select_car("groupB")
	check(game.record("best_race") == 0,"Rekorde je Auto getrennt")
	check(game.ghost.best == null,"Geist je Auto getrennt")
	game.select_car("wrc")
	var paint = livery_paint(game.model)
	game.next_livery()
	check(game.livery_index() == 1 and paint == Color(0xf2f3f5ff) and livery_paint(game.model) != paint,"Lackierung des WRC wechselbar")
	check_steering_wheel()
	game.select_car("wrc27")
	var plain = not livery_foil(game.model) and livery_paint(game.model) == Color(0xe7e8ebff)
	game.next_livery()
	check(plain and game.livery_index() == 1 and livery_foil(game.model),"WRC 27: einfarbig oder mit Tarnfolie")
	check_steering_wheel()
	game.queue_free()
	await create_timer(0.5).timeout
	DirAccess.remove_absolute(save_file)
	for id in ["groupB","compact","wrc","wrc27"]: DirAccess.remove_absolute(save_file.get_basename()+"_ghost_"+id+".dat")
	quit(1 if failed else 0)
