extends RefCounted
## Vierradmodell in SI-Einheiten. Lage und Geschwindigkeit nach außen in Streckeneinheiten.

const SCALE = 10.5
const G = 9.81
const RPM = 60.0 / TAU
const STEP_RATE = 240
const MIN_LONG_SPEED = 1.5
const MIN_LAT_SPEED = 2.0
const DIFF_STIFFNESS = 120.0
const BRAKE_RAMP = 6.0
const STOP_SPEED = 0.4

var spec: Dictionary
var x: float
var y: float
var heading: float
var vx: float
var vy: float
var z: float
var vz: float
var airborne: bool
var ground_pitch: float
var ground_roll: float
var yaw_rate: float
var steer_angle: float
var steer_assist = true
var gear = 1
var rpm: float
var boost: float
var throttle: bool
var shift_timer: float
var since_upshift: float
var brake_level: float
var ax: float
var ay: float
var body_pitch: float
var body_roll: float
var pitch_rate: float
var roll_rate: float
var spin_amount: float
var forward_speed: float
var lateral_speed: float
var speed: float:
	get: return sqrt(vx * vx + vy * vy)

var wheel_omega = PackedFloat64Array([0, 0, 0, 0])
var wheel_load = wheel_omega.duplicate()
var wheel_slip = wheel_omega.duplicate()
var wheel_torque = wheel_omega.duplicate()
var inertia = wheel_omega.duplicate()
var steer_wheel = wheel_omega.duplicate()
var share: Array
var wheel_x: Array
var wheel_y: Array
var slip_tan: Array
var nominal_load: float
var tire_b: float
var roll_damping: float
var pitch_damping: float
var tire_fx: float
var tire_fy: float
var kappa: float

func _init(data):
	spec = data
	var s = spec
	var fs = s.frontDriveShare
	share = [fs / 2, fs / 2, (1 - fs) / 2, (1 - fs) / 2]
	wheel_x = [s.cgToFront, s.cgToFront, -s.cgToRear, -s.cgToRear]
	wheel_y = [-s.trackFront / 2, s.trackFront / 2, -s.trackRear / 2, s.trackRear / 2]
	slip_tan = [tan(s.peakSlipAngleFront), tan(s.peakSlipAngleFront), tan(s.peakSlipAngleRear), tan(s.peakSlipAngleRear)]
	nominal_load = s.mass * G / 4
	tire_b = tan(PI / (2 * s.tireC))
	roll_damping = 2 * s.dampingRatio * sqrt((s.rollStiffFront + s.rollStiffRear) * s.rollInertia)
	pitch_damping = 2 * s.dampingRatio * sqrt(s.pitchStiff * s.pitchInertia)
	reset(Vector2.ZERO, 0)

func reset(point, angle):
	x = point.x
	y = point.y
	heading = angle
	vx = 0
	vy = 0
	z = 0
	vz = 0
	airborne = false
	ground_pitch = 0
	ground_roll = 0
	yaw_rate = 0
	steer_angle = 0
	gear = 1
	rpm = spec.idleRpm
	boost = 0
	throttle = false
	shift_timer = 0
	since_upshift = 0
	brake_level = 0
	ax = 0
	ay = 0
	body_pitch = 0
	body_roll = 0
	pitch_rate = 0
	roll_rate = 0
	spin_amount = 0
	forward_speed = 0
	lateral_speed = 0
	wheel_omega.fill(0)
	wheel_load.fill(0)
	wheel_slip.fill(0)

func update(dt, inputs, surface, slope):
	var count = maxi(1, ceili(dt * STEP_RATE))
	spin_amount = 0
	for i in count:
		step(dt / count, inputs, surface, slope)
	forward_speed = vx * cos(heading) + vy * sin(heading)
	lateral_speed = -vx * sin(heading) + vy * cos(heading)

func torque_at(revs):
	var curve = spec.torqueCurve
	if revs <= curve[0][0]: return curve[0][1]
	for i in range(1, curve.size()):
		if revs <= curve[i][0]:
			var t = inverse_lerp(curve[i-1][0], curve[i][0], revs)
			return lerpf(curve[i-1][1], curve[i][1], t)
	return curve.back()[1]

func gear_ratio(g):
	return (-spec.reverseGear if g < 0 else spec.gears[g-1]) * spec.finalDrive

func rpm_at(u, g):
	return absf(u * gear_ratio(g)) * RPM / spec.tireRadius

func update_gearbox(h, u, velocity, inputs):
	if velocity < 0.5:
		if gear > 0 and inputs.brake and not inputs.gas:
			gear = -1
			return
		if gear < 0 and inputs.gas and not inputs.brake:
			gear = 1
			return
	if shift_timer > 0:
		shift_timer -= h
		return
	if gear < 1: return
	since_upshift += h
	var revs = rpm_at(u, gear)
	if gear < spec.gears.size() and revs > spec.shiftUpRpm:
		gear += 1
		shift_timer = spec.shiftTime
		since_upshift = 0
	elif gear > 1 and revs < spec.shiftDownRpm and since_upshift > 1 and rpm_at(u, gear-1) < spec.shiftUpRpm - 600:
		gear -= 1
		shift_timer = spec.shiftTime * 0.6

func transfer(left, right, count, lock):
	if lock <= 0: return
	var total = 0.0
	var difference = 0.0
	for i in count:
		total += wheel_torque[left+i] + wheel_torque[right+i]
		difference += wheel_omega[left+i] - wheel_omega[right+i]
	var limit = lock * absf(total)
	var torque = clampf(DIFF_STIFFNESS * difference / count, -limit, limit) / count
	for i in count:
		wheel_torque[left+i] -= torque
		wheel_torque[right+i] += torque

func drivetrain(h):
	var s = spec
	var ratio = gear_ratio(gear)
	var avg = 0.0
	for i in 4: avg += share[i] * wheel_omega[i]
	var signed_rpm = avg * ratio * RPM
	boost = clampf(boost + (float(throttle) - boost) * h * 3 / s.turboLag, 0, 1)
	var boost_factor = lerpf(s.baseBoost, 1, boost)
	var torque = 0.0
	var engaged = false
	var target = s.idleRpm
	if shift_timer > 0:
		target = maxf(s.idleRpm, signed_rpm)
	elif absi(gear) == 1 and signed_rpm < (s.launchRpm if throttle else s.idleRpm * 1.2):
		if throttle:
			target = s.launchRpm
			torque = torque_at(rpm) * boost_factor
	else:
		engaged = true
		var revs = maxf(signed_rpm, s.idleRpm)
		if throttle and signed_rpm < s.maxRpm:
			torque = torque_at(revs) * boost_factor
		else:
			torque = -s.engineBrake * (0.3 + 0.7 * minf(revs / s.maxRpm, 1))
	if engaged: rpm = clampf(signed_rpm, s.idleRpm, s.maxRpm)
	else: rpm = lerpf(rpm, minf(target, s.maxRpm), 1-exp(-15*h))
	for i in 4:
		wheel_torque[i] = torque * ratio * s.driveEfficiency * share[i]
		inertia[i] = s.wheelInertia + (s.engineInertia * ratio * ratio * share[i] if engaged else 0.0)
	transfer(0, 2, 2, s.centerLock)
	transfer(0, 1, 1, s.diffLockFront)
	transfer(2, 3, 1, s.diffLockRear)

func update_loads():
	var s = spec
	var length = s.wheelbase
	var longitudinal = (s.mass * ax * s.cgHeight * s.antiPitch + s.pitchStiff * body_pitch + pitch_damping * pitch_rate) / (2 * length)
	var moment = body_roll + roll_damping / (s.rollStiffFront + s.rollStiffRear) * roll_rate
	var front_shift = (s.rollStiffFront * moment - s.mass * ay * s.cgToRear / length * s.rollCentreFront) / s.trackFront
	var rear_shift = (s.rollStiffRear * moment - s.mass * ay * s.cgToFront / length * s.rollCentreRear) / s.trackRear
	var front = s.mass * G * s.cgToRear / length / 2 - longitudinal
	var rear = s.mass * G * s.cgToFront / length / 2 + longitudinal
	wheel_load[0] = maxf(0, front - front_shift)
	wheel_load[1] = maxf(0, front + front_shift)
	wheel_load[2] = maxf(0, rear - rear_shift)
	wheel_load[3] = maxf(0, rear + rear_shift)

func update_body(h):
	var s = spec
	var arm = s.cgHeight - (s.rollCentreFront * s.cgToRear + s.rollCentreRear * s.cgToFront) / s.wheelbase
	var stiff = s.rollStiffFront + s.rollStiffRear
	roll_rate += h * (-s.mass * ay * arm + (s.mass * G * arm - stiff) * body_roll - roll_damping * roll_rate) / s.rollInertia
	body_roll += h * roll_rate
	pitch_rate += h * (s.mass * ax * s.cgHeight * (1-s.antiPitch) - s.pitchStiff * body_pitch - pitch_damping * pitch_rate) / s.pitchInertia
	body_pitch += h * pitch_rate

func tire_force(i, omega, vl, vt, grip):
	kappa = (omega * spec.tireRadius - vl) / maxf(absf(vl), MIN_LONG_SPEED)
	var sx = kappa / spec.peakSlipRatio
	var sy = vt / maxf(absf(vl), MIN_LAT_SPEED) / slip_tan[i]
	var slip = sqrt(sx * sx + sy * sy)
	var factor = grip * sin(spec.tireC * atan(tire_b * slip)) / slip if slip >= 1e-9 else 0.0
	tire_fx = factor * sx
	tire_fy = -factor * sy

func step(h, inputs, surface, slope):
	var s = spec
	var fx = cos(heading)
	var fy = sin(heading)
	var u = (vx * fx + vy * fy) / SCALE
	var w = (-vx * fy + vy * fx) / SCALE
	var velocity = sqrt(u*u + w*w)
	var limit = minf(s.maxSteer, atan(s.wheelbase * surface.mu * G / maxf(u*u, 1)) + s.steerSlipMargin)
	var travel = atan2(w + yaw_rate * s.cgToFront, maxf(absf(u), 0.1))
	var target = inputs.steer * limit
	if steer_assist:
		target += s.steerAlign * clampf((u-2)/3, 0, 1) * travel
	elif inputs.steer != 0 and signf(inputs.steer) == signf(travel):
		target = inputs.steer * maxf(limit, absf(travel) + s.counterSteerMargin)
	target = clampf(target, -s.maxSteer, s.maxSteer)
	var returning = absf(target) < absf(steer_angle) or signf(target) != signf(steer_angle)
	steer_angle = move_toward(steer_angle, target, h * (s.steerReturn if returning else s.steerRate))
	var tangent = tan(steer_angle)
	for i in 2:
		steer_wheel[i] = atan(s.wheelbase * tangent / (s.wheelbase - wheel_y[i] * tangent))

	update_gearbox(h, u, velocity, inputs)
	throttle = inputs.gas if gear > 0 else inputs.brake
	var brake = inputs.brake if gear > 0 else inputs.gas
	brake_level = clampf(brake_level + (1 if brake else -1) * BRAKE_RAMP * h, 0, 1)
	drivetrain(h)
	update_loads()

	var force_x = 0.0
	var force_y = 0.0
	var torque = 0.0
	for i in 4:
		var c = cos(steer_wheel[i])
		var d = sin(steer_wheel[i])
		var vxp = u - yaw_rate * wheel_y[i]
		var vyp = w + yaw_rate * wheel_x[i]
		var vl = vxp*c + vyp*d
		var vt = -vxp*d + vyp*c
		var load_factor = clampf(1 - s.loadSensitivity * (wheel_load[i] / nominal_load - 1), 0.6, 1.2)
		var grip = surface.mu * load_factor * wheel_load[i]
		# Implizite Raddrehzahl mit lokal geschätzter Reifensteifigkeit.
		var omega = wheel_omega[i]
		tire_force(i, omega, vl, vt, grip)
		var fx0 = tire_fx
		var dw = maxf(0.05, absf(omega) * 0.001)
		tire_force(i, omega + dw, vl, vt, grip)
		var stiff = maxf(0, (tire_fx - fx0) / dw)
		omega += h * (wheel_torque[i] - s.tireRadius * fx0) / (inertia[i] + h * s.tireRadius * stiff)
		var braking = brake_level * s.brakeTorque * (s.brakeFront if i < 2 else 1 - s.brakeFront) / 2
		if i >= 2 and inputs.handbrake: braking += s.handbrakeTorque / 2
		wheel_omega[i] = move_toward(omega, 0, h * braking / inertia[i])
		tire_force(i, wheel_omega[i], vl, vt, grip)
		wheel_slip[i] = kappa
		if throttle and wheel_torque[i] != 0 and kappa > s.peakSlipRatio:
			spin_amount = maxf(spin_amount, clampf((kappa - s.peakSlipRatio) / (3*s.peakSlipRatio), 0, 1))
		var tx = tire_fx * c - tire_fy * d
		var ty = tire_fx * d + tire_fy * c
		force_x += tx
		force_y += ty
		torque += wheel_x[i] * ty - wheel_y[i] * tx
	force_x -= s.dragCoeff * u * velocity
	if absf(u) > 0.3: force_x -= signf(u) * surface.roll * s.mass * G
	force_y -= s.dragCoeff * w * velocity
	ax = force_x / s.mass
	ay = force_y / s.mass
	vx += (ax * fx - ay * fy - G * slope.x) * h * SCALE
	vy += (ax * fy + ay * fx - G * slope.y) * h * SCALE
	yaw_rate += torque / s.inertia * h
	update_body(h)
	if not throttle and speed < STOP_SPEED * SCALE:
		vx = 0
		vy = 0
		yaw_rate *= 0.5
		wheel_omega.fill(0)
	heading += yaw_rate * h
	x += vx * h
	y += vy * h

func on_collision():
	yaw_rate *= 0.5
	wheel_omega.fill((vx*cos(heading) + vy*sin(heading)) / (SCALE * spec.tireRadius))
