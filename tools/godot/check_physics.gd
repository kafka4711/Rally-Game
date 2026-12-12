extends SceneTree
## Vergleichsfahrten mit definierten Anfangsbedingungen und SI-Messgrößen.
const Car = preload("res://scripts/car.gd")
const Course = preload("res://scripts/course.gd")
const DT = 1.0/60
const COAST = {"gas":0.0,"brake":0.0,"steer":0.0,"handbrake":false}
var failed = false

class Road:
	var left = Course.DATA.data.surfaces.asphalt
	var right = Course.DATA.data.surfaces.asphalt
	var bump = 0.0
	var length = 6.0
	var both = false

	func surface_at_wheel(pos):
		return left if pos.y < 0 else right

	func ground_at(x,y):
		var distance = x/Car.SCALE
		if distance <= 0 or distance >= length or (not both and y >= 0): return Vector3.ZERO
		var phase = PI*distance/length
		return Vector3(bump*PI/length*sin(2*phase),Car.SCALE*bump*pow(sin(phase),2),0)

func check(ok, label):
	print(("OK  " if ok else "FEHLER  ")+label)
	if not ok: failed = true

func rolling(spec,road,speed):
	var car = Car.new(spec)
	car.reset(Vector2.LEFT*5*Car.SCALE,0)
	car.sample_road(road,0.0)
	car.manual = true
	car.gear = 4
	car.vx = speed*Car.SCALE
	car.wheel_omega.fill(speed/spec.tireRadius)
	return car

func brake_run(spec, road, pedal):
	var car = rolling(spec,road,100.0/3.6)
	var start = car.x
	var inputs = COAST.duplicate()
	inputs.brake = pedal
	var yaw = 0.0
	var front_load = 0.0
	for tick in 600:
		car.drive_on(road,DT,inputs)
		if tick == 12:
			yaw = car.yaw_rate
			front_load = car.wheel_load[0]+car.wheel_load[1]
		if car.speed < 0.01:
			return [(car.x-start)/Car.SCALE,yaw,front_load]
	return [INF,yaw,front_load]

func acceleration(spec, surface, pedal):
	var car = Car.new(spec)
	var inputs = COAST.duplicate()
	inputs.gas = pedal
	for tick in 1800:
		car.update(DT,inputs,surface,Vector2.ZERO)
		if car.speed/Car.SCALE >= 100.0/3.6: return (tick+1)*DT
	return INF

func examine(spec):
	var road = Road.new()
	var car = rolling(spec,road,0)
	for i in 120: car.drive_on(road,DT,COAST)
	var front_weight = spec.mass*Car.G*spec.cgToRear/spec.wheelbase
	check(absf(car.support-spec.mass*Car.G) < 1 and absf(2*car.wheel_load[0]-front_weight) < 1
		and absf(car.z)+absf(car.vz) < 0.001,spec.name+" · statische Achslasten und ruhender Aufbau")
	var dry = brake_run(spec,road,1.0)
	var light = brake_run(spec,road,0.2)
	var asphalt_time = acceleration(spec,road.left,1.0)
	var half_time = acceleration(spec,road.left,0.5)
	var gravel = Course.DATA.data.surfaces.road
	road.left = gravel
	road.right = gravel
	var loose = brake_run(spec,road,1.0)
	var gravel_time = acceleration(spec,gravel,1.0)
	print("  0–100 Asphalt/Schotter %.2f / %.2f s · Bremsweg ab 100 km/h %.1f / %.1f m" % [asphalt_time,gravel_time,dry[0],loose[0]])
	check(is_finite(half_time) and half_time > asphalt_time and gravel_time > asphalt_time,"Pedaldruck und Belag beeinflussen die Beschleunigung")
	check(dry[0] > 30 and dry[0] < loose[0] and loose[0] < 85 and light[0] > dry[0] and dry[2] > front_weight,"Bremsweg, Bremsbalance und Lasttransfer zur Vorderachse")
	var asphalt = Course.DATA.data.surfaces.asphalt
	var grass = Course.DATA.data.surfaces.grass
	road.left = asphalt
	road.right = grass
	var left = brake_run(spec,road,1.0)
	road.left = grass
	road.right = asphalt
	var right = brake_run(spec,road,1.0)
	print("  Giergeschwindigkeit links/rechts ",left[1]," / ",right[1])
	check(left[1] < -0.02 and right[1] > 0.02 and absf(left[1]+right[1]) < 0.005,"Bremsen auf Asphalt/Wiese dreht den Wagen zur griffigen Seite, gespiegelt gleich stark")
	road.left = asphalt
	road.right = asphalt
	road.bump = 0.08
	car = rolling(spec,road,12)
	var max_roll = 0.0
	var max_difference = 0.0
	for i in 180:
		car.drive_on(road,DT,COAST)
		max_roll = maxf(max_roll,car.body_roll)
		max_difference = maxf(max_difference,car.wheel_load[0]-car.wheel_load[1])
	print("  Bodenwelle ΔF ",max_difference," Wankwinkel Spitze/Ende ",max_roll," / ",car.body_roll," vz ",car.vz)
	check(max_difference > 400 and max_roll > 0.01 and absf(car.body_roll) < 0.003 and absf(car.vz/Car.SCALE) < 0.02,"Einseitige 8-cm-Welle belastet das linke Rad, rollt den Aufbau und klingt ab")
	# Kurzer Lenkeinschlag auf ebener Fahrbahn bei 150 km/h.
	road.bump = 0
	car = rolling(spec,road,150.0/3.6)
	var steer = COAST.duplicate()
	var peak_yaw = 0.0
	for tick in 180:
		steer.steer = 0.45 if tick < 12 else 0.0
		car.drive_on(road,DT,steer)
		peak_yaw = maxf(peak_yaw,absf(car.yaw_rate))
	check(peak_yaw > 0.05 and absf(car.yaw_rate) < 0.02 and absf(car.heading) < PI/2,"Lenkimpuls bei 150 km/h klingt ohne Dreher ab")
	car = Car.new(spec)
	var full = COAST.duplicate()
	full.gas = 1.0
	for tick in 7200: car.update(DT,full,asphalt,Vector2.ZERO)
	var top_speed = car.speed/Car.SCALE
	var gearing_limit = spec.maxRpm/Car.RPM*spec.tireRadius/car.gear_ratio(spec.gears.size())
	check(car.gear == spec.gears.size() and top_speed > 0.75*gearing_limit and top_speed < 1.03*gearing_limit,
		"Höchstgeschwindigkeit %.1f km/h im Bereich der verfügbaren Übersetzung" % (top_speed*3.6))
	road.both = true
	road.bump = 1.2
	road.length = 20
	car = rolling(spec,road,24)
	var flew = false
	var landed = false
	for i in 180:
		car.drive_on(road,DT,COAST)
		if car.airborne and car.wheel_load.count(0.0) == 4: flew = true
		if flew and car.landing_speed > 0.5: landed = true
	check(flew and landed and not car.airborne and absf(car.vz/Car.SCALE) < 0.05,"Über der Kuppe verlieren alle vier Reifen ihre Last, bei der Landung federt der Wagen ein")

## Vollbremsung und Handbremse aus 100 km/h: Drehzahl nach 0,5 s mit und ohne Auskuppeln.
func held_revs(spec, declutch, inputs):
	var car = rolling(spec,Road.new(),100.0/3.6)
	car.manual = false
	car.gear = 3
	car.brake_declutch = declutch
	for tick in 30: car.drive_on(Road.new(),DT,inputs)
	return car

func check_declutch(spec):
	var brake = COAST.duplicate()
	brake.brake = 1.0
	var hand = COAST.duplicate()
	hand.handbrake = true
	var both = brake.duplicate()
	both.gas = 1.0
	var open = held_revs(spec,true,brake)
	var held = held_revs(spec,false,brake)
	var held_hand = held_revs(spec,false,hand)
	var revving = held_revs(spec,false,both)
	var rolling_rpm = held.rpm_at(held.forward_speed/Car.SCALE,held.gear)
	print("  Drehzahl beim Bremsen auskuppeln/halten/Handbremse/mit Gas %d / %d / %d / %d" % [open.rpm,held.rpm,held_hand.rpm,revving.rpm])
	check(open.rpm < 0.5*held.rpm and absf(held.rpm-rolling_rpm) < 0.15*rolling_rpm and held_hand.rpm > 2*spec.idleRpm
		and revving.rpm > 0.9*held.rpm and absf(held.forward_speed-open.forward_speed) < 0.5*Car.SCALE,
		spec.name+" · ohne Auskuppeln bleibt die Drehzahl beim Bremsen, mit Gas dreht der Motor hoch")

func _initialize():
	for spec in Car.VEHICLES.data.values():
		examine(spec)
		check_declutch(spec)
	quit(1 if failed else 0)
