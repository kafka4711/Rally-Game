extends RefCounted
## Der Menüfahrer bedient dieselben Pedale und dieselbe Lenkung wie ein Spieler.
const Car = preload("res://scripts/car.gd")
const STEP = 1.0 / 60.0
const S = Car.SCALE
const SPEED_LIMIT = 18.0
const CORNER_ACCELERATION = 5.8
const BRAKING_DECELERATION = 2.6
const BRAKING_PREVIEW = [0.0,6.0,13.0,21.0]
var road
var surfaces: Dictionary
var car
var progress = 0.0
var slip_angle = 0.0
var inputs = {"steer":0.0,"gas":0.0,"brake":0.0,"handbrake":false}
var handbrake_left = 0.0
var entry_armed = true

func _init(track, spec, ground):
	road = track
	surfaces = ground
	car = Car.new(spec.duplicate(true))
	var start = road.center(0)
	var direction = road.direction(0)
	car.reset(Vector2(start.x,start.z)*S,atan2(direction.z,direction.x))

	car.sample_road(self,0.0)

func ground_at(x,y):
	x /= S
	y /= S
	return Vector3(road.elevation(x+0.5,y)-road.elevation(x-0.5,y),
		road.elevation(x,y)*S,road.elevation(x,y+0.5)-road.elevation(x,y-0.5))

func surface_at_wheel(pos):
	var p = Vector3(pos.x/S,0,pos.y/S)
	var center = road.route.get_closest_point(p)
	var distance = Vector2(p.x-center.x,p.z-center.z).length()
	if distance < road.ROAD_EDGE: return surfaces.road
	return surfaces.verge if distance < road.VERGE_EDGE else surfaces.grass

func curvature(distance):
	var before = road.direction(distance-3)
	var after = road.direction(distance+3)
	return atan2(before.x*after.z-before.z*after.x,before.dot(after))/6.0

func drive():
	var position = Vector2(car.x,car.y)/S
	var speed = car.speed/S
	var lookahead = clampf(3.0+speed*0.44,4.0,12.0)
	var target = road.center(progress+lookahead)
	var aim = Vector2(target.x,target.z)-position
	var angle = wrapf(aim.angle()-car.heading,-PI,PI)
	var bend = curvature(progress+lookahead*0.55)
	# Beim Einlenken die Hinterachse kurz entlasten. Nach dem Lösen fängt die Lenkung das Heck ab.
	if absf(bend) < 0.039: entry_armed = true
	if entry_armed and absf(bend) > 0.052 and speed > 8.5:
		handbrake_left = .25 if car.snowy else (.4 if car.water else .6)
		entry_armed = false
	inputs.handbrake = handbrake_left > 0
	handbrake_left = maxf(0,handbrake_left-STEP)
	inputs.steer = clampf(angle*3.3 + bend*1.8 + slip_angle*0.50 - car.yaw_rate*0.12,-1,1)
	# Wenn der Wagen nach außen schiebt, früher vom Gas gehen und zur Linie zurückfinden.
	var center = road.center(progress)
	var off_line = position.distance_to(Vector2(center.x,center.z))
	var demand = corner_speed()-speed-maxf(0.0,off_line-0.65)*1.5
	inputs.brake = clampf((-demand-0.18)*0.45,0,1)
	inputs.gas = 0.0 if inputs.handbrake or inputs.brake > 0 else clampf(0.14+demand*0.48,0,1)
	car.drive_on(self,STEP,inputs)
	progress = road.route.get_closest_offset(Vector3(car.x,0,car.y)/S)
	slip_angle = atan2(car.lateral_speed,maxf(car.forward_speed,0.1))

func corner_speed():
	# Aus Kurvenradius und Bremsweg das zulässige Anfahrtempo in m/s bestimmen.
	var grip = .47 if car.snowy else (.68 if car.water else 1.0)
	var target_speed = SPEED_LIMIT*sqrt(grip)
	for offset in BRAKING_PREVIEW:
		var radius_inv = maxf(absf(curvature(progress+offset)),0.01)
		target_speed = minf(target_speed,sqrt(grip*(CORNER_ACCELERATION/radius_inv + 2.0*BRAKING_DECELERATION*offset)))
	return target_speed
