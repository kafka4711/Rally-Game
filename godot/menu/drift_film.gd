extends Node3D
## Die Filmkamera folgt einem eigenständigen Fahrzeug mit lokal verlangsamter Zeit.
const Car = preload("res://scripts/car.gd")
const S = Car.SCALE
@export var dust_material: ShaderMaterial
const Driver = preload("res://menu/drift_driver.gd")
const OPENING_SECONDS = 5.12
const SLOW_MOTION = 0.29
const PAIRS = 54
const LIFE = 2.8
const STEP = LIFE / PAIRS
@onready var road = $Schieferkehre
@onready var hero = $GruppeB
@onready var lens = $Filmkamera
@onready var steering = hero.find_child("Steering")
var wheels = []
var pivots = []
var clouds = MultiMesh.new()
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
var previous_progress = 0.0
var wheel_angles = PackedFloat64Array([0,0,0,0])

func build(original, car_spec, surfaces, daylight):
	preload("res://rendering/contact_shadows.gd").attach($Abendsonne,lens)
	lens.environment = daylight.duplicate()
	lens.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	lens.environment.tonemap_white = 4.5
	lens.environment.fog_light_color = Color("#d8c8ae")
	lens.environment.ambient_light_color = Color("#dce4ef")
	road.build(original)
	for i in 4:
		wheels.append(hero.find_child("Wheel%d" % i))
		pivots.append(hero.find_child("Pivot%d" % i))
	driver = Driver.new(road,car_spec,surfaces)
	var quad = QuadMesh.new()
	quad.size = Vector2.ONE
	quad.material = dust_material
	clouds.transform_format = MultiMesh.TRANSFORM_3D
	clouds.use_colors = true
	clouds.use_custom_data = true
	clouds.mesh = quad
	clouds.instance_count = 2*PAIRS
	$Staub.multimesh = clouds
	births.resize(PAIRS)
	births.fill(-LIFE)
	strengths.resize(2*PAIRS)
	sources.resize(2*PAIRS)
	velocities.resize(2*PAIRS)
	var rng = RandomNumberGenerator.new()
	rng.seed = 1907
	for i in 2*PAIRS:
		var noise = Color(rng.randf(),rng.randf(),rng.randf())
		variation.append(noise)
		clouds.set_instance_custom_data(i,noise)
	var pebble = SphereMesh.new()
	pebble.radial_segments = 5
	pebble.rings = 2
	var shale = StandardMaterial3D.new()
	shale.albedo_color = Color("#594835")
	shale.roughness = 1.0
	pebble.material = shale
	stones.transform_format = MultiMesh.TRANSFORM_3D
	stones.mesh = pebble
	stones.instance_count = 32
	$Splitt.multimesh = stones
	# Die Anfahrt vor dem ersten Bild mit denselben Eingaben und Reifenkräften durchfahren.
	for i in roundi(OPENING_SECONDS/Driver.STEP):
		simulate_step()
	advance(0.0)

func simulate_step():
	previous_progress = driver.progress
	previous_pose = current_pose
	driver.drive()
	var car = driver.car
	var basis = Basis.from_euler(Vector3(car.body_roll,-car.heading,car.body_pitch))
	current_pose = Transform3D(basis,Vector3(car.x,car.z,car.y)+Vector3.UP*(0.14*S))
	for i in 4:
		wheel_angles[i] = fposmod(wheel_angles[i]-car.wheel_omega[i]*Driver.STEP,TAU)
	simulation_time += Driver.STEP
	var tick = floori(simulation_time/STEP)
	if tick > last_emission:
		last_emission = tick
		emit_gravel(tick % PAIRS)

func advance(dt):
	remaining += minf(dt,0.25)*SLOW_MOTION
	while remaining >= Driver.STEP:
		simulate_step()
		remaining -= Driver.STEP
	var blend = remaining/Driver.STEP
	clock = simulation_time-Driver.STEP+remaining
	hero.transform = previous_pose.interpolate_with(current_pose,blend)
	var car = driver.car
	for i in 4:
		wheels[i].rotation.z = wheel_angles[i]+car.wheel_omega[i]*(Driver.STEP-remaining)
		pivots[i].position.y = car.spec.wheelRadius+car.travel[i]*S
		pivots[i].rotation.y = -car.steer_wheel[i]
	if steering: steering.rotation.x = car.steer_angle*car.spec.steeringRatio
	update_dust()
	var distance = wrapf(driver.progress-previous_progress,-road.length*0.5,road.length*0.5)
	var s = previous_progress+blend*distance
	# Dreiviertelansicht von außen. Links vom Wagen bleibt Platz für die Menükarte.
	var ahead = road.direction(s-1.6)
	var side = ahead.cross(Vector3.UP)
	var sweep = cos(TAU*s/road.length)
	var reveal = pow(0.5+0.5*cos(TAU*(s/road.length-0.65)),3.0)
	var eye = hero.position+(ahead*(8.4-2.0*sweep+4.0*reveal)-side*(7.2+1.4*sweep+2.6*reveal))*S
	eye.y = maxf(hero.position.y+(2.2+1.05*sweep+6.6*reveal)*S,road.elevation(eye.x/S,eye.z/S)*S+1.4*S)
	var target = hero.position+Vector3.UP*(0.78*S)
	var right = (target-eye).cross(Vector3.UP).normalized()
	var aspect = get_viewport().get_visible_rect().size.aspect()
	target -= right*eye.distance_to(target)*tan(deg_to_rad(lens.fov)*0.5)*aspect*0.34
	lens.position = eye
	lens.basis = Basis.looking_at(target-eye)

func emit_gravel(slot):
	var car = driver.car
	births[slot] = simulation_time
	for tire in 2:
		var i = slot*2+tire
		var side = -1.0 if tire == 0 else 1.0
		var noise = variation[i]
		var wheel = tire+2
		sources[i] = current_pose * (Vector3(car.wheel_x[wheel],0.24,car.wheel_y[wheel])*S)
		var sliding = clampf(absf(car.lateral_speed/S)*0.20 + absf(car.wheel_slip[wheel]),0,1)
		strengths[i] = smoothstep(0,7,car.speed/S)*(0.31+0.69*sliding)
		velocities[i] = (current_pose.basis.z*(side*(0.85+noise.r)+car.lateral_speed/S*0.32)
			-current_pose.basis.x*(1.9+noise.g)+Vector3.UP*(0.78+noise.b*1.75))*S

func update_dust():
	for slot in PAIRS:
		var age = clampf(clock-births[slot],0,LIFE)
		for tire in 2:
			var i = slot*2+tire
			var t = age/LIFE
			var noise = variation[i]
			var p = sources[i]+velocities[i]*(1.0-exp(-age))*1.3+Vector3(0.85,0.53,0.24)*S*age
			var size = (0.68+sqrt(age)*(1.55+noise.r)+age*1.7)*S
			clouds.set_instance_transform(i,Transform3D(Basis.from_scale(Vector3.ONE*size),p))
			clouds.set_instance_color(i,Color(1,1,1,strengths[i]*(1.0-t*t)*smoothstep(0.0,0.045,age)))
			var order = posmod(last_emission-slot,PAIRS)
			if order*2+tire < stones.instance_count:
				var launch = velocities[i]*1.7 + Vector3.UP*(1.5+noise.g)*S
				var chip = sources[i]+launch*age-Vector3.UP*4.905*S*age*age
				var radius = (0.035+0.045*noise.b)*S*strengths[i]
				var spin = Basis(Vector3(0.6,0.8,0),age*(8.0+noise.r*6.0))
				stones.set_instance_transform(order*2+tire,Transform3D(spin.scaled_local(Vector3(1.0,0.6,0.8)*radius),chip))
