extends Node3D

const Car = preload("res://scripts/car.gd")
const Course = preload("res://scripts/course.gd")
const Scenery = preload("res://scripts/scenery.gd")
const MODELS = {"groupB":preload("res://assets/groupB.scn"), "compact":preload("res://assets/compact.scn")}
const TOTAL_LAPS = 3
const COUNTDOWN = 3.0
const CAMERAS = ["Verfolger","Verfolger weit","Cockpit","Motorhaube"]
const FOV = [62.0,62.0,72.0,66.0]
const BOOST = [14.0,14.0,8.0,12.0]
const MAIN = [["drive","Fahren"],["garage","Garage"],["settings","Einstellungen"]]
const PAUSE = [["resume","Weiterfahren"],["drive","Neustart"],["settings","Einstellungen"],["main","Hauptmenü"]]
const HELP = "↑ / W   Gas     ↓ / S   Bremsen und rückwärts\n← → / A D   Lenken     Leertaste   Handbremse\nC   Kamera     V halten   Rückblick     M   Ton\nR   Checkpoint     P / Esc   Pause"

var save_path = "user://rallye.cfg"
var course = Course.new()
var car
var scenery
var model: Node3D
var body: Node3D
var wheels = []
var pivots = []
var steering: Node3D
var views = {}
var save_data = ConfigFile.new()
var state = "menu"
var paused_from = ""
var settings_parent = "menu"
var countdown: float
var elapsed = 0.0
var laps = []
var lap_start = 0.0
var next_checkpoint = 0
var last_checkpoint = 0
var wrong_way = 0.0
var message_time = 0.0
var surface: Dictionary
var camera_mode = 0
var cam_heading = 0.0
var cam_target = Vector3.ZERO
var snap = true
var looking_back = false
var orbit = 0.0
var orbit_pitch = 0.28
var orbit_idle = 0.0
var shake_time = 0.0
var landing_shake = 0.0
var inputs = {"steer":0.0,"gas":false,"brake":false,"handbrake":false}
@onready var ui = $UI
@onready var camera = $Camera

func _ready():
	save_data.load(save_path)
	var id = save_data.get_value("garage","car","groupB")
	scenery = Scenery.new(course,$Track)
	select_car(id if MODELS.has(id) else "groupB")
	ui.setup(course)
	ui.action.connect(menu_action)
	main_menu()

func select_car(id):
	if model:
		remove_child(model)
		model.queue_free()
	car = Car.new(course.data.cars[id])
	car.steer_assist = save_data.get_value("settings","assist",true)
	model = MODELS[id].instantiate()
	add_child(model)
	body = model.find_child("Body")
	steering = model.find_child("Steering")
	wheels.clear()
	pivots.clear()
	for i in 4:
		wheels.append(model.find_child("Wheel%d" % i))
		pivots.append(model.find_child("Pivot%d" % i))
	for key in course.data.views[id]:
		var v = course.data.views[id][key]
		views[key] = Vector3(v[0],v[1],v[2])

func place_car(index):
	car.reset(course.points[index],course.direction(index))
	car.z = course.height_at(car.x,car.y)
	course.align_car(car)
	cam_heading = car.heading
	snap = true
	$Effects.prior.clear()
	pose(0)

func reset_race():
	place_car(3)
	scenery.reset()
	$Effects.clear()
	laps.clear()
	last_checkpoint = 0
	next_checkpoint = 0
	elapsed = 0
	lap_start = 0
	countdown = COUNTDOWN
	wrong_way = 0
	landing_shake = 0
	surface = course.data.surfaces.road
	message("",0)

func main_menu(selected = 0):
	state = "menu"
	reset_race()
	ui.set_hud(false)
	ui.menu("RALLYE 3D","Schotterpiste · 3 Runden",MAIN,"Auto   %s\n\n%s" % [car.spec.name,HELP],selected)

func start_race():
	reset_race()
	state = "countdown"
	ui.panel.hide()
	ui.set_hud(true)
	ui.race_hud(self)
	message("3",1)

func garage():
	state = "garage"
	ui.menu("GARAGE",car.spec.name,[["switch","←   Fahrzeug wechseln   →"],["main","Zurück"]],
		"%s\nBeste Runde   %s     Rennen   %s\nMaus ziehen zum Drehen · Esc / Enter zurück" % [
		car.spec.description,ui.record_text(record("best_lap")),ui.record_text(record("best_race"))],0,true)

func pause_menu(selected = 0):
	state = "paused"
	ui.menu("PAUSE","P oder Esc zum Weiterfahren",PAUSE,"",selected)

func settings():
	state = "settings"
	ui.menu("EINSTELLUNGEN","Lenkhilfe",[["toggle","Lenkhilfe   ·   "+("An" if car.steer_assist else "Aus")],["back","Zurück"]],
		"Mit Lenkhilfe lenkt das Auto im Drift selbst gegen.\n← → oder Enter zum Umschalten.")

func menu_action(id):
	match id:
		"drive": start_race()
		"main": main_menu(1 if state == "garage" else 0)
		"garage":
			orbit = car.heading+0.7
			orbit_pitch = 0.28
			orbit_idle = 0
			garage()
		"switch":
			select_car("compact" if car.spec.id == "groupB" else "groupB")
			save_data.set_value("garage","car",car.spec.id)
			persist()
			reset_race()
			garage()
		"settings":
			settings_parent = state
			settings()
		"back":
			if settings_parent == "paused": pause_menu(2)
			else: main_menu(2)
		"toggle":
			car.steer_assist = not car.steer_assist
			save_data.set_value("settings","assist",car.steer_assist)
			persist()
			settings()
		"resume":
			state = paused_from
			ui.panel.hide()
			snap = true

func persist():
	if save_data.save(save_path) != OK: message("Spielstand konnte nicht gespeichert werden.",3)

func record(key):
	return save_data.get_value(car.spec.id,key,0.0)

func _input(event):
	if not is_node_ready(): return
	if state == "garage" and event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		orbit += event.relative.x*0.007
		orbit_pitch = clampf(orbit_pitch+event.relative.y*0.007,0.03,1.25)
		orbit_idle = 0
	if not event is InputEventKey or not event.pressed or event.echo: return
	var key = event.keycode
	if key == KEY_M:
		$Sound.muted = not $Sound.muted
		message("Ton aus" if $Sound.muted else "Ton an",0.8)
	elif key == KEY_C:
		camera_mode = (camera_mode+1)%CAMERAS.size()
		snap = true
		message(CAMERAS[camera_mode],0.9)
	elif state == "garage":
		if key in [KEY_LEFT,KEY_RIGHT,KEY_A,KEY_D]: menu_action("switch")
		elif key in [KEY_ESCAPE,KEY_ENTER,KEY_KP_ENTER]: main_menu(1)
	elif key in [KEY_ESCAPE,KEY_P] and state in ["countdown","racing","paused"]:
		if state == "paused": menu_action("resume")
		else:
			paused_from = state
			pause_menu()
	elif state == "settings" and key == KEY_ESCAPE: menu_action("back")
	elif state == "settings" and ui.selected == 0 and key in [KEY_LEFT,KEY_RIGHT,KEY_A,KEY_D]: menu_action("toggle")
	elif state in ["menu","paused","finished","settings"]:
		if key in [KEY_UP,KEY_W]: ui.select(ui.selected-1)
		elif key in [KEY_DOWN,KEY_S]: ui.select(ui.selected+1)
		elif key in [KEY_ENTER,KEY_KP_ENTER]: ui.confirm()
	elif state == "racing" and key == KEY_R: place_car((last_checkpoint+2)%course.points.size())

func message(text, seconds):
	ui.notice.text = text
	message_time = seconds

func _physics_process(dt):
	if state == "paused" or (state == "settings" and settings_parent == "paused"): return
	if message_time > 0:
		message_time -= dt
		if message_time <= 0: message("",0)
	if state in ["menu","garage","settings"]:
		scenery.update_people(dt,car)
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
	inputs.gas = racing and (Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP))
	inputs.brake = racing and (Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN))
	var left = racing and (Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT))
	var right = racing and (Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT))
	inputs.steer = float(right)-float(left)
	inputs.handbrake = racing and Input.is_key_pressed(KEY_SPACE)
	var near = course.nearest(car.x,car.y)
	surface = course.data.surfaces.air if car.airborne else course.surface(near)
	var slope = Vector2.ZERO if car.airborne else course.gradient(car.x,car.y)
	car.update(dt,inputs,surface,slope)
	course.collide(car)
	var impact = course.vertical(car,dt)
	landing_shake = maxf(landing_shake*exp(-6*dt),clampf(impact/150,0,1.5))
	scenery.update_posts(dt,car)
	scenery.update_people(dt,car)
	$Effects.update(dt,car,course,surface,inputs.handbrake)
	pose(dt)
	if racing:
		var after = course.nearest(car.x,car.y)
		progress(after)
		var forward = Vector2.from_angle(course.direction(int(after.x)))
		var dot = Vector2(car.vx,car.vy).dot(forward)/maxf(1,car.speed)
		wrong_way = wrong_way+dt if car.speed > 80 and dot < -0.5 else 0
		if wrong_way > 1 and message_time <= 0: message("Falsche Richtung!",0.5)
	if state != "finished": ui.race_hud(self)

func progress(near):
	if near.y >= course.data.roadWidth: return
	var gates = course.data.checkpoints
	var target = int(gates[next_checkpoint]) if next_checkpoint < gates.size() else 0
	if posmod(int(near.x)-target,course.points.size()) >= 20: return
	last_checkpoint = target
	if next_checkpoint < gates.size():
		next_checkpoint += 1
		message("Checkpoint %d/%d" % [next_checkpoint,gates.size()],1)
		return
	laps.append(elapsed-lap_start)
	lap_start = elapsed
	next_checkpoint = 0
	if laps.size() == TOTAL_LAPS:
		finish()
	else:
		var title = "Letzte Runde!" if laps.size() == TOTAL_LAPS-1 else "Runde %d" % (laps.size()+1)
		message("%s   %s" % [title,ui.time_text(laps.back())],1.8)

func finish():
	state = "finished"
	var fastest = laps.min()
	var new_record = record("best_race") <= 0 or elapsed < record("best_race")
	if new_record: save_data.set_value(car.spec.id,"best_race",elapsed)
	if record("best_lap") <= 0 or fastest < record("best_lap"):
		save_data.set_value(car.spec.id,"best_lap",fastest)
	message("",0)
	persist()
	var rows = PackedStringArray()
	for i in laps.size():
		rows.append("Runde %d     %s%s" % [i+1,ui.time_text(laps[i]),"   ★" if laps[i] == fastest else ""])
	rows.append("\nRekord Rennen   "+ui.record_text(record("best_race")))
	rows.append("Rekord Runde     "+ui.record_text(record("best_lap")))
	if new_record: rows.append("Neuer Streckenrekord!")
	ui.set_hud(false)
	ui.menu("ZIEL!","Gesamtzeit   "+ui.time_text(elapsed),[["drive","Neues Rennen"],["main","Hauptmenü"]],"\n".join(rows))

func pose(dt):
	model.position = Vector3(car.x,car.z,car.y)
	model.rotation = Vector3(car.ground_roll,-car.heading,car.ground_pitch)
	body.rotation = Vector3(car.body_roll*1.6,0,car.body_pitch*1.6)
	for i in 4:
		if i < 2: pivots[i].rotation.y = -car.steer_angle
		wheels[i].rotation.z -= car.wheel_omega[i]*dt
	if steering: steering.rotation.x = car.steer_angle*car.spec.steeringRatio

func _process(dt):
	$Sound.synthesize(car,state in ["countdown","racing","finished"],dt)
	if state == "paused" or (state == "settings" and settings_parent == "paused"): return
	var k = car.spec.cameraScale
	var center = model.position
	if state in ["menu","garage","settings"]:
		var in_garage = state == "garage"
		if in_garage:
			orbit_idle += dt
			if orbit_idle >= 3 and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT): orbit += 0.15*dt
		else: orbit += 0.25*dt
		var pitch_angle = orbit_pitch if in_garage else 0.27
		var distance = (92 if in_garage else 135)*k
		var target = center+Vector3.UP*(9 if in_garage else 12)*k
		camera.position = target+Vector3(cos(orbit)*cos(pitch_angle),sin(pitch_angle),sin(orbit)*cos(pitch_angle))*distance
		camera.position.y = maxf(camera.position.y,course.height_at(camera.position.x,camera.position.z)+3)
		camera.look_at(target)
		camera.fov = 45 if in_garage else 62
		snap = true
		return
	var back = Input.is_key_pressed(KEY_V)
	if back != looking_back:
		snap = true
		looking_back = back
	var ratio = clampf(car.speed/car.spec.maxSpeed,0,1)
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
			camera.position.y += (rough*ratio+landing_shake)*(sin(37*shake_time)+0.5*sin(61*shake_time))
		camera.look_at(body.to_global(look),body.global_basis.y.normalized())
	else:
		var angle = car.heading
		if car.speed > 60 and car.forward_speed > 0: angle = lerp_angle(angle,atan2(car.vy,car.vx),0.35)
		cam_heading = angle if snap else lerp_angle(cam_heading,angle,1-exp(-4*dt))
		var front = Vector3(cos(cam_heading),0,sin(cam_heading))*(-1 if back else 1)
		var wide = camera_mode == 1
		var pos = center-front*(165 if wide else 95)*k+Vector3.UP*(100 if wide else 40)*k
		var look = center+front*(60 if wide else 45)*k+Vector3.UP*(10 if wide else 14)*k
		camera.position = pos if snap else camera.position.lerp(pos,1-exp(-10*dt))
		cam_target = look if snap else cam_target.lerp(look,1-exp(-12*dt))
		camera.position.y = maxf(camera.position.y,course.height_at(camera.position.x,camera.position.z)+10)
		camera.position.y += landing_shake*sin(shake_time*47)
		camera.look_at(cam_target)
	snap = false
