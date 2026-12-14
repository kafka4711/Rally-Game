extends Node3D

const Car = preload("res://scripts/car.gd")
const Setup = preload("res://workshop/setup.gd")
const ServiceMenu = preload("res://workshop/service_menu.gd")
const MenuFilm = preload("res://menu/drift_film.tscn")
# Skript und seine Abhängigkeiten auf dem Hauptthread laden.
# Die Szene und die Lichtdaten lädt weiterhin der Hintergrundthread.
const Interior = preload("res://workshop/interior.gd")
const WORKSHOP_PATH = "res://workshop/garage.tscn"
const Loader = preload("res://startup/packed_loader.gd")
const GARAGE_SHOT_SECONDS = 2.25
const StageCourse = preload("res://stages/stage_course.gd")
const WindowDisplay = preload("res://settings/window_display.gd")
const Preferences = preload("res://settings/preferences.gd")
const SettingsScreen = preload("res://settings/screen.gd")
const Landscape = preload("res://stages/landscape.gd")
const Catalog = preload("res://stages/catalog.gd")
const Preview = preload("res://stages/preview.gd")
const Course = preload("res://scripts/course.gd")
const Scenery = preload("res://scripts/scenery.gd")
const Ghost = preload("res://scripts/ghost.gd")
const Controls = preload("res://scripts/controls.gd")
const Pacenotes = preload("res://scripts/pacenotes.gd")
const MODELS = {"groupB":preload("res://assets/groupB.scn"), "compact":preload("res://assets/compact.scn"),
	"wrc":preload("res://assets/wrc.scn"), "wrc27":preload("res://assets/wrc27.scn")}
const DEFAULT_LAPS = 3
const MAX_LAPS = 99
const COUNTDOWN = 3.0
const CAMERAS = ["Verfolger","Verfolger weit","Cockpit","Motorhaube"]
const FOV = [62.0,62.0,72.0,66.0]
const BOOST = [14.0,14.0,8.0,12.0]
const MAIN = [["drive","Fahren"],["garage","Garage"],["settings","Einstellungen"],["tracks","Streckenauswahl"],["quit","Beenden"]]
const PAUSE = [["resume","Weiterfahren"],["drive","Neustart"],["settings","Einstellungen"],["main","Hauptmenü"]]
const HELP = "↑ / %s   Gas     ↓ / %s   Bremsen und rückwärts\n← → / %s %s   Lenken     %s   Handbremse\nC   Kamera     V halten   Rückblick     M   Ton\nQ / E   Schalten (Manuell)     R   Checkpoint     P / Esc   Pause\nGamepad   R2 / L2 Gas und Bremse · R1 / L1 Schalten · ✕ Handbremse\nKreuz ← → Kamera · ↓ Rückblick · ↑ Einstellungen"

var staged_start = false
var save_path = WindowDisplay.SAVE_PATH
var display
var circuit = Course.new()
var course = circuit
var catalog
var preview = Preview.new()
var landscape
var forest_cover
var tree_shower = preload("res://weather/tree_shower.gd").new()
var stage_environment: Environment
var car
var scenery
var ghost = Ghost.new()
var controls = Controls.new()
var pacenotes = Pacenotes.new(course)
var voice = ""                 # Stimme für die Ansagen ("" = keine deutsche Stimme)
var workshop: Interior
var service
var model: Node3D
var motion = preload("res://scripts/vehicle_motion.gd").new()
var bodywork
var body: Node3D
var wheels = []
var pivots = []
var steering: Node3D
var views = {}
var save_data = ConfigFile.new()
var menu_film
var twilight
var lights
const WaterFilm = preload("res://weather/water_film.gd")
enum Weather { DRY, RAIN, SNOW }
const WEATHER_NAMES = ["Trocken","Regen","Schnee"]
const WEATHER_KEYS = ["","regen","schnee"]
var weather = Weather.DRY
var water
var rain
var dusk = false
var updater = preload("res://release/desktop_update.gd").new()
var state = "menu":
	set(value):
		if state == "settings" and value != "settings":
			settings_screen.hide()
			$Sound.sample_time = 0
			get_viewport().disable_3d = previous_disable_3d
		if state == "menu" and value != "menu": ui.home.hide()
		if state in ["menu","updates"] and value not in ["menu","updates"] and menu_film:
			menu_film.hide()
			$Sun.show()
			camera.make_current()
		state = value
var paused_from = ""
var settings_parent = "menu"
var options
var settings_screen
var previous_disable_3d = false
var countdown: float
var elapsed = 0.0
var laps = []
var lap_count = DEFAULT_LAPS
var pending_track = "circuit"
var splits = []
var distance_m = 0.0
var max_kmh = 0.0
var lap_start = 0.0
var next_checkpoint = 0
var last_checkpoint = 0
var wrong_way = 0.0
var message_time = 0.0
var surface: Dictionary
var camera_mode = 0
var cam_heading = 0.0
var cam_target = Vector3.ZERO
var chase_position = Vector3.ZERO
var snap = true
var looking_back = false
var orbit = 0.0
var orbit_pitch = 0.28
var orbit_idle = 0.0
var garage_shot = 0.0
var shake_time = 0.0
var landing_shake = 0.0
var inputs = {"steer":0.0,"gas":0.0,"brake":0.0,"handbrake":false}
@onready var iris = $Iris
@onready var ui = $UI
@onready var camera = $Camera

func _ready():
	add_child(updater)
	if not staged_start:
		prepare_landscape()
		prepare_vehicle()
		prepare_menu()

func _exit_tree():
	if display: display.flush()
	if state == "settings": get_viewport().disable_3d = previous_disable_3d

func prepare_landscape(feedback = Callable()):
	$WorldEnvironment.environment = $WorldEnvironment.environment.duplicate()
	if RenderingServer.get_current_rendering_method() == "forward_plus":
		preload("res://rendering/contact_shadows.gd").attach($Sun,$WorldEnvironment)
		var daylight = $WorldEnvironment.environment
		daylight.ambient_light_energy = 0.88
		$Sun.light_energy = 1.48
	$Effects.set_sun($Sun)
	$Effects.bind_ground($Track)
	$Effects.project_ground = circuit.rendered_ground
	$Effects.wake.ground_at = circuit.rendered_ground
	if not display:
		save_data.load(save_path)
		display = WindowDisplay.new(get_window(),save_data,save_path)
	options = Preferences.new(self)
	options.load_saved()
	twilight = preload("res://rendering/twilight.gd").new($WorldEnvironment.environment,$Sun,$Effects)
	preload("res://landscape/terrain_material.gd").dress_circuit($Track,course)
	var forest_floor = preload("res://landscape/terrain_material.gd").create()
	for i in range(3,7): $Track.get_node("Teil%d" % i).material_override = forest_floor
	forest_cover = Landscape.new()
	$Track.add_child(forest_cover)
	await forest_cover.dress_circuit(course,feedback)
	scenery = Scenery.new(course,$Track)
	$Effects.add_child(tree_shower)
	tree_shower.bind(forest_cover)

func prepare_vehicle():
	var id = save_data.get_value("garage","car","groupB")
	add_child(ghost)
	ghost.setup(course,save_path,WEATHER_KEYS[weather])
	ghost.set_enabled(options.value("ghost"))
	voice = german_voice()
	select_car(id if MODELS.has(id) else "groupB")

func prepare_menu(feedback = Callable()):
	ui.setup(course)
	controls.touch = ui.touch
	ui.touch.pressed.connect(touch_action)
	service = ServiceMenu.new(self)
	ui.hint_provider = service.hint
	ui.action.connect(menu_action)
	catalog = Catalog.new(circuit)
	lap_count = clampi(int(save_data.get_value("rennen","runden",DEFAULT_LAPS)),1,MAX_LAPS)
	ui.root.add_child(preview)
	preview.hide()
	ui.selection_changed.connect(preview_track)
	var track_id = save_data.get_value("rennen","strecke","circuit")
	if catalog.entries.has(track_id): await select_course(track_id,feedback)
	dusk = save_data.get_value("rennen","daemmerung",false) == true
	if not menu_film:
		menu_film = MenuFilm.instantiate()
		menu_film.position = Vector3(-26000,0,-26000)
		add_child(menu_film)
		menu_film.build($Track,$WorldEnvironment.environment)
	# Spielstände bis 0.2.2 kennen nur den Regenschalter.
	var old_weather = "regen" if save_data.get_value("rennen","regen",false)==true else ""
	var saved = WEATHER_KEYS.find(save_data.get_value("rennen","wetter",old_weather))
	if saved>Weather.DRY: set_weather(saved)
	else:
		main_menu()
		if dusk: set_dusk(true)

func set_weather(mode: int):
	if mode==weather: return
	tree_shower.clear()
	weather = mode
	var on = mode!=Weather.DRY
	var snow = mode==Weather.SNOW
	water = WaterFilm.new(snow) if on else null
	if on and not rain:
		rain = preload("res://weather/rain.gd").new()
		add_child(rain)
	if rain:
		rain.visible = on
		rain.material_override.set_shader_parameter("snow",snow)
	car.water = water
	if mode==Weather.RAIN: bodywork.bind_wheels(wheels)
	$Effects.set_precipitation(water)
	place_car(3 if course==circuit else 0)
	scenery.crowd.set_rain(mode==Weather.RAIN)
	WaterFilm.dress($Track,water,circuit)
	forest_cover.ridge.visible = not on
	if landscape:
		WaterFilm.dress(landscape,water,course)
		if landscape.ridge: landscape.ridge.visible = not on
	menu_film.set_precipitation(water)
	if state=="menu": main_menu()
	set_dusk(dusk)
	ghost.setup(course,save_path,WEATHER_KEYS[weather])
	ghost.best = ghost.load_lap(car.spec.id)
	ghost.start_lap()

func set_dusk(on: bool):
	dusk = on
	twilight.apply(on,stage_environment,water)
	if landscape: landscape.set_dusk(on)
	menu_film.twilight.apply(on,null,water)
	menu_film.lights.set_active(on)
	lights.set_active(on and state not in ["menu","updates","garage"])

func select_car(id):
	if model:
		remove_child(model)
		model.queue_free()
	configure_physics(id)
	ghost.set_car(car.spec,MODELS[id])
	model = MODELS[id].instantiate()
	for mesh in model.find_children("*","MeshInstance3D",true,false):
		mesh.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
	add_child(model)
	body = model.find_child("Body")
	bodywork = preload("res://damage/bodywork.gd").new(body,Car.SCALE)
	steering = model.find_child("Steering")
	wheels.clear()
	pivots.clear()
	for i in 4:
		wheels.append(model.find_child("Wheel%d" % i))
		pivots.append(model.find_child("Pivot%d" % i))
	if weather==Weather.RAIN: bodywork.bind_wheels(wheels)
	for key in course.data.views[id]:
		var v = course.data.views[id][key]
		views[key] = Vector3(v[0],v[1],v[2])
	apply_livery()
	lights = preload("res://rendering/vehicle_lights.gd").new(model,id)
	lights.set_active(dusk and state not in ["menu","updates","garage"])

## Lackierung des Autos: färbt die Lackfelder (Materialnamen aus spec.liveries) um.
## Die Karosserie trägt verformbare Materialien (damage/bodywork.gd), dort wird
## nur deren Lackfarbe gesetzt. texture: false blendet eine Folie (Textur des Lacks) aus.
func apply_livery(target = model):
	var schemes = car.spec.get("liveries",[])
	if schemes.is_empty(): return
	var scheme = schemes[livery_index() % schemes.size()]
	var colors = scheme.colors
	var foil = scheme.get("texture",true)
	for node in target.find_children("*","MeshInstance3D",true,false):
		for i in node.mesh.get_surface_count():
			var mat = node.mesh.surface_get_material(i)
			if not mat or not colors.has(mat.resource_name): continue
			var c = Color.hex((int(colors[mat.resource_name]) << 8) | 0xff)
			c.a = mat.albedo_color.a
			var active = node.get_surface_override_material(i)
			if active is ShaderMaterial:
				active.set_shader_parameter("paint",c)
				active.set_shader_parameter("livery",mat.albedo_texture if foil else null)
			else:
				var tinted = mat.duplicate()
				tinted.albedo_color = c
				if not foil: tinted.albedo_texture = null
				node.set_surface_override_material(i,tinted)

func livery_index():
	return int(save_data.get_value("garage","livery_"+car.spec.id,0))

func next_livery():
	var schemes = car.spec.get("liveries",[])
	if schemes.is_empty(): return
	save_data.set_value("garage","livery_"+car.spec.id,(livery_index()+1) % schemes.size())
	persist()
	apply_livery()

## Nächstes oder vorheriges Auto (dir = 1 bzw. -1) in der Reihenfolge von MODELS.
func switch_car(dir):
	var ids = MODELS.keys()
	select_car(ids[posmod(ids.find(car.spec.id)+dir,ids.size())])
	save_data.set_value("garage","car",car.spec.id)
	persist()
	reset_race()
	show_garage()

func configure_physics(id):
	car = Car.new(Setup.build(Car.VEHICLES.data[id],save_data.get_value("abstimmung",id,{})))
	car.water = water
	car.steer_assist = options.value("assist")
	car.manual = options.value("manual")
	car.brake_declutch = options.value("declutch")
	car.damage.enabled = options.value("damage")

func select_course(track_id, feedback = Callable()):
	if course.id == track_id: return
	if landscape:
		tree_shower.bind(null)
		remove_child(landscape)
		landscape.queue_free()
		landscape = null
	course = circuit
	stage_environment = null
	if track_id != circuit.id:
		course = StageCourse.new(catalog.entries[track_id])
		landscape = Landscape.new()
		add_child(landscape)
		await landscape.setup(course,$Track,feedback)
		landscape.set_dusk(dusk)
		stage_environment = $WorldEnvironment.environment.duplicate()
		twilight.apply_haze(stage_environment,dusk,water,true)
		if water:
			WaterFilm.dress(landscape,water,course)
			if landscape.ridge: landscape.ridge.hide()
	tree_shower.bind(landscape if landscape else forest_cover)
	$Effects.project_ground = Callable() if landscape else circuit.rendered_ground
	$Effects.wake.ground_at = course.ground_at if landscape else circuit.rendered_ground
	pacenotes = Pacenotes.new(course)
	show_course()
	ghost.setup(course,save_path,WEATHER_KEYS[weather])
	ghost.set_car(car.spec,MODELS[car.spec.id])
	ui.setup(course)

func show_course():
	$Track.visible = course==circuit
	if landscape: landscape.show()
	camera.environment = stage_environment
	camera.far = 170000 if landscape else 9000

func time_label():
	return "Tageszeit     ‹  %s  ›" % ("Dämmerung" if dusk else "Tag")

func weather_label():
	return "Wetter     ‹  %s  ›" % WEATHER_NAMES[weather]

func cycle_weather(direction):
	set_weather(posmod(weather+direction,WEATHER_NAMES.size()))
	save_data.set_value("rennen","wetter",WEATHER_KEYS[weather])
	save_data.set_value("rennen","regen",weather==Weather.RAIN)
	persist()
	ui.buttons[catalog.entries.size()+1].text = weather_label()

func lap_label():
	return "1 Runde" if lap_count == 1 else "%d Runden" % lap_count

func track_menu():
	state = "tracks"
	lights.set_active(dusk)
	pending_track = course.id
	track_choices(catalog.entries.keys().find(course.id))

func track_choices(focus):
	var entries = []
	for track_id in catalog.entries:
		var mark = "✓   " if track_id == pending_track else "      "
		entries.append(["stage/"+track_id,mark+catalog.entries[track_id].title])
	entries.append(["daytime",time_label()])
	entries.append(["weather",weather_label()])
	if catalog.entries[pending_track].get("circuit",false):
		entries.append(["laps","Distanz    "+lap_label(),"fewer","more",lap_count>1,lap_count<MAX_LAPS])
	entries.append(["start","Rennen starten"])
	entries.append(["main","Zurück"])
	ui.menu("STRECKENAUSWAHL","Strecke wählen und Rennen einrichten",entries,"",focus)

func change_laps(step):
	if not catalog.entries[pending_track].get("circuit",false): return
	lap_count = clampi(lap_count+step,1,MAX_LAPS)
	save_data.set_value("rennen","runden",lap_count)
	persist()
	track_choices(catalog.entries.size()+2)

func preview_track(action):
	if state != "tracks": return
	var id = action.get_slice("/",1) if action.begins_with("stage/") else pending_track
	preview.show_entry(catalog.entries[id],lap_label())

func place_car(index):
	pacenotes.sync(index)
	car.reset(course.points[index],course.direction(index))
	car.sample_road(course,0.0)
	cam_heading = car.heading
	snap = true
	$Effects.prior.clear()
	landing_shake = 0
	pose(0)

func reset_race():
	tree_shower.clear()
	for board in course.boards: board.reset()
	car.damage.repair()
	$Effects.clear()
	place_car(3 if course==circuit else 0)
	if course==circuit: scenery.reset()
	ghost.start_lap()
	laps.clear()
	splits.clear()
	distance_m = 0.0
	max_kmh = 0.0
	ui.results.hide()
	last_checkpoint = 0
	next_checkpoint = 0
	elapsed = 0
	lap_start = 0
	countdown = COUNTDOWN
	wrong_way = 0
	surface = course.surface(course.nearest(car.x,car.y))
	message("",0)

func leave_workshop():
	if not workshop or not workshop.visible: return
	service.close()
	workshop.hide()
	show_course()
	$Sun.show()
	$Effects.show()

func main_menu(selected = 0):
	$Sound.silence()
	preview.hide()
	leave_workshop()
	state = "menu"
	lights.set_active(false)
	menu_film.select_vehicle(MODELS[car.spec.id],car.spec,course.data.surfaces)
	menu_film.lights.set_active(dusk)
	if menu_film.paint_index != livery_index():
		apply_livery(menu_film.hero)
		menu_film.paint_index = livery_index()
	menu_film.show()
	$Sun.hide()
	menu_film.lens.make_current()
	reset_race()
	ui.set_hud(false)
	var kind = catalog.entries[course.id].get("kind","Bergprüfung")
	var title = catalog.entries[course.id].title+(" · "+kind if course.open_stage else " · "+lap_label())
	var conditions = ("Dämmerung" if dusk else "Tag")+"  /  "+WEATHER_NAMES[weather]
	var entries = MAIN.duplicate()
	if updater.available(): entries.insert(4,["update","Updates"])
	ui.main_menu(entries,car.spec,title,conditions,HELP % [Controls.key_name(controls.keys.key_gas),
		Controls.key_name(controls.keys.key_brake),Controls.key_name(controls.keys.key_left),Controls.key_name(controls.keys.key_right),Controls.key_name(controls.keys.key_handbrake)],selected)

func start_race():
	preview.hide()
	leave_workshop()
	reset_race()
	state = "countdown"
	lights.set_active(dusk)
	ui.panel.hide()
	ui.set_hud(true)
	ui.race_hud(self)
	message("3",1)

func enter_garage():
	if not workshop:
		await garage_progress("Werkstatt laden …",0)
		var packed = await Loader.fetch(get_tree(),WORKSHOP_PATH,garage_resource_progress)
		if not packed:
			message("Die Garage konnte nicht geladen werden.",4)
			return
		workshop = packed.instantiate()
		workshop.staged_build = true
		workshop.position = Vector3(-2000,0,-2000)
		workshop.scale = Vector3.ONE*Car.SCALE
		add_child(workshop)
		await workshop.build(garage_progress)
		options.update_lighting(options.value("lighting"))
		await garage_progress("Fahrzeug auf die Hebebühne stellen …",0.97)
	orbit = 0.88
	orbit_pitch = 0.28
	orbit_idle = 0
	garage_shot = GARAGE_SHOT_SECONDS
	show_garage()
	update_garage_camera(0)
	if iris.feedback.visible: await garage_progress("Garage bereit",1)

func garage_resource_progress(fraction):
	iris.progress.value = maxf(iris.progress.value,0.42*fraction)

func garage_progress(status, fraction):
	await iris.report("Garage",status,fraction)

func show_garage():
	state = "garage"
	lights.set_active(false)
	workshop.show()
	$Track.hide()
	if landscape: landscape.hide()
	$Sun.hide()
	$Effects.hide()
	camera.environment = workshop.environment
	model.position = workshop.fit_car(car.spec)
	model.rotation = Vector3.ZERO
	body.rotation = Vector3.ZERO
	service.overview()

func pause_menu(selected = 0):
	state = "paused"
	ui.menu("PAUSE","P oder Esc zum Weiterfahren",PAUSE,"",selected)

func settings():
	if not settings_screen:
		settings_screen = SettingsScreen.new()
		ui.root.add_child(settings_screen)
		settings_screen.back.connect(menu_action.bind("back"))
	previous_disable_3d = get_viewport().disable_3d
	state = "settings"
	ui.panel.hide()
	get_viewport().disable_3d = true
	settings_screen.open(options)

func menu_action(id):
	if iris.busy: return
	match id:
		"update": updater.open(self)
		"update_install": updater.install()
		"update_back": updater.back()
		"quit":
			if state != "menu": return
			if OS.has_feature("web"):
				var page = JavaScriptBridge.get_interface("document")
				var notice = page.createElement("p")
				notice.textContent = "Spiel beendet. Du kannst diesen Tab schließen."
				notice.style.cssText = "position:fixed;inset:0;display:grid;place-items:center;margin:0;background:#141d20;color:white;font:1.2rem system-ui;z-index:9999"
				page.body.appendChild(notice)
			get_tree().quit()
		"drive": await iris.travel(start_race)
		"start":
			if state == "tracks": await iris.travel(start_stage.bind(pending_track))
		"laps","more","fewer":
			if state == "tracks": change_laps(-1 if id=="fewer" else 1)
		"prev","next":
			if state == "finished": ui.results.turn(-1 if id=="prev" else 1)
		"main":
			var selected = 1 if state == "garage" else (3 if state == "tracks" else 0)
			await iris.travel(main_menu.bind(selected))
		"weather":
			if state=="tracks": cycle_weather(1)
		"daytime":
			if state != "tracks": return
			set_dusk(not dusk)
			save_data.set_value("rennen","daemmerung",dusk)
			persist()
			ui.buttons[catalog.entries.size()].text = time_label()
		"tracks":
			ui.results.hide()
			if state == "menu": await iris.travel(track_menu)
			else: track_menu()
		"garage": await iris.travel(enter_garage)
		"switch": switch_car(1)
		"settings":
			settings_parent = state
			if state == "menu": await iris.travel(settings)
			else: settings()
		"back":
			if settings_parent == "paused": pause_menu(2)
			else: await iris.travel(main_menu.bind(2))
		"resume":
			state = paused_from
			ui.panel.hide()
			snap = true
		_:
			if state == "garage": service.action(id)
			elif state == "tracks" and id.begins_with("stage/"):
				pending_track = id.get_slice("/",1)
				track_choices(catalog.entries.size())

func start_stage(track_id):
	await select_course(track_id,stage_feedback)
	save_data.set_value("rennen","strecke",track_id)
	persist()
	start_race()

func stage_feedback(caption, point, total):
	await iris.report(catalog.entries[course.id].title,caption+" aufbauen …",float(point)/total)

func persist():
	display.store()
	if save_data.save(save_path) == OK: return true
	message("Spielstand konnte nicht gespeichert werden.",3)
	return false

func record_key(key):
	# Der bisherige Schlüssel gilt weiterhin für drei Runden und offene Prüfungen.
	if key=="best_race" and not course.open_stage and lap_count!=DEFAULT_LAPS:
		return "best_race_%d" % lap_count
	return key

func record(key):
	return save_data.get_value(record_section(),record_key(key),0.0)

func record_section():
	var section = course.record_id+"/"+car.spec.id if landscape else car.spec.id
	return section+"/"+WEATHER_KEYS[weather] if water else section

func _input(event):
	if not is_node_ready(): return
	var stick_step = controls.track(event, state=="menu")
	if state=="menu":
		if event is InputEventJoypadButton or stick_step!=KEY_NONE: ui.home.set_pad(true)
		elif event is InputEventKey or event is InputEventMouseMotion: ui.home.set_pad(false)
	if iris.busy:
		get_viewport().set_input_as_handled()
		return
	if state == "settings" and not settings_screen.binding.is_empty():
		if event is InputEventKey and event.pressed and not event.echo:
			settings_screen.capture(event.keycode)
		elif event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B:
			settings_screen.capture(KEY_ESCAPE)
		if event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion:
			get_viewport().set_input_as_handled()
			return
	if state == "settings" and event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_BUTTON_LEFT_SHOULDER,JOY_BUTTON_RIGHT_SHOULDER]:
		settings_screen.open_tab(settings_screen.tab+(-1 if event.button_index == JOY_BUTTON_LEFT_SHOULDER else 1))
		get_viewport().set_input_as_handled()
		return
	if state == "garage" and event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT and not ui.panel.get_global_rect().has_point(event.position):
		orbit += event.relative.x*0.007
		orbit_pitch = clampf(orbit_pitch+event.relative.y*0.007,0.06,0.48)
		orbit_idle = 0
	var in_menu = state not in ["countdown","racing"]
	if stick_step != KEY_NONE and in_menu:
		handle_key(stick_step)
		return
	if event is InputEventJoypadButton:
		if not event.pressed: return
		if state=="menu" and event.button_index==JOY_BUTTON_Y:
			ui.home.toggle_help()
			return
		var mapped = controls.action(event.button_index,in_menu)
		if mapped is String: pad_action(mapped)
		elif mapped != KEY_NONE: handle_key(mapped)
		return
	if not event is InputEventKey or not event.pressed or event.echo: return
	handle_key(event.keycode)

## Knöpfe der Touch-Steuerung.
func touch_action(id):
	match id:
		"pause": handle_key(KEY_ESCAPE)
		"camera": handle_key(KEY_C)
		"reset": handle_key(KEY_R)
		"shift_up": shift(1)
		"shift_down": shift(-1)

## Gamepad-Aktionen ohne passende Taste der Tastatur.
func pad_action(id):
	match id:
		"shift_up": shift(1)
		"shift_down": shift(-1)
		"camera_prev":
			camera_mode = posmod(camera_mode-1,CAMERAS.size())
			snap = true
			message(CAMERAS[camera_mode],0.9)
		"settings":
			paused_from = state
			pause_menu(2)
			menu_action("settings")

func shift(dir):
	if state not in ["countdown","racing"]: return
	if not car.manual: message("Schaltung: Automatik (in den Einstellungen umstellen)",1.5)
	else: car.shift(dir)

func handle_key(key):
	if iris.busy: return
	if key == KEY_M:
		options.change("muted",not $Sound.muted)
		if state == "settings": settings_screen.select(settings_screen.selected)
		else: message("Ton aus" if $Sound.muted else "Ton an",0.8)
	elif state == "settings": settings_screen.key(key)
	elif key == KEY_C:
		camera_mode = (camera_mode+1)%CAMERAS.size()
		snap = true
		message(CAMERAS[camera_mode],0.9)
	elif state == "garage":
		service.key(key)
	elif key in [KEY_ESCAPE,KEY_P] and state in ["countdown","racing","paused"]:
		if state == "paused": menu_action("resume")
		else:
			paused_from = state
			pause_menu()
	elif state == "menu" and (key==KEY_F1 or (key==KEY_ESCAPE and ui.home.info.visible)):
		ui.home.toggle_help()
	elif state == "menu" and key in [KEY_LEFT,KEY_A,KEY_RIGHT,KEY_D]:
		ui.select(ui.selected+(-1 if key in [KEY_LEFT,KEY_A] else 1))
	elif state == "tracks" and key in [KEY_LEFT,KEY_RIGHT,KEY_A,KEY_D]:
		var action = ui.buttons[ui.selected].get_meta("action")
		if action=="weather": cycle_weather(-1 if key in [KEY_LEFT,KEY_A] else 1)
		elif action=="daytime": menu_action(action)
		elif action=="laps": change_laps(-1 if key in [KEY_LEFT,KEY_A] else 1)
	elif state == "finished" and key in [KEY_LEFT,KEY_RIGHT,KEY_A,KEY_D]:
		ui.results.turn(-1 if key in [KEY_LEFT,KEY_A] else 1)
	elif state == "finished" and key == KEY_ESCAPE: menu_action("main")
	elif state == "tracks" and key == KEY_ESCAPE: menu_action("main")
	elif state == "updates" and key == KEY_ESCAPE: updater.back()
	elif state in ["menu","paused","finished","tracks","updates"]:
		if key in [KEY_UP,KEY_W]: ui.select(ui.selected-1)
		elif key in [KEY_DOWN,KEY_S]: ui.select(ui.selected+1)
		elif key in [KEY_ENTER,KEY_KP_ENTER]: ui.confirm()
	elif state == "racing" and key == KEY_R: place_car(last_checkpoint if landscape else (last_checkpoint+2)%course.points.size())
	elif key == KEY_E: shift(1)
	elif key == KEY_Q: shift(-1)

func message(text, seconds):
	ui.notice.text = text
	message_time = seconds

func _physics_process(dt):
	if iris.busy: return
	if state in ["paused","settings"]: return
	if message_time > 0:
		message_time -= dt
		if message_time <= 0: message("",0)
	if state == "garage":
		service.advance(dt)
		return
	if state in ["menu","updates"]: return
	if state == "tracks":
		if course==circuit: scenery.update_people(dt,car)
		return
	if state == "finished": return
	if state == "countdown":
		countdown -= dt
		if countdown <= 0:
			state = "racing"
			message("LOS!",0.8)
		else: message(str(ceili(countdown)),1)
	var racing = state == "racing"
	if racing: elapsed += dt
	controls.read(inputs,racing)
	var before = Vector2(car.x,car.y)
	var near = course.nearest(car.x,car.y)
	if racing: car.drive_on(course,dt,inputs,course.collide)
	surface = course.data.surfaces.air if car.airborne else course.surface(near)
	landing_shake = maxf(landing_shake*exp(-6*dt),clampf(car.landing_speed*Car.SCALE/150,0,1.5))
	if course==circuit:
		scenery.update_posts(dt,car)
		scenery.update_people(dt,car)
	for board in course.boards: board.advance(course,dt)
	if water: tree_shower.advance(dt)
	$Effects.update(dt,car)
	pose(dt)
	if racing:
		ghost.record(elapsed-lap_start,car)
		var after = course.nearest(car.x,car.y)
		var metres_per_second = car.speed/Car.SCALE
		distance_m += metres_per_second*dt
		max_kmh = maxf(max_kmh,metres_per_second*3.6)
		stage_progress(before,Vector2(car.x,car.y))
		if state=="finished": return
		var call = pacenotes.update(int(after.x),car.speed/Car.SCALE,dt)
		if call: announce(call)
		var forward = Vector2.from_angle(course.direction(int(after.x)))
		var dot = Vector2(car.vx,car.vy).dot(forward)/maxf(1,car.speed)
		wrong_way = wrong_way+dt if car.speed > 80 and dot < -0.5 else 0
		if wrong_way > 1 and message_time <= 0: message("Falsche Richtung!",0.5)
	if state != "finished": ui.race_hud(self)

## Beifahrer-Ansage: im Bild und, wenn gewählt und der Ton an ist, als Stimme.
func announce(text):
	var mode = options.value("codriver")
	if mode == "Aus":
		ui.codriver_panel.hide()
		return
	ui.pacenote(text)
	if mode == "Stimme und Text" and voice and not $Sound.muted:
		DisplayServer.tts_speak(text,voice,80,1.0,1.25)

## Deutsche Stimme der Sprachausgabe des Systems (offline), sonst "".
func german_voice():
	if DisplayServer.get_name() == "headless" or not ProjectSettings.get_setting("audio/general/text_to_speech",false):
		return ""
	var voices = DisplayServer.tts_get_voices_for_language("de")
	return voices[0] if not voices.is_empty() else ""

func stage_progress(before, after):
	if state != "racing": return
	var gates = course.data.checkpoints
	var target = course.points.size()-1 if course.open_stage else 0
	if next_checkpoint < gates.size(): target = int(gates[next_checkpoint])
	if not course.crosses_gate(before,after,target): return
	last_checkpoint = target
	if next_checkpoint < gates.size():
		splits.append(elapsed-lap_start)
		next_checkpoint += 1
		message("CP %d/%d   ·   %s" % [next_checkpoint,gates.size(),ui.time_text(splits.back())],1)
		return
	laps.append(elapsed-lap_start)
	ghost.finish_lap(laps.back(),car)
	if course.open_stage or laps.size() >= lap_count:
		finish()
		return
	lap_start = elapsed
	next_checkpoint = 0
	var title = "Letzte Runde!" if laps.size() == lap_count-1 else "Runde %d" % (laps.size()+1)
	message("%s   %s" % [title,ui.time_text(laps.back())],1.8)

func finish():
	state = "finished"
	car.stop()
	pose(0)
	$Sound.silence()
	var fastest = laps.min()
	var previous = record("best_race")
	if previous <= 0 or elapsed < previous:
		save_data.set_value(record_section(),record_key("best_race"),elapsed)
	if record("best_lap") <= 0 or fastest < record("best_lap"):
		save_data.set_value(record_section(),"best_lap",fastest)
	message("",0)
	persist()
	ui.set_hud(false)
	ui.show_result(self,previous)

func pose(dt):
	motion.capture(self,dt)
	bodywork.update(car.damage)
	bodywork.soil($Effects.sediment)
	lights.brake(car.brake_level > 0.05)

func _process(dt):
	if water:
		rain.visible = state not in ["garage","settings"]
		if rain.visible:
			var film = state in ["menu","updates"]
			var interval = minf(dt,.25)*menu_film.SLOW_MOTION if film else dt
			var low = options.value("lighting")=="Niedrig" or options.value("resolution")<=70
			rain.follow(menu_film.lens if film else camera,0.0 if state=="paused" else interval,low,dusk)
			water.animate(rain.seconds)
	ui.set_touch(ui.touch.active and state in ["countdown","racing"])
	ui.touch.manual = car.manual
	var testing = state == "garage" and service.bench.running
	var source = car
	var view = camera_mode
	if testing:
		source = service.bench.motor
		view = $Sound.View.BENCH
	if source:
		var audible = not iris.switching and (testing or state in ["countdown","racing"])
		$Sound.synthesize(source,audible,dt,view)
	if iris.switching: return
	if state in ["paused","settings"]: return
	var ghost_time = elapsed-lap_start
	if state in ["countdown","racing","finished"]:
		if not iris.busy:
			motion.draw(self,1.0 if state == "finished" else Engine.get_physics_interpolation_fraction())
		var habitat = landscape if landscape else forest_cover
		habitat.bend_grass(model.global_position,car.heading,Vector2(car.vx,car.vy).length()/Car.SCALE)
		ghost_time = maxf(0,ghost_time-(1.0-motion.fraction)*motion.tick_seconds)
	ghost.show_at(ghost_time,state in ["countdown","racing"],car,dt)
	if state in ["menu","updates"]:
		menu_film.advance(dt)
		return
	var k = car.spec.cameraScale
	var center = model.position
	if state == "garage":
		update_garage_camera(0.0 if iris.busy and iris.aperture == 0 else dt)
		return
	if state == "tracks":
		orbit += 0.25*dt
		var target = center+Vector3.UP*12*k
		camera.position = target+Vector3(cos(orbit)*cos(0.27),sin(0.27),sin(orbit)*cos(0.27))*135*k
		camera.position.y = maxf(camera.position.y,course.height_at(camera.position.x,camera.position.z)+3)
		camera.look_at(target)
		camera.fov = 62
		snap = true
		return
	var back = controls.look_back()
	if back != looking_back:
		snap = true
		looking_back = back
	var ratio = motion.speed_ratio
	var fov = FOV[camera_mode]+BOOST[camera_mode]*ratio
	camera.fov = fov if snap else lerpf(camera.fov,fov,1-exp(-3*dt))
	shake_time += dt
	if camera_mode >= 2:
		var cockpit = camera_mode == 2
		var eye = views.eye if cockpit else (views.hoodBackEye if back else views.hoodEye)
		var look = views.look if cockpit else (views.hoodBackLook if back else views.hoodLook)
		if cockpit and back: look = 2*eye-look
		camera.position = body.to_global(eye)
		if cockpit:
			var rough = {"Asphalt":0.03,"Schotter":0.1,"Bankett":0.25,"Wiese":0.4}.get(surface.name,0)
			camera.position.y += options.camera_shake*(rough*ratio+motion.landing)*(sin(37*shake_time)+0.5*sin(61*shake_time))
		camera.look_at(body.to_global(look),body.global_basis.y.normalized())
	else:
		cam_heading = motion.chase_heading if snap else lerp_angle(cam_heading,motion.chase_heading,1-exp(-4*dt))
		var front = Vector3(cos(cam_heading),0,sin(cam_heading))*(-1 if back else 1)
		var wide = camera_mode == 1
		var pos = center-front*(165 if wide else 95)*k+Vector3.UP*(100 if wide else 40)*k
		var look = center+front*(60 if wide else 45)*k+Vector3.UP*(10 if wide else 14)*k
		chase_position = pos if snap else chase_position.lerp(pos,1-exp(-10*dt))
		cam_target = look if snap else cam_target.lerp(look,1-exp(-12*dt))
		chase_position.y = maxf(chase_position.y,course.height_at(chase_position.x,chase_position.z)+10)
		camera.position = chase_position+Vector3.UP*options.camera_shake*motion.landing*sin(shake_time*47)
		camera.look_at(cam_target)
	snap = false

func update_garage_camera(dt):
	# Vom tieferen Blick auf die Fahrzeugfront in einem Bogen zur frei drehbaren Werkstattansicht.
	garage_shot = maxf(0,garage_shot-dt)
	var intro = smoothstep(0,1,garage_shot/GARAGE_SHOT_SECONDS)
	if garage_shot == 0:
		orbit_idle += dt
		if orbit_idle >= 5 and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT): orbit += 0.085*dt
	var azimuth = orbit-0.58*intro
	var pitch = orbit_pitch-0.12*intro
	var distance = (6.8+1.6*intro)*Car.SCALE
	var eye = Vector3(cos(azimuth)*cos(pitch),sin(pitch),sin(azimuth)*cos(pitch))
	var target = model.position+Vector3.UP*(0.68+0.12*intro)*Car.SCALE
	camera.position = target+eye*distance
	var across = Vector3(-sin(azimuth),0,cos(azimuth))
	camera.look_at(target+across*(1.35-0.38*intro)*Car.SCALE)
	camera.fov = 52+4*intro
	snap = true
