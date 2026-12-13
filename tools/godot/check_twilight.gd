extends SceneTree
## Tageszeit, Lichtquellen und Spielstand mit separater Konfiguration prüfen.
var failed = false
var path = OS.get_temp_dir().path_join("rallye-daemmerung-%d.cfg" % OS.get_process_id())

func _initialize():
	call_deferred("run")

func check(ok, text):
	print(("OK  " if ok else "FEHLER  ")+text)
	if not ok: failed = true

func open_game():
	var game = load("res://main.tscn").instantiate()
	game.save_path = path
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	return game

func lighting_ok(lights):
	if not lights.enabled or lights.beams.size() != 2: return false
	for beam in lights.beams:
		if not beam.is_visible_in_tree() or not beam.shadow_enabled: return false
		if -beam.basis.z.x < 0.98 or beam.spot_range < 60*10.5: return false
		if RenderingServer.get_current_rendering_method() != "gl_compatibility" and not beam.light_projector: return false
	return lights.beams[0].position.z < 0 and lights.beams[1].position.z > 0

func run():
	var g = open_game()
	var daylight = g.twilight.field.ambient_light_energy
	var original_sun = g.twilight.sun.light_energy
	check(not g.dusk and g.lights.beams.is_empty() and not g.menu_film.lights.enabled,"Ohne Spielstand startet das Spiel am Tag")
	await g.menu_action("tracks")
	g.ui.select(g.catalog.entries.size())
	g.handle_key(KEY_RIGHT)
	check(g.dusk and g.twilight.field.ambient_light_energy < daylight and lighting_ok(g.lights),"Dämmerung und zwei Scheinwerfer in der Streckenauswahl")
	g.ui.confirm()
	check(not g.dusk and g.twilight.sun.light_energy == original_sun and not g.lights.beams[0].visible,"Bestätigen stellt das Tageslicht wieder her")
	g.ui.buttons[g.ui.selected].pressed.emit()
	await g.menu_action("main")
	check(g.dusk and lighting_ok(g.menu_film.lights) and not g.lights.enabled,"Nur der Menüwagen beleuchtet die Schieferkehre")
	g.free()
	g = open_game()
	check(g.dusk and lighting_ok(g.menu_film.lights) and g.menu_film.twilight.sky.get_shader_parameter("twilight"),"Gespeicherte Dämmerung beim Neustart")
	for id in g.MODELS:
		g.select_car(id)
		g.main_menu()
		check(lighting_ok(g.menu_film.lights) and g.menu_film.lights.vehicle_id==id,"Menüwagen mit Licht · "+id)
		g.start_race()
		var front = false
		var rear = false
		for lens in g.lights.lenses:
			var lit = lens.material.get_shader_parameter("lamp").x
			if lens.front:
				front = lit > 0
			else:
				g.car.brake_level = 1.0
				g.pose(0.0)
				rear = lens.material.get_shader_parameter("lamp").x > lit
				g.car.brake_level = 0.0
				g.pose(0.0)
				rear = rear and is_equal_approx(lens.material.get_shader_parameter("lamp").x,lit)
		check(lighting_ok(g.lights) and front and rear and not g.menu_film.lights.beams[0].is_visible_in_tree(),"Front-, Rück- und Bremslicht · "+id)
	await g.menu_action("main")
	await g.menu_action("garage")
	check(not g.lights.enabled and g.camera.environment == g.workshop.environment,"Werkstatt behält eigene Beleuchtung")
	await g.menu_action("main")
	await g.menu_action("tracks")
	await g.menu_action("stage/maryhill")
	var env = g.stage_environment
	check(env.ambient_light_energy < daylight and lighting_ok(g.lights),"Bergprüfung übernimmt die Tageszeit")
	await g.menu_action("tracks")
	g.menu_action("daytime")
	check(env.ambient_light_energy == daylight and not g.menu_film.lights.enabled and not g.lights.enabled,"Wechsel zum Tag gilt auch für die geladene Prüfung")
	g.free()
	DirAccess.remove_absolute(path)
	quit(1 if failed else 0)
