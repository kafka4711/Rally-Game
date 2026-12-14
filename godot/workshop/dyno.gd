extends RefCounted
## Trägheitsprüfstand mit starr gekoppelten Rollen und schlupffreiem Reifenkontakt.
const Car = preload("res://scripts/car.gd")
const RADIUS = 0.15
const INERTIA = 29.0  # kg·m², alle Rollen und das Schwungrad gemeinsam
const H = 1.0/Car.STEP_RATE
const SAMPLE_RPM = 40
var motor
var running = false
var wheel_speed = 0.0
var drum_speed = 0.0
var power = 0.0
var torque = 0.0
var peak_power = Vector2.ZERO   # Motordrehzahl und Rollenleistung
var peak_torque = Vector2.ZERO
var samples = PackedVector3Array()  # Motordrehzahl, kW, Nm
var elapsed = 0.0
var remainder = 0.0

func start(spec):
	motor = Car.new(spec)
	motor.gear = mini(4,spec.gears.size())
	motor.manual = true
	motor.throttle = 1.0
	motor.boost = 1.0
	motor.rpm = spec.idleRpm+500
	wheel_speed = motor.rpm/(motor.gear_ratio(motor.gear)*Car.RPM)
	drum_speed = wheel_speed*spec.tireRadius/RADIUS
	samples.clear()
	peak_power = Vector2.ZERO
	peak_torque = Vector2.ZERO
	elapsed = 0
	remainder = 0
	power = 0
	torque = 0
	running = true

func advance(dt):
	if not running: return
	remainder += dt
	while remainder >= H and running:
		remainder -= H
		step()

func step():
	var contact_ratio = motor.spec.tireRadius/RADIUS
	motor.wheel_omega.fill(wheel_speed)
	motor.drivetrain(H)
	var wheel_moment = 0.0
	var effective_inertia = INERTIA*contact_ratio*contact_ratio
	for i in 4:
		wheel_moment += motor.wheel_torque[i]
		effective_inertia += motor.inertia[i]
	var alpha = wheel_moment/effective_inertia
	torque = INERTIA*alpha*contact_ratio
	drum_speed = wheel_speed*contact_ratio
	power = torque*drum_speed/1000
	if power > peak_power.y: peak_power = Vector2(motor.rpm,power)
	if torque > peak_torque.y: peak_torque = Vector2(motor.rpm,torque)
	var next_speed = wheel_speed+H*alpha
	running = next_speed*motor.gear_ratio(motor.gear)*Car.RPM < motor.spec.maxRpm and alpha > 0
	if samples.is_empty() or motor.rpm >= samples[-1].x+SAMPLE_RPM or not running:
		samples.append(Vector3(motor.rpm,power,torque))
	wheel_speed = next_speed
	elapsed += H
