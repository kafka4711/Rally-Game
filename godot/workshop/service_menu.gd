extends RefCounted
const Setup = preload("res://workshop/setup.gd")
const Dyno = preload("res://workshop/dyno.gd")
const Chart = preload("res://workshop/chart.gd")
var game
var ui
var page = ""
var category = ""
var draft = {}
var bench = Dyno.new()
var chart
var readout
var last_runs = {}
var reference = PackedVector3Array()
var display_timer = 0.0

func _init(owner_game):
	game = owner_game
	ui = game.ui

func base():
	return game.car.VEHICLES.data[game.car.spec.id]

func close():
	page = ""
	bench.running = false
	chart = null
	readout = null

func overview(selected = 0):
	close()
	var best = ui.record_text(game.record("best_race"))
	var times = "Beste Runde   %s     Rennen   %s" % [ui.record_text(game.record("best_lap")),best]
	if game.course.open_stage: times = "%s · Bestzeit   %s" % [game.course.meta.title,best]
	var entries = [["switch","Fahrzeug wechseln"],["setup","Fahrzeugabstimmung"],["dyno","Leistungsprüfstand"]]
	var schemes = game.car.spec.get("liveries",[])
	if not schemes.is_empty():
		entries.append(["livery","Lackierung   ·   "+schemes[game.livery_index() % schemes.size()].name])
	entries.append(["main","Zum Hauptmenü"])
	ui.menu("GARAGE",game.car.spec.name,entries,
		"%s\n%s\n← → Fahrzeug wechseln · Maus ziehen zum Drehen" % [
		game.car.spec.description,times],selected,true)

func groups(selected = 0):
	page = "groups"
	var changed = draft != Setup.clean(base(),game.save_data.get_value("abstimmung",base().id,{}))
	ui.menu("ABSTIMMUNG",base().name+"   ·   "+("Ungespeichert" if changed else "Gespeichert"),
		[["suspension","Fahrwerk"],["alignment","Achsgeometrie"],["drive_setup","Bremsen und Antrieb"],["standard","Werkswerte laden"],
		["apply","Übernehmen"],["cancel","Verwerfen und zurück"]],"",selected,true)

func fields(selected = 0):
	page = "fields"
	var entries = []
	for key in Setup.GROUPS[category]:
		if not Setup.available(base(),key): continue
		var field = Setup.FIELDS[key]
		var n = draft.get(key,0)
		entries.append([key,"%s    %s" % [field.name,Setup.display(base(),draft,key)],
			"minus/"+key,"plus/"+key,n > Setup.minimum(base(),key),n < field.max])
	entries.append(["categories","Zur Übersicht"])
	ui.menu(category.to_upper(),base().name,entries,"← → ändern · Werkswert und Wirkung zur Auswahl",selected,true)
	ui.parameter_hint()

func hint(id):
	if page != "fields" or not Setup.FIELDS.has(id): return ""
	return "Werk   "+Setup.display(base(),{},id)+"   ·   "+Setup.FIELDS[id].help

func change(key, direction):
	var field = Setup.FIELDS[key]
	var n = clampi(draft.get(key,0)+direction,Setup.minimum(base(),key),field.max)
	if n != 0: draft[key] = n
	else: draft.erase(key)
	for i in ui.buttons.size():
		if ui.buttons[i].get_meta("action") == key:
			fields(i)
			break

func dyno():
	page = "dyno"
	ui.menu("ROLLENPRÜFSTAND",base().name,[["run","Volllastlauf starten"],["garage_home","Zur Garage"]],
		"Rollenleistung und Rollenmoment im 4. Gang",0,true)
	chart = Chart.new()
	chart.max_rpm = base().maxRpm
	chart.bench = bench
	chart.previous = reference
	ui.stack.add_child(chart)
	ui.stack.move_child(chart,3)
	readout = ui.label(ui.stack,"",15,ui.LIGHT)
	ui.stack.move_child(readout,4)
	update_display()
	ui.fit_garage()

func update_display():
	chart.queue_redraw()
	var status = "Bereit"
	if bench.running: status = "%d 1/min   ·   %.1f s" % [bench.motor.rpm,bench.elapsed]
	elif not bench.samples.is_empty(): status = "Abgeschlossen   ·   %.1f s" % bench.elapsed
	readout.text = "%s\nSpitze   %.1f kW bei %d 1/min\n            %.0f Nm bei %d 1/min" % [
		status,bench.peak_power.y,bench.peak_power.x,bench.peak_torque.y,bench.peak_torque.x]
	readout.text = readout.text.replace(".",",")
	if not reference.is_empty(): readout.text += "\nBlasse Kurven   ·   vorheriger Lauf"
	ui.buttons[0].text = "Lauf neu starten" if bench.running else "Volllastlauf starten"

func advance(dt):
	if page != "dyno" or not bench.running: return
	bench.advance(dt)
	for wheel in game.wheels: wheel.rotation.z -= bench.wheel_speed*dt
	game.workshop.spin(bench.drum_speed*dt)
	display_timer += dt
	if display_timer >= 0.08 or not bench.running:
		update_display()
		display_timer = 0
	if not bench.running: last_runs[base().id] = bench.samples.duplicate()

func action(id):
	match id:
		"setup":
			draft = Setup.clean(base(),game.save_data.get_value("abstimmung",base().id,{}))
			groups()
		"suspension","alignment","drive_setup":
			category = {"suspension":"Fahrwerk","alignment":"Achsgeometrie","drive_setup":"Bremsen und Antrieb"}[id]
			fields()
		"categories": groups(Setup.GROUPS.keys().find(category))
		"standard":
			draft.clear()
			groups(3)
		"apply":
			var previous = game.save_data.get_value("abstimmung",base().id,{})
			game.save_data.set_value("abstimmung",base().id,draft.duplicate())
			if not game.persist():
				game.save_data.set_value("abstimmung",base().id,previous)
				return
			game.configure_physics(base().id)
			overview(1)
		"cancel": overview(1)
		"garage_home": overview(2)
		"livery":
			game.next_livery()
			overview(3)
		"dyno":
			bench = Dyno.new()
			reference = last_runs.get(base().id,PackedVector3Array())
			dyno()
		"run":
			reference = last_runs.get(base().id,PackedVector3Array())
			chart.previous = reference
			bench.start(game.car.spec)
			update_display()
			ui.fit_garage()
		_:
			if id.begins_with("minus/") or id.begins_with("plus/"):
				change(id.get_slice("/",1),-1 if id.begins_with("minus/") else 1)
			elif page == "fields" and Setup.FIELDS.has(id): change(id,1)

func key(code):
	if code in [KEY_LEFT,KEY_RIGHT,KEY_A,KEY_D]:
		if page == "": game.switch_car(-1 if code in [KEY_LEFT,KEY_A] else 1)
		elif page == "fields":
			var id = ui.buttons[ui.selected].get_meta("action")
			if Setup.FIELDS.has(id): change(id,-1 if code in [KEY_LEFT,KEY_A] else 1)
	elif code in [KEY_UP,KEY_W]: ui.select(ui.selected-1)
	elif code in [KEY_DOWN,KEY_S]: ui.select(ui.selected+1)
	elif code in [KEY_ENTER,KEY_KP_ENTER]: ui.confirm()
	elif code == KEY_ESCAPE:
		match page:
			"fields": action("categories")
			"groups": action("cancel")
			"dyno": action("garage_home")
			_: game.menu_action("main")
