extends RefCounted
## Vierradmodell in SI-Einheiten. Lage und Geschwindigkeit nach außen in Streckeneinheiten.

const VEHICLES = preload("res://assets/vehicles.json")
const SCALE = 10.5
const G = 9.81
const RPM = 60.0 / TAU
const STEP_RATE = 240
const MIN_LONG_SPEED = 1.5
const MIN_LAT_SPEED = 2.0
const DIFF_STIFFNESS = 120.0
const BRAKE_RAMP = 6.0
const STOP_SPEED = 0.4

var damage = preload("res://damage/crash.gd").new()
var spec: Dictionary
var collision_half: Vector2
var collision_radius_world: float
var x: float
var y: float
var heading: float
var vx: float
var vy: float
var z: float
var vz: float
var airborne: bool
var landing_speed: float
var yaw_rate: float
var steer_angle: float
var steer_assist = true
var manual = false   # manuelle Schaltung (shift), sonst Automatik
var brake_declutch = true   # Einstellung: beim Bremsen auskuppeln (Motor fällt in den Leerlauf)
var handbrake_on = false
var road_speed: float   # m/s längs, für die Drehzahl bei blockierenden Rädern
var gear = 1
var rpm: float
var boost: float
var engine_torque: float  # Kurbelwellenmoment in Nm vor Getriebe und Differentialen
var throttle: float   # Gaspedal 0 … 1 (Tastatur: 0 oder 1)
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
var wheel_slide_speed = wheel_omega.duplicate()  # Betrag der Gleitgeschwindigkeit am Reifenaufstandspunkt in m/s
var wheel_torque = wheel_omega.duplicate()
var inertia = wheel_omega.duplicate()
var toe = PackedFloat64Array([0,0,0,0])
var steer_wheel = wheel_omega.duplicate()
var share: Array
var wheel_x: Array
var wheel_y: Array
var slip_tan: Array
var nominal_load: float
var tire_b: float
var road_height = wheel_omega.duplicate()  # Meter, unter jedem Rad
var road_slope = PackedVector2Array([Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO])
var road_rate = wheel_omega.duplicate()
var travel = wheel_omega.duplicate()  # positiv beim Einfedern
var preload_force = wheel_omega.duplicate()
var spring_rate = wheel_omega.duplicate()
var damping = wheel_omega.duplicate()
var snowy = false
var water:
	set(value):
		water = value
		snowy = water!=null and water.get("snow")==true
		if not water: clear_water()
var wheel_pool = Vector4.ZERO
var grip_factor = Vector4.ONE
var water_drag = Vector4.ZERO
var wheel_surface: Array = [null,null,null,null]
var support: float
var contact_mask = 0
var tire_fx: float
var tire_fy: float
var kappa: float

func _init(data):
	spec = data
	collision_half = Vector2(spec.length,spec.width)*0.5/SCALE
	collision_radius_world = collision_half.length()*SCALE
	var s = spec
	# Positive Vorspur dreht das linke Rad nach rechts und das rechte nach links.
	for i in 4:
		toe[i] = deg_to_rad(s.get("toeFront" if i < 2 else "toeRear",0.0))*(1 if i%2 == 0 else -1)
	var fs = s.frontDriveShare
	share = [fs / 2, fs / 2, (1 - fs) / 2, (1 - fs) / 2]
	wheel_x = [s.cgToFront, s.cgToFront, -s.cgToRear, -s.cgToRear]
	wheel_y = [-s.trackFront / 2, s.trackFront / 2, -s.trackRear / 2, s.trackRear / 2]
	slip_tan = [tan(s.peakSlipAngleFront), tan(s.peakSlipAngleFront), tan(s.peakSlipAngleRear), tan(s.peakSlipAngleRear)]
	nominal_load = s.mass * G / 4
	tire_b = tan(PI / (2 * s.tireC))
	for i in 4:
		var corner_mass = s.mass * (s.cgToRear if i < 2 else s.cgToFront) / (2*s.wheelbase)
		preload_force[i] = corner_mass*G
		spring_rate[i] = s.springFront if i < 2 else s.springRear
		damping[i] = 2*s.dampingRatio*sqrt(spring_rate[i]*corner_mass)
	reset(Vector2.ZERO, 0)

func stop():
	vx = 0
	vy = 0
	vz = 0
	yaw_rate = 0
	pitch_rate = 0
	roll_rate = 0
	forward_speed = 0
	lateral_speed = 0
	road_speed = 0
	wheel_omega.fill(0)
	wheel_slide_speed.fill(0)
	throttle = 0
	rpm = spec.idleRpm
	brake_level = 1

func reset(point, angle):
	x = point.x
	y = point.y
	heading = angle
	vx = 0
	vy = 0
	z = 0
	vz = 0
	airborne = false
	road_height.fill(0)
	road_rate.fill(0)
	wheel_surface.fill(null)
	clear_water()
	travel.fill(0)
	landing_speed = 0
	contact_mask = 0
	yaw_rate = 0
	steer_angle = 0
	for i in 4: steer_wheel[i] = toe[i]
	gear = 1
	rpm = spec.idleRpm
	boost = 0
	engine_torque = 0.0
	throttle = 0.0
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
	wheel_slide_speed.fill(0)

## Vier Abtastungen pro Physiktakt. Innerhalb des Takts folgen die Federfüße
## dem Höhenverlauf bis zur vorhergesagten nächsten Radposition.
func sample_road(course, dt):
	var front = Vector2.from_angle(heading+yaw_rate*dt)
	var right = Vector2(-front.y,front.x)
	var center = Vector2(x+vx*dt,y+vy*dt)
	var heights = Vector4.ZERO
	for i in 4:
		var pos = center+(front*wheel_x[i]+right*wheel_y[i])*SCALE
		var ground = course.ground_at(pos.x,pos.y)
		var height = ground.y/SCALE
		road_slope[i] = Vector2(ground.x,ground.z)
		heights[i] = height
		wheel_surface[i] = course.surface_at_wheel(pos)
		if water:
			var local_speed = (Vector2(vx,vy)/SCALE+yaw_rate*(right*wheel_x[i]-front*wheel_y[i])).length()
			wet_contact(i,pos,local_speed)
		if dt > 0:
			road_rate[i] = (height-road_height[i])/dt
		else:
			road_height[i] = height
			road_rate[i] = 0
	var front_height = (heights.x+heights.y)*0.5
	var rear_height = (heights.z+heights.w)*0.5
	var rise = (front_height-rear_height)/spec.wheelbase
	var bank = 0.5*((heights.y-heights.x)/spec.trackFront+(heights.w-heights.z)/spec.trackRear)
	if dt == 0:
		z = (rear_height+rise*spec.cgToRear)*SCALE
		body_pitch = atan(rise)
		body_roll = -atan(bank)
		update_loads()
	return (road_slope[0]+road_slope[1]+road_slope[2]+road_slope[3])*0.25

func clear_water():
	wheel_pool = Vector4.ZERO
	grip_factor = Vector4.ONE
	water_drag = Vector4.ZERO

# Empirische Näherung pro Reifen. Stehendes Wasser verringert vor allem
# bei höherem Tempo die übertragbare Kraft und bremst einseitig im Wasser.
func wet_contact(i,pos,local_speed):
	var name = wheel_surface[i].name
	var pool = water.sample(pos) if name=="Asphalt" or name=="Schotter" else 0.0
	wheel_pool[i] = pool
	if snowy:
		# Auf festgefahrener Schneedecke bestimmt der Schnee die Haftung.
		# In lockerem Schnee steigt der Widerstand, auch auf dem Bankett.
		var road = name=="Asphalt" or name=="Schotter"
		var grip = (.50 if name=="Asphalt" else .54)-.085*pool if road else .35
		grip_factor[i] = grip/maxf(wheel_surface[i].mu,.01)
		water_drag[i] = .014+.030*pool if road else .074
		return
	var quick = smoothstep(6.0,32.0,local_speed)
	match name:
		"Asphalt":
			grip_factor[i] = .86-.12*quick-pool*(.06+.38*quick)
			water_drag[i] = .002+.034*quick*pool
		"Schotter":
			grip_factor[i] = .86-.07*quick-pool*(.11+.10*quick)
			water_drag[i] = .012+pool*(.014+.022*quick)
		_:
			grip_factor[i] = .60 if name=="Wiese" else .70
			water_drag[i] = .035

func drive_on(course, dt, inputs, collide = Callable()):
	var slope = sample_road(course,dt)
	update(dt,inputs,wheel_surface[0],slope,collide)

func update(dt, inputs, surface, slope, collide = Callable()):
	var count = maxi(1, ceili(dt * STEP_RATE))
	spin_amount = 0
	landing_speed = 0
	for i in count:
		step(dt / count, inputs, surface, slope)
		if collide.is_valid(): collide.call(self)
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

func update_gearbox(h, u, velocity, gas, brake):
	if velocity < 0.5 and not manual:
		if gear > 0 and brake > 0 and gas <= 0:
			gear = -1
			return
		if gear < 0 and gas > 0 and brake <= 0:
			gear = 1
			return
	if shift_timer > 0:
		shift_timer -= h
		return
	if gear < 1 or manual: return
	since_upshift += h
	var revs = rpm_at(u, gear)
	if gear < spec.gears.size() and revs > spec.shiftUpRpm:
		gear += 1
		shift_timer = spec.shiftTime
		since_upshift = 0
	elif gear > 1 and revs < spec.shiftDownRpm and since_upshift > 1 and rpm_at(u, gear-1) < spec.shiftUpRpm - 600:
		gear -= 1
		shift_timer = spec.shiftTime * 0.6

## Manuell schalten: dir = 1 hoch, −1 runter. Zwischen 1 und R nur fast im Stand;
## kein Herunterschalten, das den Motor überdrehen würde. Gibt true zurück, wenn geschaltet wurde.
func shift(dir):
	if not manual or shift_timer > 0: return false
	var u = (vx * cos(heading) + vy * sin(heading)) / SCALE
	var next = gear + dir
	if next == 0: next = -1 if dir < 0 else 1
	if next > spec.gears.size() or next < -1: return false
	if (gear < 0) != (next < 0) and absf(u) > 1.5: return false
	if next > 0 and dir < 0 and rpm_at(u, next) > spec.maxRpm: return false
	gear = next
	shift_timer = spec.shiftTime
	return true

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

## Bremse oder Handbremse bremsen die Antriebsräder unter das Tempo des Wagens (Einstellung „Auskuppeln beim Bremsen“ aus).
func holding_revs(signed_rpm):
	if brake_declutch or not (brake_level > 0 or handbrake_on): return false
	var rolling = rpm_at(road_speed, gear)
	return rolling > 0 and (signed_rpm < rolling * 0.95 or signed_rpm < spec.idleRpm)

func drivetrain(h):
	var s = spec
	var ratio = gear_ratio(gear)
	var avg = 0.0
	for i in 4: avg += share[i] * wheel_omega[i]
	var signed_rpm = avg * ratio * RPM
	boost = clampf(boost + (throttle - boost) * h * 3 / s.turboLag, 0, 1)
	var boost_factor = lerpf(s.baseBoost, 1, boost)
	var torque = 0.0
	var engaged = false
	var target = s.idleRpm
	if shift_timer > 0:
		target = maxf(s.idleRpm, signed_rpm)
	elif holding_revs(signed_rpm):
		# Ohne Auskuppeln beim Bremsen: Blockieren die Räder, bleibt die Drehzahl beim Tempo
		# des Wagens, mit Gas dreht der Motor weiter hoch. Die Kupplung schleift wie beim Anfahren.
		var rolling = rpm_at(road_speed, gear)
		target = lerpf(maxf(rolling, s.idleRpm), maxf(rolling, s.shiftUpRpm), throttle)
		if throttle > 0: torque = torque_at(rpm) * boost_factor * throttle
	elif signed_rpm < (s.launchRpm if absi(gear) == 1 and throttle > 0 else s.idleRpm):
		# Beim Anfahren schleift die Kupplung, unter Leerlauf ohne Gas öffnet sie.
		if throttle > 0:
			target = lerpf(s.idleRpm, s.launchRpm, throttle)
			torque = torque_at(rpm) * boost_factor * throttle
	else:
		engaged = true
		var revs = maxf(signed_rpm, s.idleRpm)
		# Teilgas: zwischen Motorbremse und vollem Moment überblendet
		var drag = -s.engineBrake * (0.3 + 0.7 * minf(revs / s.maxRpm, 1))
		if throttle > 0 and signed_rpm < s.maxRpm:
			torque = lerpf(drag, torque_at(revs) * boost_factor, throttle)
		else:
			torque = drag
	if engaged: rpm = clampf(signed_rpm, s.idleRpm, s.maxRpm)
	else: rpm = lerpf(rpm, minf(target, s.maxRpm), 1-exp(-15*h))
	if torque > 0: torque *= 1-damage.engine_loss
	engine_torque = torque
	for i in 4:
		wheel_torque[i] = torque * ratio * s.driveEfficiency * share[i]
		inertia[i] = s.wheelInertia + (s.engineInertia * ratio * ratio * share[i] if engaged else 0.0)
	transfer(0, 2, 2, s.centerLock)
	transfer(0, 1, 1, s.diffLockFront)
	transfer(2, 3, 1, s.diffLockRear)

func update_loads():
	var s = spec
	var pitch = sin(body_pitch)*cos(body_roll)
	var roll = sin(body_roll)
	for i in 4:
		var gap = road_height[i]-z/SCALE-wheel_x[i]*pitch+wheel_y[i]*roll
		travel[i] = clampf(gap,-s.droopTravel,s.bumpTravel)
		if gap < -s.droopTravel:
			wheel_load[i] = 0
			continue
		var compression_speed = road_rate[i]-vz/SCALE-wheel_x[i]*pitch_rate+wheel_y[i]*roll_rate
		var bump = maxf(0,gap-s.bumpTravel)
		wheel_load[i] = preload_force[i]+spring_rate[i]*(gap+4*bump)+damping[i]*compression_speed
	# Der Stabilisator überträgt an einer Achse gleich große, entgegengesetzte Kräfte.
	support = 0.0
	for axle in 2:
		var left = axle*2
		var right = left+1
		var track = s.trackFront if axle == 0 else s.trackRear
		var arb = s.arbFront if axle == 0 else s.arbRear
		var transfer_force = arb*(travel[left]-travel[right])/(track*track)
		if travel[left] > -s.droopTravel: wheel_load[left] += transfer_force
		if travel[right] > -s.droopTravel: wheel_load[right] -= transfer_force
		wheel_load[left] = maxf(0,wheel_load[left])
		wheel_load[right] = maxf(0,wheel_load[right])
		support += wheel_load[left]+wheel_load[right]

func update_body(h, contact_fx, contact_fy):
	var pitch_moment = contact_fx*spec.cgHeight
	var roll_moment = -contact_fy*spec.cgHeight
	for i in 4:
		pitch_moment += wheel_x[i]*wheel_load[i]
		roll_moment -= wheel_y[i]*wheel_load[i]
	var flying = support <= 0.0
	var next_mask = 0
	for i in 4:
		if wheel_load[i] <= 0: continue
		next_mask |= 1 << i
		if contact_mask & (1 << i): continue
		var closing = maxf(0,road_rate[i]-vz/SCALE-wheel_x[i]*pitch_rate+wheel_y[i]*roll_rate)
		damage.land_wheel(self,i,closing)
		if airborne: landing_speed = maxf(landing_speed,closing)
	contact_mask = next_mask
	airborne = flying
	vz += (support/spec.mass-G)*SCALE*h
	z += vz*h
	pitch_rate += h*pitch_moment/spec.pitchInertia
	roll_rate += h*roll_moment/spec.rollInertia
	body_pitch += h*pitch_rate
	body_roll += h*roll_rate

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
	var front_grip = surface.mu
	if wheel_surface[0] != null: front_grip = 0.5*(wheel_surface[0].mu*grip_factor.x+wheel_surface[1].mu*grip_factor.y)
	var limit = minf(s.maxSteer, atan(s.wheelbase * front_grip * G / maxf(u*u, 1)) + s.steerSlipMargin)
	var steer_travel = atan2(w + yaw_rate * s.cgToFront, maxf(absf(u), 0.1))
	var target = inputs.steer * limit
	if steer_assist:
		target += s.steerAlign * clampf((u-2)/3, 0, 1) * steer_travel
	elif inputs.steer != 0 and signf(inputs.steer) == signf(steer_travel):
		target = inputs.steer * maxf(limit, absf(steer_travel) + s.counterSteerMargin)
	target = clampf(target, -s.maxSteer, s.maxSteer)
	var returning = absf(target) < absf(steer_angle) or signf(target) != signf(steer_angle)
	steer_angle = move_toward(steer_angle, target, h * (s.steerReturn if returning else s.steerRate))
	var tangent = tan(steer_angle)
	for i in 2:
		steer_wheel[i] = toe[i]+damage.alignment[i]+atan(s.wheelbase * tangent / (s.wheelbase - wheel_y[i] * tangent))

	for i in range(2,4): steer_wheel[i] = toe[i]+damage.alignment[i]

	# Pedale 0 … 1 (Tastatur liefert true/false); mit Automatik ist im Rückwärtsgang die Bremse das Gas
	var gas = clampf(float(inputs.gas), 0, 1)
	var pedal = clampf(float(inputs.brake), 0, 1)
	update_gearbox(h, u, velocity, gas, pedal)
	var forward = gear > 0 or manual
	throttle = gas if forward else pedal
	var brake = pedal if forward else gas
	brake_level = move_toward(brake_level, brake, BRAKE_RAMP * h)
	handbrake_on = bool(inputs.handbrake)
	road_speed = u
	drivetrain(h)
	for i in 4: road_height[i] += road_rate[i]*h
	update_loads()

	var force_x = 0.0
	var force_y = 0.0
	var torque = 0.0
	var downhill = Vector2.ZERO
	for i in 4:
		var c = cos(steer_wheel[i])
		var d = sin(steer_wheel[i])
		var vxp = u - yaw_rate * wheel_y[i]
		var vyp = w + yaw_rate * wheel_x[i]
		var vl = vxp*c + vyp*d
		var vt = -vxp*d + vyp*c
		var load_factor = clampf(1 - s.loadSensitivity * (wheel_load[i] / nominal_load - 1), 0.6, 1.2)
		var material = surface if wheel_surface[i] == null else wheel_surface[i]
		var grip = material.mu * grip_factor[i] * load_factor * wheel_load[i] * (1-0.52*damage.wheel_wear[i])
		# Implizite Raddrehzahl mit lokal geschätzter Reifensteifigkeit.
		var omega = wheel_omega[i]
		tire_force(i, omega, vl, vt, grip)
		var fx0 = tire_fx
		var dw = maxf(0.05, absf(omega) * 0.001)
		tire_force(i, omega + dw, vl, vt, grip)
		var stiff = maxf(0, (tire_fx - fx0) / dw)
		var effective_inertia = inertia[i] + h * s.tireRadius * stiff
		omega += h * (wheel_torque[i] - s.tireRadius * fx0) / effective_inertia
		var braking = brake_level * s.brakeTorque * (s.brakeFront if i < 2 else 1 - s.brakeFront) / 2
		braking *= 1-0.48*damage.wheel_wear[i]
		if i >= 2 and inputs.handbrake: braking += s.handbrakeTorque / 2
		wheel_omega[i] = move_toward(omega, 0, h * braking / effective_inertia)
		tire_force(i, wheel_omega[i], vl, vt, grip)
		wheel_slip[i] = kappa
		wheel_slide_speed[i] = Vector2(wheel_omega[i]*s.tireRadius-vl,vt).length()
		if throttle > 0 and wheel_torque[i] != 0 and kappa > s.peakSlipRatio:
			spin_amount = maxf(spin_amount, clampf((kappa - s.peakSlipRatio) / (3*s.peakSlipRatio), 0, 1))
		var rolling = (material.roll+water_drag[i]) * wheel_load[i] * clampf(vl/0.3,-1,1)
		var tx = (tire_fx-rolling) * c - tire_fy * d
		var ty = (tire_fx-rolling) * d + tire_fy * c
		var grade = slope if wheel_surface[i] == null else road_slope[i]
		var horizontal = -grade*wheel_load[i]
		downhill += horizontal
		torque += wheel_x[i]*(-fy*horizontal.x+fx*horizontal.y)-wheel_y[i]*(fx*horizontal.x+fy*horizontal.y)
		force_x += tx
		force_y += ty
		torque += wheel_x[i] * ty - wheel_y[i] * tx
	update_body(h,force_x,force_y)
	force_x -= s.dragCoeff * u * velocity
	force_y -= s.dragCoeff * w * velocity
	ax = force_x / s.mass
	ay = force_y / s.mass
	vx += (ax * fx - ay * fy + downhill.x / s.mass) * h * SCALE
	vy += (ax * fy + ay * fx + downhill.y / s.mass) * h * SCALE
	yaw_rate += torque / s.inertia * h
	if not airborne and throttle <= 0 and speed < STOP_SPEED * SCALE and (brake > 0 or slope.length() < surface.roll):
		vx = 0
		vy = 0
		yaw_rate *= 0.5
		wheel_omega.fill(0)
	heading += yaw_rate * h
	x += vx * h
	y += vy * h
