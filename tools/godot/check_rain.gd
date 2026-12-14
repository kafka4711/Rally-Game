extends SceneTree
## Vergleichsbremsungen, Radkontakte und Wetterwechsel mit eigenem Spielstand.
const Car = preload("res://scripts/car.gd")
const Course = preload("res://scripts/course.gd")
const DT = 1.0/60
const BRAKE = {"gas":0.0,"brake":1.0,"steer":0.0,"handbrake":false}
var path = OS.get_temp_dir().path_join("rallye-regen-%d.cfg" % OS.get_process_id())
var failed = false

class Road:
	var surface = Course.DATA.data.surfaces.asphalt
	func ground_at(_x,_y): return Vector3.ZERO
	func surface_at_wheel(_pos): return surface

class Split:
	func sample(pos): return 1.0 if pos.y<0 else 0.0

func _initialize():
	call_deferred("run")

func check(ok,label):
	print(("OK  " if ok else "FEHLER  ")+label)
	if not ok: failed = true

func rolling(road,water):
	var car = Car.new(Car.VEHICLES.data.groupB.duplicate(true))
	car.reset(Vector2.ZERO,0)
	car.manual = true
	car.gear = 4
	car.water = water
	car.vx = 80.0/3.6*Car.SCALE
	car.wheel_omega.fill(car.vx/Car.SCALE/car.spec.tireRadius)
	car.sample_road(road,0.0)
	return car

func brake_run(road,water):
	var car = rolling(road,water)
	for i in 600:
		car.drive_on(road,DT,BRAKE)
		if car.speed/Car.SCALE<5.0/3.6: return car.x/Car.SCALE
	return INF

func compare(game):
	var road = Road.new()
	var fx = game.get_node("Effects")
	var asphalt_dirt = 0.0
	var winter = preload("res://weather/water_film.gd").new(true)
	for surface in [Course.DATA.data.surfaces.asphalt,Course.DATA.data.surfaces.road]:
		road.surface = surface
		var dry = brake_run(road,null)
		var wet = brake_run(road,game.water)
		check(is_finite(wet) and wet>dry*1.05,"%s · 80 auf 5 km/h · trocken %.2f m · Regen %.2f m" % [surface.name,dry,wet])
		var snow = brake_run(road,winter)
		check(is_finite(snow) and snow>wet,"%s · Schnee %.2f m" % [surface.name,snow])
		var car = rolling(road,Split.new())
		check(car.wheel_pool==Vector4(1,0,1,0) and car.grip_factor.x<car.grip_factor.y and car.water_drag.x>car.water_drag.y,"Pfütze nur links · "+surface.name)
		var fast = car.grip_factor.x
		car.vx = 4*Car.SCALE
		car.sample_road(road,0.0)
		check(fast<car.grip_factor.x,"Größerer Haftverlust bei hohem Tempo")
		car.vx = 20*Car.SCALE
		fx.clear()
		car.airborne = true
		for i in 10: fx.update(DT,car)
		check(fx.spray.count==0 and fx.sediment==Vector4.ZERO,"Kein Spritzwasser oder Schmutz im Sprung")
		car.airborne = false
		for i in 10: fx.update(DT,car)
		check(fx.spray.count>0 and fx.active==0,"Sprühfächer ohne Staub · "+surface.name)
		var first = fx.sediment
		for i in 60: fx.update(DT,car)
		check(fx.sediment.x>first.x and fx.sediment.x>fx.sediment.y,"Schicht wächst je Rad und Pfützentiefe")
		if surface.name=="Asphalt": asphalt_dirt = fx.sediment.x
		else: check(fx.sediment.x>asphalt_dirt*2.0,"Mehr Matsch auf Schotter als auf Asphalt")
		car.water = null
		check(car.grip_factor==Vector4.ONE and car.water_drag==Vector4.ZERO,"Trockenwerte wiederhergestellt")
	game.pose(0.0)
	var grime = game.bodywork.grime
	game.place_car(3)
	check(grime.length()>0 and game.bodywork.grime==grime,"Checkpoint erhält Schmutz")
	game.reset_race()
	check(game.bodywork.grime==Vector4.ZERO and fx.sediment==Vector4.ZERO,"Neues Rennen startet sauber")

func open_game():
	var g = load("res://main.tscn").instantiate()
	g.save_path = path
	root.add_child(g)
	g.set_process(false)
	g.set_physics_process(false)
	return g

func save_lap(g,seconds):
	g.save_data.set_value(g.record_section(),"lap",seconds)
	g.ghost.start_lap()
	g.ghost.record(0.0,g.car)
	g.ghost.record(0.1,g.car)
	g.ghost.finish_lap(seconds,g.car)
	g.persist()
	return g.ghost.file_path(g.car.spec.id)

func run():
	var g = open_game()
	var sun = g.twilight.sun.light_energy
	var dry_file = save_lap(g,80.0)
	await g.menu_action("tracks")
	g.ui.select(g.catalog.entries.size()+1)
	g.handle_key(KEY_RIGHT)
	var mat = g.get_node("Track/Teil2").get_active_material(0)
	check(g.water and mat.get_shader_parameter("hollows")==g.water.texture and mat.get_shader_parameter("raining"),"Rundkurs und Reifen verwenden dieselbe Karte")
	check(g.ghost.best==null and g.record("lap")==0,"Eigene Regenwertung")
	var wet_file = save_lap(g,94.0)
	g.menu_action("daytime")
	await g.menu_action("main")
	var film = g.menu_film
	check(g.dusk and film.lights.enabled and film.twilight.sky.get_shader_parameter("overcast"),"Dämmerung und Regen im Menü")
	check(film.crowd.umbrellas.multimesh.instance_count>0 and g.scenery.crowd.umbrellas.multimesh.instance_count>0,"Schirme im Film und auf dem Rundkurs")
	check(film.driver.car.water==g.water and film.trail.spray.count>0 and film.bodywork.grime.length()>0,"Menüfahrer wirbelt Schlamm auf")
	var start = g.rain.seconds
	g._process(.1)
	check(is_equal_approx(g.rain.seconds-start,.1*film.SLOW_MOTION) and is_equal_approx(mat.get_shader_parameter("wet_clock"),g.rain.seconds),"Tropfen und Pfützen folgen der Zeitlupe")
	compare(g)
	# Spielstand aus 0.2.2 enthält nur den Regenschalter.
	g.save_data.erase_section_key("rennen","wetter")
	g.persist()
	g.free()
	g = open_game()
	check(g.water and g.dusk and g.ghost.best and g.ghost.best.time==94 and g.record("lap")==94,"Regen, Dämmerung, Bestzeit und Geist nach Neustart")
	await g.menu_action("tracks")
	g.menu_action("daytime")
	for id in ["maryhill","pikes_peak","eifel"]:
		await g.menu_action("stage/"+id)
		await g.menu_action("start")
		g._process(DT)
		var rain_range = g.stage_environment.fog_depth_end
		var film_range = g.menu_film.lens.environment.fog_depth_end
		check(g.car.water==g.water and rain_range<10000 and g.rain.visible,"Regen auf "+id)
		await g.menu_action("tracks")
		g.ui.select(g.catalog.entries.size()+1)
		g.handle_key(KEY_RIGHT)
		check(g.water.snow and g.car.water==g.water and g.rain.material_override.get_shader_parameter("snow"),"Schneefall auf "+id)
		check(g.stage_environment.fog_depth_end<rain_range and g.menu_film.lens.environment.fog_depth_end<film_range,
			"Schneefall verdichtet den Dunst im Film und auf "+id)
		var banks = g.landscape.get_node("Schneewaelle")
		check(banks.visible and banks.mesh.get_surface_count()==1,"Schneewälle auf "+id)
		g.handle_key(KEY_LEFT)
		check(is_equal_approx(g.stage_environment.fog_depth_end,rain_range),"Regensicht wiederhergestellt")
		check(not banks.visible and not g.water.snow,"Schneewälle im Regen verborgen")
	await g.menu_action("stage/circuit")
	await g.menu_action("start")
	g.state = "racing"
	g.pause_menu()
	var frozen = g.rain.seconds
	g._process(.1)
	check(g.rain.seconds==frozen,"Pause hält den Regen an")
	await g.menu_action("main")
	await g.menu_action("tracks")
	g.ui.select(g.catalog.entries.size()+1)
	g.handle_key(KEY_LEFT)
	await g.menu_action("main")
	check(not g.water and not g.menu_film.driver.car.water and not g.rain.visible and not g.scenery.crowd.umbrellas.visible and g.twilight.sun.light_energy==sun,"Zurück zum trockenen Tag")
	check(g.ghost.best and g.ghost.best.time==80 and g.record("lap")==80,"Trockene Runde und Geist erhalten")
	await g.menu_action("tracks")
	g.ui.select(g.catalog.entries.size()+1)
	g.handle_key(KEY_LEFT)
	check(g.weather==g.Weather.SNOW and g.ghost.best==null and g.record("lap")==0,"Eigene Schneewertung")
	var snow_file = save_lap(g,110.0)
	g.menu_action("daytime")
	await g.menu_action("main")
	film = g.menu_film
	check(g.dusk and film.lights.enabled and film.driver.car.water.snow and not film.crowd.umbrellas.visible,"Dämmerung und Schnee im Menü")
	check(film.trail.snow and film.trail.spray.count>0 and film.trail.tracks.cursor>0 and film.trail.sediment==Vector4.ZERO,"Schneefahne und Spuren ohne Schlamm")
	g.free()
	g = open_game()
	mat = g.get_node("Track/Teil2").get_active_material(0)
	check(g.water and g.water.snow and g.ghost.best and mat.get_shader_parameter("snow") and not mat.get_shader_parameter("raining") and g.ghost.best.time==110 and g.record("lap")==110,"Schnee, Bestzeit und Geist nach Neustart")
	await g.menu_action("tracks")
	g.menu_action("weather")
	check(not g.water and not mat.get_shader_parameter("snow") and not g.get_node("Effects").snow,"Schnee lässt sich wieder abschalten")
	g.free()
	for file in [path,dry_file,wet_file,snow_file]: DirAccess.remove_absolute(file)
	quit(1 if failed else 0)
