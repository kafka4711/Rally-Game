extends Node3D
## Geisterauto: Die schnellste Runde je Auto wird aufgezeichnet, gespeichert und
## in jeder Runde als durchsichtiges Auto mitgefahren.

const Lap = preload("res://scripts/ghost_lap.gd")
const VERSION = 1
const SAMPLE_INTERVAL = 0.05   # Sekunden zwischen zwei Aufzeichnungspunkten
const MAX_LAP_TIME = 600.0     # längere Runden werden nicht aufgezeichnet
const OPACITY = 0.38
const FADE_NEAR = 45.0         # so nah am eigenen Auto ist der Geist fast unsichtbar …
const FADE_FAR = 140.0         # … ab hier voll sichtbar
const MIN_OPACITY = 0.06

var enabled = true
var best          # schnellste Runde (Lap) oder null
var recording     # laufende Runde (Lap) oder null
var next_sample = 0.0
var state = {"x":0.0,"y":0.0,"z":0.0,"heading":0.0,"ground_pitch":0.0,"ground_roll":0.0,
	"steer_angle":0.0,"body_roll":0.0,"body_pitch":0.0,"speed":0.0}
var model: Node3D
var body: Node3D
var wheels = []
var pivots = []
var steering: Node3D
var materials = []
var spec: Dictionary
var signature: String
var file_prefix: String
var time_limit = MAX_LAP_TIME

## save_path: Spielstand (user://rallye.cfg); der Geist liegt daneben, je Auto eine Datei.
func setup(course, save_path, weather_key = ""):
	file_prefix = save_path.get_basename()+"_ghost_"
	if course.record_id!="circuit": file_prefix += course.record_id+"_"
	if weather_key!="": file_prefix += weather_key+"_"
	time_limit = 3600.0 if course.record_id!="circuit" else MAX_LAP_TIME
	var sum = 0.0
	for p in course.points: sum += p.x*3+p.y*7
	signature = "%d:%d" % [course.points.size(),roundi(sum)]

func file_path(id):
	return file_prefix+id+".dat"

## Anderes Auto: dessen Geist laden und das Modell als durchsichtige Kopie anlegen.
func set_car(car_spec, scene):
	spec = car_spec
	best = load_lap(spec.id)
	if model:
		remove_child(model)
		model.queue_free()
	model = scene.instantiate()
	add_child(model)
	body = model.find_child("Body")
	steering = model.find_child("Steering")
	wheels.clear()
	pivots.clear()
	for i in 4:
		wheels.append(model.find_child("Wheel%d" % i))
		pivots.append(model.find_child("Pivot%d" % i))
	materials.clear()
	make_transparent(model,{})
	model.visible = false
	start_lap()

## Alle Materialien durch durchsichtige Kopien ersetzen. Die Kopien schreiben in
## den Tiefenpuffer, damit nur die vorderste Fläche durchscheint.
func make_transparent(node, copies):
	if node is MeshInstance3D:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in node.mesh.get_surface_count():
			var original = node.get_active_material(i)
			if original == null: continue
			if not copies.has(original):
				var copy = original.duplicate()
				if copy is BaseMaterial3D:
					copy.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
					copy.set_meta("base_alpha",copy.albedo_color.a)
					materials.append(copy)
				copies[original] = copy
			node.set_surface_override_material(i,copies[original])
	for child in node.get_children(): make_transparent(child,copies)

func load_lap(id):
	if not FileAccess.file_exists(file_path(id)): return null
	var file = FileAccess.open(file_path(id),FileAccess.READ)
	if file == null: return null
	var saved = file.get_var()
	if not saved is Dictionary or saved.get("v") != VERSION or saved.get("track") != signature: return null
	if not saved.get("data") is PackedInt32Array: return null
	var lap = Lap.new()
	lap.time = saved.time
	lap.data = saved.data
	return lap

func save_lap(lap):
	var file = FileAccess.open(file_path(spec.id),FileAccess.WRITE)
	if file == null: return   # Speichern nicht möglich: Der Geist gilt bis zum Beenden
	file.store_var({"v":VERSION,"track":signature,"time":lap.time,"data":lap.data})

func set_enabled(on):
	enabled = on
	if not on and model: model.visible = false

## Neue Runde: Aufzeichnung von vorn (Start, Neustart und nach jeder Runde).
func start_lap():
	recording = Lap.new()
	next_sample = 0.0

## Laufende Runde aufzeichnen; t = Sekunden seit Rundenbeginn.
func record(t, car):
	if recording == null or t < next_sample: return
	if t > time_limit:
		recording = null
		return
	recording.add(t,car)
	next_sample = t+SAMPLE_INTERVAL

## Runde beendet: War sie schneller als der Geist, wird sie zum neuen Geist.
func finish_lap(lap_time, car):
	var lap = recording
	if lap != null and lap.count() > 1 and (best == null or lap_time < best.time):
		lap.add(lap_time,car)   # letzter Punkt genau auf der Ziellinie
		lap.time = lap_time
		best = lap
		save_lap(lap)
	start_lap()

## Geist zur Rundenzeit t zeigen; shown = im Rennen.
func show_at(t, shown, car, dt):
	var on = shown and enabled and best != null and best.sample(t,state)
	model.visible = on
	if not on: return
	model.position = Vector3(state.x,state.z,state.y)
	model.rotation = Vector3(state.ground_roll,-state.heading,state.ground_pitch)
	body.rotation = Vector3(state.body_roll*1.6,0,state.body_pitch*1.6)
	var omega = state.speed/(spec.tireRadius*car.SCALE)
	for i in 4:
		if i < 2: pivots[i].rotation.y = -state.steer_angle
		wheels[i].rotation.z -= omega*dt
	if steering: steering.rotation.x = state.steer_angle*spec.steeringRatio
	# In der Nähe des eigenen Autos ausblenden, damit der Geist nicht die Sicht verdeckt
	var distance = Vector2(state.x-car.x,state.y-car.y).length()
	var fade = clampf((distance-FADE_NEAR)/(FADE_FAR-FADE_NEAR),0,1)
	var opacity = maxf(OPACITY*fade,MIN_OPACITY)
	for m in materials: m.albedo_color.a = m.get_meta("base_alpha")*opacity
