extends SceneTree
## Streckenwechsel, Torüberquerungen und Spielstände mit isolierter Testdatei.
var failed = false
var g
var path = OS.get_temp_dir().path_join("rallye-etappen-%d.cfg" % OS.get_process_id())

func _initialize():
	call_deferred("run")

func check(ok, title):
	print(("OK  " if ok else "FEHLER  ")+title)
	if not ok: failed = true

func open_game():
	g = load("res://main.tscn").instantiate()
	g.save_path = path
	root.add_child(g)
	g.set_process(false)
	g.set_physics_process(false)

func run():
	open_game()
	check_circuit_ground()
	var args = OS.get_cmdline_user_args()
	if not args.is_empty():
		if args.size() == 2 and args[0] == "--fahren" and g.catalog.entries.has(args[1]) and args[1] != "circuit":
			await drive(args[1])
		else: check(false,"Erwartet: --fahren <Prüfungs-ID>")
		cleanup()
		return
	g.ui.select(3)
	g.handle_key(KEY_ENTER)
	await g.iris.finished
	g.handle_key(KEY_DOWN)
	check(g.preview.visible and g.preview.info.id == "maryhill","Vorschau folgt Tastaturauswahl")
	g.handle_key(KEY_ESCAPE)
	await g.iris.finished
	check(g.course.id == "circuit" and not g.preview.visible,"Abbrechen behält Rundkurs bei")
	var times = {}
	for stage in ["maryhill","pikes_peak","eifel"]:
		g.options.change("graphics_profile","Leistung")
		await g.menu_action("tracks")
		g.ui.select(g.catalog.entries.keys().find(stage))
		g.handle_key(KEY_ENTER)
		check(g.state=="tracks" and g.pending_track==stage and g.preview.visible,"Auswahl ohne Rennstart · "+stage)
		if stage=="eifel":
			g.ui.select(g.catalog.entries.size()+2)
			g.handle_key(KEY_LEFT)
			check(g.lap_count==2,"Rundenzahl vor dem Start wählbar")
		if stage=="maryhill":
			g.handle_key(KEY_RIGHT)
			g.handle_key(KEY_DOWN)
			g.handle_key(KEY_RIGHT)
			check(g.state=="tracks" and g.dusk and g.weather==g.Weather.RAIN and g.pending_track==stage,
				"Tageszeit und Wetter nach der Streckenauswahl vor dem ersten Start")
			g.handle_key(KEY_LEFT)
			g.handle_key(KEY_UP)
			g.handle_key(KEY_LEFT)
		g.ui.select(g.ui.buttons.size()-2)
		g.handle_key(KEY_ENTER)
		await g.iris.finished
		var c = g.course
		check(is_equal_approx(g.landscape.grass_scale,72.0/198.0) and not g.landscape.grass_shadows,
			"Neu geladene Wiese übernimmt das Leistungsprofil · "+stage)
		check(c.id == stage and not g.get_node("Track").visible and g.state == "countdown","Aktiver Start und richtige Geometrie · "+stage)
		var end = c.points.size()-1
		var forward = Vector2.from_angle(c.direction(end))
		g.stage_progress(c.points[end]-forward,c.points[end]+forward)
		check(g.next_checkpoint == 0 and g.state != "finished","Direktfahrt zum Ziel zählt nicht")
		g.state = "racing"
		var target = c.data.checkpoints[0]
		forward = Vector2.from_angle(c.direction(target))
		g.stage_progress(c.points[target]+forward,c.points[target]-forward)
		var side = forward.orthogonal()*c.data.roadWidth
		g.stage_progress(c.points[target]-forward+side,c.points[target]+forward+side)
		check(g.next_checkpoint == 0,"Gegenrichtung und Vorbeifahrt zählen nicht")
		g.stage_progress(c.points[target]-forward,c.points[target]+forward)
		g.handle_key(KEY_R)
		check(g.next_checkpoint == 1 and c.nearest(g.car.x,g.car.y).x == target,"Reset zum zuletzt durchfahrenen Tor")
		g.start_race()
		var max_error = 0.0
		for i in range(0,c.points.size(),7):
			var p = c.points[i]
			max_error = maxf(max_error,c.nearest(p.x,p.y).y)
			var y = c.height_at(p.x,p.y)/c.SCALE
			if not is_finite(y) or y < c.meta.start_m-80 or y > c.meta.finish_m+80: failed = true
		if c.open_stage:
			check(max_error < .1 and c.direction(end)==c.direction(end-1),"Mittellinie und offene Zielrichtung")
		else:
			check(max_error < .1 and absf(c.points[end].distance_to(c.points[0])/c.SCALE-5.)<.1 and absf(angle_difference(c.direction(end),c.direction(0)))<.02,"Geschlossener Rundkurs ohne Richtungssprung")
		check(c.surface(c.nearest(c.points[2].x,c.points[2].y)).name == ("Asphalt" if stage=="maryhill" else "Schotter"),"Belag passt zur Beschreibung")
		if stage=="eifel": check_eifel(c)
		check_pacenotes(stage)
		# Die vollständige Strecke segmentweise durch die reale Tor- und Ergebnislogik fahren.
		g.state = "racing"
		var count = 1 if c.open_stage else g.lap_count
		var segments = c.points.size()-1 if c.open_stage else c.points.size()
		for step in range(1,count*segments+1):
			var i = step%c.points.size()
			var p = c.points[i]
			g.elapsed += 0.42
			g.car.x = p.x
			g.car.y = p.y
			g.car.z = c.height_at(p.x,p.y)
			g.ghost.record(g.elapsed-g.lap_start,g.car)
			g.stage_progress(c.points[i-1],p)
		check(g.ui.results.visible and g.car.speed==0 and g.ui.results.splits==g.splits,"Ergebnis mit Zwischenzeiten und Stillstand · "+stage)
		times[stage] = g.elapsed
		check(g.state == "finished" and g.laps.size() == count and g.splits.size()==count*c.data.checkpoints.size() and g.next_checkpoint == c.data.checkpoints.size(),"Alle Tore bis ins Ziel · "+stage)
		check(is_equal_approx(g.record("best_race"),g.elapsed) and g.ghost.best != null,"Prüfungsrekord und Geist gespeichert")
		g.main_menu()
		await g.menu_action("garage")
		if RenderingServer.get_current_rendering_method()=="forward_plus":
			check(not g.workshop.environment.ssr_enabled and not g.stage_environment.volumetric_fog_enabled,
				"Leistungsprofil in Garage und Bergprüfung")
			g.options.change("graphics_profile","Hoch")
			check(g.workshop.environment.ssr_enabled and g.stage_environment.volumetric_fog_enabled,
				"Hohe Lichteffekte in bestehenden Szenen wieder aktiv")
		g.main_menu()
		check(g.landscape.visible and not g.get_node("Track").visible and g.camera.environment == g.stage_environment,"Garage kehrt zur aktiven Landschaft zurück")
	g.free()
	open_game()
	check(g.course.id == "eifel" and g.lap_count==2 and is_equal_approx(g.record("best_race"),times.eifel),"Auswahl und Bestzeit nach Neustart")
	var best_lap = g.record("best_lap")
	g.lap_count = 3
	check(g.record("best_race")==0. and g.record("best_lap")==best_lap,"Andere Distanz trennt Gesamtzeiten und behält die beste Runde")
	g.lap_count = 2
	check(is_equal_approx(g.record("best_race"),times.eifel),"Zwei-Runden-Rekord bleibt erhalten")
	g.select_course("maryhill")
	check(is_equal_approx(g.record("best_race"),times.maryhill) and is_equal_approx(g.ghost.best.time,times.maryhill),"Rekord und Geist zwischen Strecken getrennt")
	g.select_course("circuit")
	check(g.record("best_race") == 0 and g.ghost.best == null and g.get_node("Track").visible,"Rückkehr zur ursprünglichen Rundstrecke")
	cleanup()

func check_eifel(c):
	# Wenige Zehntelmillimeter vor der Linie rundet Vector2 bereits auf die nächste Runde.
	var start = c.points[0]
	var valid = true
	for t in [0.001,0.00006,0.00003,0.0,-0.00006,-0.001]:
		var p = start.lerp(c.points[-1] if t>0 else c.points[1],absf(t))
		var near = c.nearest(p.x,p.y)
		var index = int(near.x)
		if index<0 or index>=c.points.size():
			valid = false
			continue
		valid = valid and index==(c.points.size()-1 if t==0.001 else 0)
		valid = valid and c.surface(near)==c.data.surfaces.road
		g.pacenotes.sync(index)
		g.pacenotes.update(index,0.0,1.0/60)
	check(valid,"Gültige Belags- und Beifahrerindizes beidseits der Eifel-Startlinie")
	g.set_dusk(true)
	check(g.landscape.lamps.size()>0 and g.landscape.lamps[0].visible and g.landscape.lamp_material.get_shader_parameter("dusk"),
		"Dorflaternen und Fensterlicht bei Dämmerung")
	g.set_dusk(false)
	check(not g.landscape.lamps[0].visible,"Dorflaternen am Tag ausgeschaltet")
	var village = c.meta.asphalt_segments
	var matches = true
	for i in c.points.size()-1:
		var p = c.points[i].lerp(c.points[i+1],.5)
		var paved = i>=village[0] and i<village[1]
		matches = matches and (c.surface_at_wheel(p).name=="Asphalt")==paved
	check(matches and c.surfaces.size()==5 and c.surfaces[3].size()>0 and c.surfaces[4].size()==3*c.surfaces[3].size(),
		"320 Meter Asphalt im Dorf, Schotter auf beiden Feldwegen")
	var sections = {}
	for index in c.surfaces[4]:
		var uv = c.road_uv[index]
		if absf(absf(uv.x)-2.89)<.001:
			sections[uv.y*signf(uv.x)] = true
	var smooth = true
	for bend in [[920,965],[1025,1075]]:
		for half_meter in range(2*bend[0],2*bend[1]+1):
			smooth = smooth and sections.has(half_meter*.5) and sections.has(-half_meter*.5)
	check(smooth,"Bordsteine in beiden Dorfkurven im Halbmeterabstand")
	var signs = ["town","exit","30","70","pedestrian","left","right","bend_left","bend_right"]
	check(signs.all(func(key): return g.landscape.meshes.has("sign_"+key)),
		"Ortstafeln, Tempolimits, Gefahrenzeichen und Richtungstafeln")
	var kerb_ok = true
	for sample in [[855,.12,-1],[855,.12,1],[845,.02,-1],[865,.02,1],[825,0.,1],[1160,0.,-1]]:
		var index = int(sample[0]/5)
		var center = c.points[index]
		var along = Vector2.from_angle(c.direction(index))
		var p = center+Vector2(-along.y,along.x)*sample[2]*3.35*c.SCALE
		var lift = (c.height_at(p.x,p.y)-c.height_at(center.x,center.y))/c.SCALE
		kerb_ok = kerb_ok and absf(lift-sample[1])<.005
	check(kerb_ok,"Bürgersteig beidseitig zwölf Zentimeter hoch, an Einfahrten auf zwei Zentimeter abgesenkt")
	var calls = g.pacenotes.notes.filter(func(note): return note.kind=="surface")
	check(calls.size()==2 and calls[0].text=="Asphalt" and calls[1].text=="Schotter",
		"Beifahrer kündigt beide Belagwechsel an")
	var clear = true
	for cell in c.obstacles.values():
		for obj in cell:
			if c.nearest(obj.x,obj.y).y-obj.z < c.data.roadWidth*.5: clear = false
	check(clear,"Höfe, Zäune und Bäume lassen die Fahrbahn frei")

func check_circuit_ground():
	var track = g.get_node("Track")
	var ground = track.get_node("Teil2").mesh
	var continuous = ground.surface_get_material(0).get_shader_parameter("roadbed")
	for i in range(7,13):
		continuous = continuous and not track.get_node("Teil%d" % i).visible
	var arrays = ground.surface_get_arrays(0)
	var vertices = arrays[Mesh.ARRAY_VERTEX]
	var distances = arrays[Mesh.ARRAY_TEX_UV2]
	var half = g.course.data.roadWidth/21.0
	var verge = g.course.data.vergeWidth/10.5
	var regions = [false,false,false]
	var error = 0.0
	for i in range(0,vertices.size(),7):
		var v = vertices[i]
		error = maxf(error,absf(v.y-g.course.height_at(v.x,v.z)))
		var d = distances[i].x
		regions[0 if d < half else (1 if d < half+verge else 2)] = true
	check(continuous and not regions.has(false) and error < 0.005,"Fahrbahn, Bankett und Wiese teilen ein durchgehendes Gitter auf Fahrhöhe")

## Beifahrer auf der offenen Prüfung: alle Ansagen einmal, in Fahrtrichtung, kein Rücksprung zum Start.
func check_pacenotes(stage):
	var notes = g.pacenotes
	var ordered = true
	for i in range(1,notes.calls.size()): ordered = ordered and notes.calls[i].s > notes.calls[i-1].s
	notes.sync(0)
	notes.said.clear()
	for i in g.course.points.size(): notes.update(i,25.0,0.1)
	var again = notes.update(0,25.0,0.1)
	var texts = " ".join(notes.calls.map(func(c): return c.text))
	print("Aufschrieb ",stage," · ",notes.calls.size()," Ansagen · ",texts.left(160))
	if notes.closed:
		check(stage=="eifel" and ordered and notes.said.size()>=notes.calls.size()-1,"Umlaufender Aufschrieb in der Eifel")
		return
	check(not notes.closed and notes.calls.size() > 10 and ordered and notes.said.size() == notes.calls.size() and again == ""
		and not notes.calls[-1].text.ends_with("0"),"Beifahrer-Aufschrieb der Bergprüfung · "+stage)

func cleanup():
	var stages = g.catalog.entries.keys()
	g.free()
	for id in stages:
		var file = path.get_basename()+"_ghost_"+("eifel_ring" if id=="eifel" else id)+"_groupB.dat"
		if FileAccess.file_exists(file): DirAccess.remove_absolute(file)
	DirAccess.remove_absolute(path)
	quit(1 if failed else 0)

## Langsame Prüffahrt mit echten Lenk-, Gas- und Bremseingaben.
func drive(id):
	await g.menu_action("tracks")
	await g.menu_action("stage/"+id)
	if id=="eifel": g.change_laps(-1)
	await g.menu_action("start")
	var c = g.course
	var step = 1.0/30
	var stuck = 0.0
	var last_gate = -1
	for _tick in 140000:
		var car = g.car
		var m = c.nearest(car.x,car.y)
		var aim_i = mini(int(m.x)+2,c.points.size()-1) if c.open_stage else (int(m.x)+2)%c.points.size()
		var aim = c.points[aim_i]
		if c.open_stage and aim_i == c.points.size()-1: aim += Vector2.from_angle(c.direction(aim_i))*35
		var steer = angle_difference(car.heading,(aim-Vector2(car.x,car.y)).angle())
		var bend = absf(angle_difference(c.direction(int(m.x)),c.direction(int(m.x)+4)))
		var target = clampf(14.5/(1+2.5*bend),3.7,14.5)*c.SCALE
		g.controls.stick_x = clampf(steer*2.7,-1,1)
		g.controls.gas_pedal = clampf(0.25+(target-car.speed)*0.07,0.0,1.0)
		g.controls.brake_pedal = clampf((car.speed-target)*0.045,0.0,1.0)
		g._physics_process(step)
		if g.state == "finished":
			check(g.next_checkpoint == c.data.checkpoints.size() and g.ghost.best != null,
				"%s · Ziel nach %.1f s und %d Toren mit gespeicherter Bestfahrt" % [c.meta.title,g.elapsed,g.next_checkpoint])
			return
		stuck = 0 if last_gate != g.next_checkpoint else stuck+step
		last_gate = g.next_checkpoint
		if stuck > 66:
			print("Stecken geblieben ",id," ",m," Tor ",g.next_checkpoint," Zielindex ",c.data.checkpoints[mini(g.next_checkpoint,c.data.checkpoints.size()-1)])
			failed = true
			return
	check(false,"Ziel innerhalb der maximalen Schrittzahl erreichen")
