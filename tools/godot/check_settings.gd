extends SceneTree
## Bedient die vier Reiter und prüft ihre Wirkung an Kamera, Mixer und Fahreingabe.
var game
var failed = false
var path = OS.get_temp_dir().path_join("rallye-einstellungen-%d.cfg" % OS.get_process_id())

func _initialize():
	call_deferred("run")

func check(condition, title):
	print(("OK  " if condition else "FEHLER  ")+title)
	failed = failed or not condition

func load_game():
	game = load("res://main.tscn").instantiate()
	game.save_path = path
	root.add_child(game)

func press(code, down):
	var ev = InputEventKey.new()
	ev.keycode = code
	ev.pressed = down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func tap(code):
	press(code,true)
	press(code,false)

func check_profiles(screen, graphics):
	var profile = graphics.find("graphics_profile")
	var density = graphics.find("grass_density")
	var reach = graphics.find("grass_range_m")
	var forest = graphics.find("forest_range_m")
	var trees = graphics.find("tree_detail_m")
	var lights = graphics.find("lighting")
	var forward = RenderingServer.get_current_rendering_method() == "forward_plus"
	var patches = get_nodes_in_group("grass_lod")
	var woods = get_nodes_in_group("tree_lod")
	check(profile==0 and game.options.value("graphics_profile")=="Hoch","Bisherige Grafikqualität ist der Standard")
	check((lights>=0)==forward and graphics.has("contact_shadows")==forward,"Nur unterstützte Grafikeffekte werden angeboten")
	var near_count = patches[0].meshes.blades.surface_get_array_index_len(0)
	var far_count = patches[0].meshes.meadow.surface_get_array_index_len(0)
	var size_before = root.size
	game.options.change("frame_limit",120)
	screen.activate(profile)
	check(game.options.value("graphics_profile")=="Leistung" and is_equal_approx(root.scaling_3d_scale,0.7)
		and Engine.max_fps==120 and root.size==size_before,"Leistungsprofil lässt Fenster und Bildratenlimit unverändert")
	check(patches.size()>=2 and patches.all(func(p):
		return (p.meshes.blades.surface_get_array_index_len(0)<near_count*0.35
			and p.meshes.meadow.surface_get_array_index_len(0)<far_count*0.35)),
		"Weniger Dreiecke für beide Grasstufen in Rennen und Menü")
	var correct = true
	for patch in patches:
		for cell in patch.grass_batches:
			var node = cell[0]
			var distance_m = 24.0 if node.material_override==patch.blade_material else 72.0
			correct = correct and is_equal_approx(node.visibility_range_end,cell[1]+distance_m*patch.S)
			correct = correct and node.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	check(correct,"Graszellen enden nach dem weichen Übergang und werfen keine Schatten")
	check(not woods.is_empty() and woods.all(func(w): return is_equal_approx(w.tree_batches[0][1].visibility_range_end,
		250*w.S+w.tree_batches[0][2])),"Waldsichtweite wird sofort angewendet")
	if forward:
		check(not game.menu_film.lens.environment.ssr_enabled and not game.get_node("WorldEnvironment").environment.volumetric_fog_enabled,
			"Beleuchtung im Menü und Rennen reduziert")
	screen.rows[profile].arrows[1].pressed.emit()
	check(game.options.value("graphics_profile")=="Ausgewogen" and screen.rows[density].slider.value==1,
		"Mittleres Profil synchronisiert die Regler")
	screen.rows[density].slider.value = 2
	screen.rows[reach].slider.value = 1
	screen.rows[trees].slider.value = 2
	screen.rows[forest].slider.value = 1
	check(screen.rows[profile].value_button.text=="Individuell" and game.options.value("grass_density")==75
		and game.options.value("grass_range_m")==90 and game.options.value("tree_detail_m")==60
		and game.options.value("forest_range_m")==350,"Einzelregler ergeben ein individuelles Profil")
	screen.select(profile)
	tap(KEY_LEFT)
	check(game.options.value("graphics_profile")=="Hoch" and patches[0].meshes.blades.surface_get_array_index_len(0)==near_count
		and patches[0].grass_shadows,"Tastatur stellt die volle Geometrie und Schatten wieder her")
	game.options.change("frame_limit",0)

func run():
	load_game()
	var custom_size = Vector2i.ZERO
	await game.menu_action("settings")
	var screen = game.settings_screen
	check(screen.visible and root.disable_3d and screen.tabs.size() == 4,"Motorraum und vier Reiter aus dem Hauptmenü")
	tap(KEY_E)
	var graphics = game.options.page(1)
	check_profiles(screen,graphics)
	var grass_row = graphics.find("meadow_grass")
	check(grass_row>=0,"Grashalme im Grafikreiter")
	screen.rows[graphics.find("grass_density")].slider.value = 1
	screen.rows[graphics.find("grass_range_m")].slider.value = 3
	screen.rows[graphics.find("forest_range_m")].slider.value = 2
	screen.activate(graphics.find("grass_shadows"))
	screen.activate(grass_row)
	screen.select(graphics.find("grass_density"))
	tap(KEY_LEFT)
	check(not screen.rows[graphics.find("grass_density")].slider.editable and game.options.value("grass_density")==50,
		"Ausgeschaltetes Gras behält seine Einstellungen")
	var blades = get_nodes_in_group("meadow_grass")
	check(not blades.is_empty() and blades.all(func(n): return not n.visible),"Menü- und Rennwiesen sofort ausgeschaltet")
	var dust_row = graphics.find("dust_shadows")
	check(dust_row>=0,"Staubschatten im Grafikreiter")
	screen.activate(dust_row)
	var wakes = get_nodes_in_group("dust_shadows")
	check(wakes.size()>=2 and wakes.all(func(n): return not n.world_shadows and not n.projector.visible),"Staubschatten für Menü und Rennen sofort ausgeschaltet")
	var shadow_row = graphics.find("contact_shadows")
	if RenderingServer.get_current_rendering_method() == "forward_plus":
		check(shadow_row>=0,"Screen-Space-Schatten im Grafikreiter")
		screen.activate(shadow_row)
		check(get_nodes_in_group("contact_shadows").all(func(n): return not n.visible),"Zusätzlicher Schattenpass ausgeschaltet")
	if game.display.embedded:
		var preview_size = root.size
		var preview_mode = root.mode
		var size_row = graphics.find("window_size")
		var mode_row = graphics.find("window_mode")
		check(size_row >= 0 and mode_row >= 0,"Beide Fensteroptionen im eingebetteten Grafikmenü")
		screen.activate(size_row)
		custom_size = game.display.selected_size()
		screen.activate(mode_row)
		var saved = ConfigFile.new()
		check(saved.load(path) == OK and saved.get_value("display","mode",-1) == Window.MODE_FULLSCREEN
			and saved.get_value("display","window_size",Vector2i.ZERO) == custom_size
			and root.mode == preview_mode and root.size == preview_size,
			"Vorschau speichert Modus und Größe für das eigenständige Fenster")
		screen.activate(mode_row)
	if game.display.available:
		var size_row = graphics.find("window_size")
		var mode_row = graphics.find("window_mode")
		var previous = root.size
		screen.activate(size_row)
		await create_timer(0.2).timeout
		check(root.size != previous,"Menüauflösung ändert die native Fenstergröße")
		root.size = game.display.max_client_size().min(Vector2i(1054,642))
		await create_timer(0.2).timeout
		custom_size = root.size
		check(screen.rows[size_row].value_button.text == "%d × %d" % [custom_size.x,custom_size.y],"Freie Fenstermaße erscheinen sofort im Grafikmenü")
		screen.activate(mode_row)
		await create_timer(0.9).timeout
		check(root.mode == Window.MODE_FULLSCREEN and game.display.windowed_size == custom_size
			and screen.rows[size_row].value_button.disabled,"Randloses Vollbild verwendet die Monitorauflösung")
		screen.activate(mode_row)
		await create_timer(0.9).timeout
		check(root.mode == Window.MODE_WINDOWED and root.size == custom_size,"Zurück zur freien Fenstergröße")
	screen.rows[graphics.find("resolution")].arrows[0].pressed.emit()
	check(is_equal_approx(root.scaling_3d_scale,0.9),"Interne 3D-Auflösung sofort geändert")
	var modes = game.options.choices("antialiasing")
	for i in modes.find("MSAA 2×"): screen.activate(graphics.find("antialiasing"))
	check(root.msaa_3d == Viewport.MSAA_2X and not root.use_taa,"MSAA statt zeitlicher Kantenglättung")
	screen.activate(graphics.find("frame_limit"))
	check(Engine.max_fps == 30,"Bildratenlimit aktiv")
	screen.tabs[2].pressed.emit()
	screen.rows[1].slider.value = 6
	screen.rows[2].slider.value = 7
	screen.rows[3].slider.value = 3
	var sound = game.get_node("Sound")
	check(is_equal_approx(AudioServer.get_bus_volume_linear(0),0.6) and is_equal_approx(sound.motor_level,0.7)
		and is_equal_approx(sound.turbo_level,0.3),"Drei unabhängige Pegel am Audiomixer")
	screen.activate(4)
	game._process(0.1)
	check(sound.sample_time > 0 and sound.gain > 0 and sound.turbo_gain > 0,"Klangprobe für Motor und Turbo")
	tap(KEY_M)
	check(sound.muted and game.options.value("muted"),"Stummschaltung und Kurztaste synchron")
	tap(KEY_TAB)
	check(sound.sample_time == 0,"Klangprobe endet beim Reiterwechsel")
	screen.rows[0].slider.value = 5
	screen.rows[1].slider.value = 3
	game.controls.stick_x = 0.19
	game.controls.gas_pedal = 0.11
	game.controls.read(game.inputs,true)
	check(game.inputs.steer == 0 and game.inputs.gas == 0,"Beide Gamepad-Totzonen wirken auf die Fahreingabe")
	screen.activate(2)
	tap(KEY_S)
	tap(KEY_M)
	check(screen.binding == "key_gas" and sound.muted,"Doppelte und reservierte Taste bleiben gesperrt")
	tap(KEY_ESCAPE)
	check(screen.binding.is_empty() and screen.tab == 3 and game.state == "settings","Esc bricht nur die laufende Tastenbelegung ab")
	screen.activate(2)
	tap(KEY_F)
	press(KEY_F,true)
	game.controls.read(game.inputs,true)
	check(game.inputs.gas == 1 and game.controls.keys.key_gas == KEY_F,"Neue Gastaste wirkt auf das Fahrzeug")
	press(KEY_F,false)
	press(KEY_W,true)
	game.controls.read(game.inputs,true)
	check(game.inputs.gas == 0,"Ersetzte Gastaste ist frei")
	press(KEY_W,false)
	tap(KEY_ESCAPE)
	if game.iris.busy: await game.iris.finished
	check(game.state == "menu" and not root.disable_3d and not screen.visible,"Zurück zum Hauptmenü mit laufender 3D-Szene")
	var defaults = game.car.brake_declutch and game.car.damage.enabled
	game.car.damage.crush(game.car,Vector2(2,0),Vector2.LEFT,40000)
	game.options.change("declutch",false)
	game.options.change("damage",false)
	check(defaults and not game.car.brake_declutch and not game.car.damage.enabled and game.car.damage.worst == 0,
		"Auskuppeln beim Bremsen und Schadensmodell abschaltbar, vorhandener Schaden verschwindet")
	if game.display.available:
		root.size = custom_size-Vector2i(12,10)
		await create_timer(0.65).timeout
		custom_size = root.size
		var written = ConfigFile.new()
		check(written.load(path) == OK and written.get_value("display","window_size",Vector2i.ZERO) == custom_size,
			"Ziehen am Fensterrahmen speichert die Größe ohne weitere Menüaktion")
	game.queue_free()
	await process_frame
	await process_frame
	if custom_size != Vector2i.ZERO and not Engine.is_embedded_in_editor(): root.size = Vector2i(800,500)
	load_game()
	if custom_size != Vector2i.ZERO:
		check(game.display.selected_size() == custom_size,"Fenstergröße aus Spielstand wiederhergestellt")
	check(game.controls.keys.key_gas == KEY_F and is_equal_approx(game.controls.stick_zone,0.25)
		and game.get_node("Sound").muted and root.msaa_3d == Viewport.MSAA_2X and Engine.max_fps == 30,"Gespeicherte Eingabe-, Grafik- und Soundwerte beim Neustart")
	check(not game.options.value("meadow_grass") and get_nodes_in_group("meadow_grass").all(func(n): return not n.visible),
		"Neue Film- und Rennwiesen übernehmen gespeicherten Schalter")
	if shadow_row>=0: check(not game.options.value("contact_shadows"),"Schattenoption bleibt nach Neustart erhalten")
	check(not game.options.value("dust_shadows") and get_nodes_in_group("dust_shadows").all(func(n): return not n.world_shadows),"Staubschatten bleiben nach dem Neustart ausgeschaltet")
	game.options.change("dust_shadows",true)
	check(get_nodes_in_group("dust_shadows").all(func(n): return n.world_shadows),"Staubschatten wieder eingeschaltet")
	game.options.change("meadow_grass",true)
	check(get_nodes_in_group("meadow_grass").all(func(n): return n.visible),"Gras lässt sich ohne Streckenneustart wieder einschalten")
	check(game.options.value("graphics_profile")=="Individuell" and game.options.value("grass_density")==50
		and game.options.value("forest_range_m")==450 and get_nodes_in_group("grass_lod").all(func(p):
			return not p.grass_shadows and is_equal_approx(p.grass_scale,126.0/198.0)),
		"Individuelle Vegetation bleibt nach dem Neustart erhalten")
	check(not game.car.brake_declutch and not game.car.damage.enabled,"Fahrhilfen und Schadensmodell nach dem Neustart")
	game.start_race()
	game.paused_from = "countdown"
	game.pause_menu()
	await game.menu_action("settings")
	var remaining = game.countdown
	for i in 12: game._physics_process(1.0/60)
	game.settings_screen.open_tab(3)
	game.settings_screen.activate(7)
	game.settings_screen.back.emit()
	game.menu_action("resume")
	check(game.countdown == remaining and game.state == "countdown" and not root.disable_3d,"Rückkehr zur Rennpause ohne verlorene Countdownzeit")
	check(game.controls.keys.key_gas == KEY_W,"Standardbelegung wiederhergestellt")
	game.free()
	DirAccess.remove_absolute(path)
	quit(1 if failed else 0)
