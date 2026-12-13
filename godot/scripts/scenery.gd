extends RefCounted

var course
var people: Array
var parts: Array
var poles: MultiMesh
var caps: MultiMesh
var bases: Array
var fallen = {}
var elapsed = 0.0

func _init(track, model):
	course = track
	for key in ["legsMesh", "torsoMesh", "headMesh", "armMesh"]:
		parts.append(model.find_child(key).multimesh)
	poles = model.find_child("Posts").multimesh
	caps = model.find_child("Caps").multimesh
	for i in poles.instance_count: bases.append(poles.get_instance_transform(i))
	reset()

func reset():
	for i in fallen: write_post(i, bases[i])
	fallen.clear()
	people = course.data.people.duplicate(true)
	elapsed = 0
	for i in people.size(): pose(i, people[i], 0, 0)

func write_post(i, transform):
	poles.set_instance_transform(i, transform)
	caps.set_instance_transform(i, transform)

func update_posts(dt, car):
	var s = course.data.posts
	for i in bases.size():
		if fallen.has(i): continue
		var pos = bases[i].origin
		var offset = Vector2(pos.x-car.x, pos.z-car.y)
		if car.speed < 5 or offset.length() > car.spec.radius+s.hitRadius: continue
		var side = offset.normalized() * 40
		var velocity = Vector3(car.vx*1.05+side.x, 40+car.speed*0.12, car.vy*1.05+side.y)
		var axis = Vector3(-velocity.z, 0, velocity.x).normalized()
		if axis.is_zero_approx(): axis = Vector3.RIGHT
		fallen[i] = {"pos":pos+Vector3.UP*0.5, "vel":velocity, "angle":0.0, "axis":axis, "rate":6+car.speed*0.02, "down":false}
		car.vx *= s.speedLoss
		car.vy *= s.speedLoss
	for i in fallen:
		var p = fallen[i]
		if p.down: continue
		p.vel.y -= car.G*car.SCALE*dt
		p.pos += p.vel*dt
		p.angle += p.rate*dt
		var ground = course.height_at(p.pos.x, p.pos.z) + s.width/2
		if p.pos.y <= ground:
			p.pos.y = ground
			p.vel = Vector3(p.vel.x*s.groundFriction, absf(p.vel.y)*s.bounce, p.vel.z*s.groundFriction)
			p.rate *= s.groundFriction
			p.angle = lerp_angle(p.angle, PI/2, minf(1,10*dt))
			if p.vel.length() < s.restSpeed:
				p.down = true
				p.angle = PI/2
		write_post(i, Transform3D(Basis(p.axis, p.angle), p.pos))

func pose(i, p, jump, arms):
	var base = Transform3D(Basis(Vector3.UP, -p.rot).scaled(Vector3.ONE*p.height), Vector3(p.x, p.ground+jump, p.y))
	for j in 3: parts[j].set_instance_transform(i, base)
	for j in 2:
		var side = 1 if j == 0 else -1
		var shoulder = Transform3D(Basis(Vector3.RIGHT, -side*arms), Vector3(0,15.3,side*3.1))
		parts[3].set_instance_transform(2*i+j, base*shoulder)

func move_person(p, target, speed, state):
	var from = Vector2(p.x, p.y)
	var to = Vector2(target.x, target.y)
	var dist = from.distance_to(to)
	p.merge({"from":from, "to":to, "duration":maxf(0.3, dist/speed), "t":0,
			"hops":maxi(1, roundi(dist/course.data.scenery.fleeHop)), "state":state}, true)

func update_people(dt, car):
	var s = course.data.scenery
	elapsed += dt
	for i in people.size():
		var p = people[i]
		var offset = Vector2(car.x-p.x, car.y-p.y)
		var dist = offset.length()
		if p.has("state"):
			if p.state in ["road","return"] and dist < maxf(s.fleeDistance, car.speed*s.fleeTime):
				move_person(p, p.home, s.fleeSpeed, "flee")
			if p.state in ["flee","return"]:
				p.t += dt
				var f = minf(1,p.t/p.duration)
				var pos = p.from.lerp(p.to, f)
				p.x = pos.x
				p.y = pos.y
				p.ground = course.height_at(p.x, p.y)
				p.rot = (p.to-p.from).angle()
				var fleeing = p.state == "flee"
				var jump = s.fleeArc*absf(sin(PI*f*p.hops)) if fleeing else 0.6*absf(sin(p.t*7))
				var arms = 2.8 if fleeing else 0.2*sin(p.t*7)
				if f >= 1:
					p.state = "crowd" if fleeing else "road"
					p.facing = p.home.facing if fleeing else p.road.facing
					p.rot = p.facing
					p.idle = 0
				pose(i,p,jump,arms)
				continue
			if p.state == "crowd":
				p.idle = p.idle+dt if dist > s.returnDistance else 0
				if p.idle > s.returnDelay: move_person(p,p.road,s.walkSpeed,"return")
		var near = dist < s.cheerDistance
		if not near and p.cheer == 0: continue
		p.cheer = lerpf(p.cheer, float(near), 1-exp(-4*dt))
		p.rot = lerp_angle(p.rot, offset.angle() if near else p.facing, 1-exp(-6*dt))
		if not near and p.cheer < 0.002:
			p.cheer = 0
			p.rot = p.facing
		var wave = sin(elapsed*p.rate + p.phase)
		pose(i, p, p.cheer*maxf(0,wave)*s.jumpHeight, p.cheer*(2.2+0.5*wave))
