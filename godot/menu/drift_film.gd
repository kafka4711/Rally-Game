extends Node3D
## Die Filmkamera folgt einem eigenständigen Fahrzeug mit lokal verlangsamter Zeit.
const Car = preload("res://scripts/car.gd")
const S = Car.SCALE
@onready var trail = $Reifeneffekte
const Driver = preload("res://menu/drift_driver.gd")
const OPENING_SECONDS = 5.12
const SLOW_MOTION = 0.29
const BURSTS = 12
const STEP = 0.065
@onready var road = $Schieferkehre
@onready var rig = $Wagen
var water
var twilight
var lights
var crowd
var bodywork
var hero: Node3D
var paint_index = -1
@onready var lens = $Filmkamera
var steering: Node3D
var wheels = []
var pivots = []
var stones = MultiMesh.new()
var births = PackedFloat64Array()
var strengths = PackedFloat32Array()
var sources = PackedVector3Array()
var velocities = PackedVector3Array()
var variation = PackedColorArray()
var clock = 0.0
var driver
var remaining = 0.0
var simulation_time = 0.0
var last_emission = -1
var previous_pose: Transform3D
var current_pose: Transform3D
# Kameraversatz relativ zum Wagen. Die Feder läuft im festen Takt der Filmaufnahme.
var camera_arm = Vector3.ZERO
var previous_arm = Vector3.ZERO
var arm_velocity = Vector3.ZERO
const ARM_FREQUENCY = 5.2
var wheel_angles = PackedFloat64Array([0,0,0,0])

func build(original, daylight):
	preload("res://rendering/contact_shadows.gd").attach($Abendsonne,lens)
	lens.environment = daylight.duplicate()
	lens.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	lens.environment.tonemap_white = 4.5
	lens.environment.ambient_light_color = Color("#dce4ef")
	trail.set_sun($Abendsonne)
	twilight = preload("res://rendering/twilight.gd").new(lens.environment,$Abendsonne,trail,true)
	trail.bind_ground(original)
	road.build(original)
	crowd = road.place_spectators()
	births.resize(BURSTS)
	births.fill(-1.0)
	strengths.resize(4*BURSTS)
	sources.resize(4*BURSTS)
	velocities.resize(4*BURSTS)
	var rng = RandomNumberGenerator.new()
	rng.seed = 1907
	for i in 4*BURSTS: variation.append(Color(rng.randf(),rng.randf(),rng.randf()))
	var pebble = SphereMesh.new()
	pebble.radial_segments = 5
	pebble.rings = 2
	var shale = StandardMaterial3D.new()
	shale.albedo_color = Color("#594835")
	shale.roughness = 1.0
	pebble.material = shale
	stones.transform_format = MultiMesh.TRANSFORM_3D
	stones.mesh = pebble
	stones.instance_count = 4*BURSTS
	$Splitt.multimesh = stones

func set_precipitation(film_water):
	water = film_water
	trail.set_precipitation(water)
	$Splitt.visible = not water
	crowd.set_rain(water!=null and not water.snow)
	preload("res://weather/water_film.gd").dress(road,water)

func select_vehicle(scene: PackedScene, spec: Dictionary, surfaces: Dictionary):
	if driver and driver.car.spec == spec and driver.car.water == water: return
	if hero: hero.free()
	hero = scene.instantiate()
	rig.add_child(hero)
	bodywork = preload("res://damage/bodywork.gd").new(hero.find_child("Body"),S) if water and not water.snow else null
	lights = preload("res://rendering/vehicle_lights.gd").new(hero,spec.id,true)
	steering = hero.find_child("Steering")
	wheels.clear()
	pivots.clear()
	for i in 4:
		wheels.append(hero.find_child("Wheel%d" % i))
		pivots.append(hero.find_child("Pivot%d" % i))
	if bodywork: bodywork.bind_wheels(wheels)
	driver = Driver.new(road,spec,surfaces)
	driver.car.water = water
	trail.wake.ground_at = driver.ground_at
	paint_index = -1
	wheel_angles.fill(0.0)
	arm_velocity = Vector3.ZERO
	trail.clear()
	crowd.reset()
	simulation_time = 0.0
	remaining = 0.0
	last_emission = -1
	# Die Anfahrt vor dem ersten Bild mit denselben Eingaben und Reifenkräften durchfahren.
	var steps = roundi((9.0 if water else OPENING_SECONDS)/Driver.STEP)
	var opening_distance = 43.0 if spec.id=="compact" else 57.0
	for i in steps:
		simulate_step()
		# Auch die Zuschauer reagieren schon vor dem ersten sichtbaren Bild.
		var ready = water and driver.progress>=opening_distance
		if i%4==3 or i==steps-1 or ready: crowd.update((i%4+1)*Driver.STEP,driver.car)
		if ready: break
	advance(0.0)

func simulate_step():
	previous_pose = current_pose
	driver.drive()
	var car = driver.car
	var basis = Basis.from_euler(Vector3(car.body_roll,-car.heading,car.body_pitch))
	current_pose = Transform3D(basis,Vector3(car.x,car.z,car.y))
	step_camera(driver.progress)
	for i in 4:
		wheel_angles[i] = fposmod(wheel_angles[i]-car.wheel_omega[i]*Driver.STEP,TAU)
	trail.update(Driver.STEP,car)
	simulation_time += Driver.STEP
	var tick = floori(simulation_time/STEP)
	if not water and tick > last_emission:
		last_emission = tick
		emit_gravel(tick % BURSTS)

func advance(dt):
	var interval = minf(dt,0.25)*SLOW_MOTION
	remaining += interval
	while remaining >= Driver.STEP:
		simulate_step()
		remaining -= Driver.STEP
	var blend = remaining/Driver.STEP
	clock = simulation_time-Driver.STEP+remaining
	rig.transform = previous_pose.interpolate_with(current_pose,blend)
	var car = driver.car
	# Der Kontaktschatten folgt der Straße, auch wenn die Karosserie im Drift wankt.
	var ground = driver.ground_at(rig.position.x,rig.position.z)
	var up = Vector3(-ground.x,1,-ground.z).normalized()
	var side = rig.basis.x.cross(up).normalized()
	$Wagen/Bodenkontakt.global_transform = global_transform*Transform3D(Basis(up.cross(side)*car.spec.length/44.0,up,side*car.spec.width/20.0),
		Vector3(rig.position.x,ground.y+.35,rig.position.z))
	for i in 4:
		wheels[i].rotation.z = wheel_angles[i]+car.wheel_omega[i]*(Driver.STEP-remaining)
		pivots[i].position.y = car.spec.wheelRadius+car.travel[i]*S
		pivots[i].rotation.y = -car.steer_wheel[i]
	if steering: steering.rotation.x = car.steer_angle*car.spec.steeringRatio
	crowd.update(interval,car)
	lights.brake(car.brake_level > 0.05)
	trail.update_clock(clock)
	if bodywork: bodywork.soil(trail.sediment)
	if not water: update_chips()
	# Wagen und Kamerakran werden auf denselben Aufnahmezeitpunkt interpoliert.
	var eye = rig.position+previous_arm.lerp(camera_arm,blend)
	eye.y = maxf(eye.y,road.elevation(eye.x/S,eye.z/S)*S+1.4*S)
	var target = rig.position+Vector3.UP*(0.48*S)
	var right = (target-eye).cross(Vector3.UP).normalized()
	var aspect = get_viewport().get_visible_rect().size.aspect()
	# Den Wagen oberhalb der Menüleiste halten und vor den Scheinwerfern Platz lassen.
	var offset = 0.18 if lights.enabled else 0.08
	target -= right*eye.distance_to(target)*tan(deg_to_rad(lens.fov)*0.5)*aspect*offset
	lens.position = eye
	lens.basis = Basis.looking_at(target-eye)

## Eine Sehne über die Kehre glättet die lokale Tangente. Die kritisch gedämpfte
## Feder führt den Kran auch dann stetig herum, wenn der Fahrer gegenlenkt.
func step_camera(s: float):
	var ahead = (road.center(s+4.4)-road.center(s-7.6)).normalized()
	var side = ahead.cross(Vector3.UP)
	var sweep = cos(TAU*s/road.length)
	var reveal = pow(0.5+0.5*cos(TAU*(s/road.length-0.65)),3.0)
	# Etwas weiter voraus filmen, damit die Zuschauer vor dem Wagen zu sehen sind.
	var goal = (ahead*(11.2-2.0*sweep+4.0*reveal)-side*(6.5+1.4*sweep+2.6*reveal)
		+Vector3.UP*(2.8+1.05*sweep+6.6*reveal))*S
	if simulation_time == 0.0: camera_arm = goal
	previous_arm = camera_arm
	var offset = camera_arm-goal
	var c = arm_velocity+offset*ARM_FREQUENCY
	var decay = exp(-ARM_FREQUENCY*Driver.STEP)
	camera_arm = goal+(offset+c*Driver.STEP)*decay
	arm_velocity = (arm_velocity-c*(ARM_FREQUENCY*Driver.STEP))*decay

func emit_gravel(slot):
	var car = driver.car
	births[slot] = simulation_time
	for wheel in 4:
		var i = slot*4+wheel
		var noise = variation[i]
		var side = signf(car.wheel_y[wheel])
		sources[i] = current_pose*(Vector3(car.wheel_x[wheel],0.07,car.wheel_y[wheel])*S)
		strengths[i] = smoothstep(0.7,6.0,car.wheel_slide_speed[wheel]) if car.wheel_load[wheel]>0 and car.wheel_surface[wheel].dust != null else 0.0
		velocities[i] = (current_pose.basis.z*(side*(0.85+noise.r)+car.lateral_speed/S*0.32)
			-current_pose.basis.x*(1.9+noise.g)+Vector3.UP*(1.6+noise.b*1.8))*S

func update_chips():
	for slot in BURSTS:
		var age = maxf(0,clock-births[slot])
		for wheel in 4:
			var i = slot*4+wheel
			var noise = variation[i]
			var chip = sources[i]+velocities[i]*age-Vector3.UP*4.905*S*age*age
			var radius = (0.035+0.045*noise.b)*S*strengths[i]
			var spin = Basis(Vector3(0.6,0.8,0),age*(8.0+noise.r*6.0))
			stones.set_instance_transform(i,Transform3D(spin.scaled_local(Vector3(1.0,0.6,0.8)*radius),chip))
