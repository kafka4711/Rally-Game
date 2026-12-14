extends RefCounted
## Lokale Kontaktpunkte in Metern, Impulse in Ns und plastische Arbeit in Joule.
const RESTITUTION = 0.12
const CONTACT_FRICTION = 0.38
const ELASTIC_SPEED = 1.65
const YIELD_FORCE = 43000.0
const STIFFNESS = 310000.0
const ZONES = 8
const POST_MASS = 2.4
var centers = PackedVector4Array()
var dents = PackedVector4Array()
var wheel_wear = PackedFloat64Array([0,0,0,0])
var alignment = PackedFloat64Array([0,0,0,0])
var engine_loss = 0.0
var enabled = true   # Einstellung „Schadensmodell“: aus = Stöße wirken, hinterlassen aber keinen Schaden
var revision = 0
var worst = 0.0

func _init():
	centers.resize(ZONES)
	dents.resize(ZONES)

func repair():
	centers.fill(Vector4.ZERO)
	dents.fill(Vector4.ZERO)
	wheel_wear.fill(0)
	alignment.fill(0)
	engine_loss = 0
	worst = 0
	revision += 1

func zone(point, end_hit):
	if end_hit: return (0 if point.x >= 0 else 2)+(0 if point.y < 0 else 1)
	return (4 if point.x >= 0 else 6)+(0 if point.y < 0 else 1)

func inset(point, end_hit):
	var result = 0.0
	var first = 0 if end_hit else 4
	for i in range(first,first+4):
		if dents[i].w == 0: continue
		var center = Vector2(centers[i].x,centers[i].z)
		var weight = maxf(0,1.0-center.distance_squared_to(point)/(centers[i].w*centers[i].w))
		var axis = absf(dents[i].x if end_hit else dents[i].z)
		result += axis*dents[i].w*weight*weight
	return minf(result,0.78 if end_hit else 0.42)

## Rückgabe ist die normale Geschwindigkeitsänderung des Schwerpunkts in m/s.
func contact(car, point, normal, obstacle_inverse_mass = 0.0) -> float:
	# Der Hebelarm reduziert die wirksame Masse bei einem außermittigen Treffer.
	var arm = point.rotated(car.heading)
	var n = normal.rotated(car.heading)
	var velocity = Vector2(car.vx,car.vy)/car.SCALE+Vector2(-arm.y,arm.x)*car.yaw_rate
	var vn = velocity.dot(n)
	if vn >= 0: return 0.0
	var lever = arm.cross(n)
	var inverse_mass = 1.0/car.spec.mass+obstacle_inverse_mass
	var mass = 1.0/(inverse_mass+lever*lever/car.spec.inertia)
	var impulse = -(1+RESTITUTION)*vn*mass
	var t = Vector2(-n.y,n.x)
	var tangent_lever = arm.cross(t)
	var tangential_speed = velocity.dot(t)+lever*impulse*tangent_lever/car.spec.inertia
	var friction = clampf(-tangential_speed/(inverse_mass+tangent_lever*tangent_lever/car.spec.inertia),
		-CONTACT_FRICTION*impulse,CONTACT_FRICTION*impulse)
	var change = n*impulse+t*friction
	car.vx += change.x*car.SCALE/car.spec.mass
	car.vy += change.y*car.SCALE/car.spec.mass
	car.yaw_rate += arm.cross(change)/car.spec.inertia
	var energy = 0.5*mass*maxf(0,vn*vn-ELASTIC_SPEED*ELASTIC_SPEED)*(1-RESTITUTION*RESTITUTION)
	if obstacle_inverse_mass > 0: energy *= mass/car.spec.mass
	if energy > 0 and enabled: crush(car,point,normal,energy)
	return impulse/car.spec.mass

func crush(car, point, normal, energy):
	var end_hit = absf(normal.x) >= absf(normal.y)
	var i = zone(point,end_hit)
	var old = dents[i].w
	var limit = 0.78 if end_hit else 0.42
	var force = YIELD_FORCE*(1.0 if end_hit else 1.4)
	# F(s) = Fließkraft + Federsteifigkeit * s. Nur die bleibende Stauchung speichern.
	var depth = minf(limit,(sqrt(pow(force+STIFFNESS*old,2)+2*STIFFNESS*energy)-force)/STIFFNESS)
	var growth = depth-old
	if growth < 0.001: return
	var mix = growth/depth
	var anchor = Vector4(point.x,0.54,point.y,0)
	centers[i] = centers[i].lerp(anchor,mix)
	centers[i].w = 0.8+depth*1.35
	var prior = Vector2(dents[i].x,dents[i].z)
	var direction = prior.lerp(normal,mix).normalized()
	dents[i] = Vector4(direction.x,0.22,direction.y,depth)
	worst = maxf(worst,depth)
	if end_hit and point.x > 0:
		engine_loss = clampf(engine_loss+growth*0.86,0,0.82)
	for j in 4:
		var wheel = Vector2(car.wheel_x[j],car.wheel_y[j])
		var proximity = 1.0-smoothstep(0.35,1.80,point.distance_to(wheel))
		var wear = growth*proximity*1.55
		wheel_wear[j] = clampf(wheel_wear[j]+wear,0,1.0)
		alignment[j] = clampf(alignment[j]+wear*(normal.y*0.20-signf(wheel.y)*normal.x*0.12),-0.18,0.18)
	revision += 1

func land_wheel(car, wheel, normal_speed):
	if not enabled: return
	# Der nutzbare Federweg nimmt einen Teil der vertikalen Aufprallenergie auf.
	var stroke = car.spec.bumpTravel+car.spec.droopTravel
	var excess = maxf(0,normal_speed*normal_speed-2*car.G*4.0*stroke)
	if excess == 0: return
	var share = clampf(car.wheel_load[wheel]/car.nominal_load,0.0,1.8)
	wheel_wear[wheel] = minf(1,wheel_wear[wheel]+excess*share/240.0)
	revision += 1
