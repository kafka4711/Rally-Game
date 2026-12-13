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
	if keys.get(key,false) == enabled: return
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

func load_game():
	game = load("res://main.tscn").instantiate()
	game.save_path = save_file
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)

func check_track_features():
	var course = game.course
	var car = game.car
	var surface = course.surface(Vector2(0,200))
	check(surface.name == "Wiese" and surface.roll > course.data.surfaces.road.roll,"Rollwiderstand abseits der Piste")
	var tree = course.data.colliders[0]
	car.x = tree[0]+tree[2]+car.spec.radius-1
	car.y = tree[1]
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
	var jumped = false
	for i in course.points.size():
		game.place_car(i)
		forward = Vector2.from_angle(car.heading)
		car.vx = forward.x*420
		car.vy = forward.y*420
		course.vertical(car,DT)
		if car.airborne:
			jumped = true
			break
	check(jumped,"Abheben an einer Kuppe")
	for i in 240:
		if not car.airborne: break
		car.x += car.vx*DT
		car.y += car.vy*DT
		course.vertical(car,DT)
	check(not car.airborne and is_equal_approx(car.z,course.height_at(car.x,car.y)),"Landung auf dem Gelände")
	for i in 4:
		game.camera_mode = i
		game._process(DT)
		press(KEY_V,true)
		game._process(DT)
		check(game.looking_back and game.camera.transform.is_finite(),"Rückblick · "+game.CAMERAS[i])
		press(KEY_V,false)
		game._process(DT)

func run():
	load_game()
	await create_timer(0.15).timeout
	tap(KEY_DOWN)
	tap(KEY_ENTER)
	check(game.state == "garage","Garage über Hauptmenü")
	tap(KEY_RIGHT)
	check(game.car.spec.id == "compact","Fahrzeugwechsel")
	tap(KEY_ESCAPE)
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
	tap(KEY_ESCAPE)
	for i in 181: game._physics_process(DT)
	check(game.state == "racing","Countdown abgeschlossen")
	game.progress(Vector2(0,0))
	game.progress(Vector2(450,0))
	check(game.laps.is_empty() and game.next_checkpoint == 0,"Abkürzungen zählen nicht")
	game.place_car(150)
	game._physics_process(DT)
	tap(KEY_R)
	check(game.last_checkpoint == 150 and game.course.nearest(game.car.x,game.car.y).x == 152,"Checkpoint-Reset")
	tap(KEY_C)
	tap(KEY_M)
	check(game.camera_mode == 1 and game.get_node("Sound").muted,"Kamera und Ton umgeschaltet")
	check_track_features()
	game.start_race()
	var record_laps = 0
	var prev_gate = 0
	var gates = 0
	var had_asphalt = false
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
		if game.state == "finished": break
		if game.next_checkpoint > prev_gate: gates += 1
		prev_gate = game.next_checkpoint
		had_asphalt = had_asphalt or game.surface.name == "Asphalt"
		if game.laps.size() > record_laps:
			record_laps = game.laps.size()
			print("Runde ",record_laps," · ",game.elapsed)

	for key in keys: press(key,false)
	check(game.state == "finished" and gates == 9 and game.laps.size() == 3,"Vollständiges Rennen mit neun Checkpoints")
	check(had_asphalt,"Belagswechsel")
	var result = game.elapsed
	game.queue_free()
	await create_timer(0.5).timeout
	load_game()
	await create_timer(0.15).timeout
	check(game.car.spec.id == "compact" and not game.car.steer_assist,"Fahrzeug und Einstellung nach Neustart")
	check(is_equal_approx(game.record("best_race"),result) and game.record("best_lap") > 0,"Rekorde nach Neustart")
	game.select_car("groupB")
	check(game.record("best_race") == 0,"Rekorde je Auto getrennt")
	game.queue_free()
	await create_timer(0.5).timeout
	DirAccess.remove_absolute(save_file)
	quit(1 if failed else 0)
