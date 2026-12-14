extends RefCounted
## Die Simulation liefert feste Zeitschritte. Modell und Kamera zeigen denselben Zwischenstand.
class Sample:
	var position: Vector3
	var orientation: Vector3
	var suspension: Vector4
	var steer: Vector4
	var camber: Vector4
	var handwheel: float
	var chase_heading: float
	var speed_ratio: float
	var landing: float

	func read(car, impact):
		position = Vector3(car.x,car.z,car.y)
		orientation = Vector3(car.body_roll,-car.heading,car.body_pitch)
		for i in 4:
			suspension[i] = car.spec.wheelRadius+car.travel[i]*car.SCALE
			steer[i] = -car.steer_wheel[i]
			camber[i] = car.damage.wheel_wear[i]*0.15*(-1 if i%2 else 1)
		handwheel = car.steer_angle*car.spec.steeringRatio
		chase_heading = car.heading
		if car.speed > 60 and car.forward_speed > 0:
			chase_heading = lerp_angle(car.heading,atan2(car.vy,car.vx),0.35)
		speed_ratio = clampf(car.speed/car.spec.maxSpeed,0,1)
		landing = impact

var previous = Sample.new()
var current = Sample.new()
var wheel_phase = Vector4.ZERO
var wheel_step = Vector4.ZERO
var tick_seconds = 0.0
var fraction = 1.0
var chase_heading = 0.0
var speed_ratio = 0.0
var landing = 0.0

func capture(game, dt):
	var reusable = previous
	previous = current
	current = reusable
	current.read(game.car,game.landing_shake)
	tick_seconds = dt
	fraction = 0.0
	for i in 4:
		wheel_step[i] = -game.car.wheel_omega[i]*dt
		wheel_phase[i] = wrapf(wheel_phase[i]+wheel_step[i],-PI,PI)
	if dt == 0:
		# Bei Start und Checkpoint-Reset gibt es keinen Weg vom alten zum neuen Standort.
		previous.read(game.car,game.landing_shake)
		for i in 4: wheel_phase[i] = game.wheels[i].rotation.z
		draw(game,1.0)

func draw(game, blend):
	# Nach einer Pause darf der Bruchteil innerhalb desselben Physikschritts nicht zurücklaufen.
	fraction = maxf(fraction,clampf(blend,0.0,1.0))
	game.model.position = previous.position.lerp(current.position,fraction)
	var orientation = previous.orientation.lerp(current.orientation,fraction)
	orientation.y = lerp_angle(previous.orientation.y,current.orientation.y,fraction)
	game.model.rotation = orientation
	var suspension = previous.suspension.lerp(current.suspension,fraction)
	var steer = previous.steer.lerp(current.steer,fraction)
	var camber = previous.camber.lerp(current.camber,fraction)
	for i in 4:
		game.pivots[i].position.y = suspension[i]
		game.pivots[i].rotation.y = steer[i]
		game.pivots[i].rotation.x = camber[i]
		# Der vorzeichenbehaftete Drehweg bleibt auch über eine halbe Umdrehung hinaus eindeutig.
		game.wheels[i].rotation.z = wheel_phase[i]-(1.0-fraction)*wheel_step[i]
	if game.steering: game.steering.rotation.x = lerpf(previous.handwheel,current.handwheel,fraction)
	chase_heading = lerp_angle(previous.chase_heading,current.chase_heading,fraction)
	speed_ratio = lerpf(previous.speed_ratio,current.speed_ratio,fraction)
	landing = lerpf(previous.landing,current.landing,fraction)
