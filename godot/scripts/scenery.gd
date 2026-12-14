extends RefCounted

var course
var people: Array
var crowd
var poles: MultiMesh
var caps: MultiMesh
var bases: Array
var fallen = {}

func _init(track, model):
	course = track
	for key in ["legsMesh", "torsoMesh", "headMesh", "armMesh"]:
		model.find_child(key).hide()
	crowd = preload("res://landscape/spectators.gd").new(model,course.data.people,course.spectator_height)
	people = crowd.people
	# Die sechs Richtungstafeln der Schotterpiste stehen auf je zwei Stützen.
	for index in range(241,265,4):
		var sign_node = model.get_node("Teil%d"%index)
		var pose = sign_node.transform
		var board = course.sign_board(pose.origin,pose.basis.z,21.5/10.5,26.)
		board.attach_node(sign_node)
		for j in [1,2]: board.post(course,pose*sign_node.get_child(j).position)
	poles = model.find_child("Posts").multimesh
	caps = model.find_child("Caps").multimesh
	for i in poles.instance_count: bases.append(poles.get_instance_transform(i))

func reset():
	for i in fallen: write_post(i, bases[i])
	fallen.clear()
	crowd.reset()

func write_post(i, transform):
	poles.set_instance_transform(i, transform)
	caps.set_instance_transform(i, transform)

func update_posts(dt, car):
	var s = course.data.posts
	for i in bases.size():
		if fallen.has(i): continue
		var pos = bases[i].origin
		var offset = Vector2(pos.x-car.x, pos.z-car.y)
		if car.speed < 5 or offset.length_squared() > pow(car.spec.length*0.65+s.hitRadius,2): continue
		if car.airborne and car.z > pos.y+s.height: continue
		var local = offset.rotated(-car.heading)/car.SCALE
		var half_size = Vector2(car.spec.length,car.spec.width)*0.5/car.SCALE
		var contact = local.clamp(-half_size,half_size)
		var separation = contact-local
		if separation.length_squared() > pow(s.hitRadius/car.SCALE,2): continue
		var side = offset.normalized() * 40
		var velocity = Vector3(car.vx*1.05+side.x, 40+car.speed*0.12, car.vy*1.05+side.y)
		var axis = Vector3(-velocity.z, 0, velocity.x).normalized()
		if axis.is_zero_approx(): axis = Vector3.RIGHT
		fallen[i] = {"pos":pos+Vector3.UP*0.5, "vel":velocity, "angle":0.0, "axis":axis, "rate":6+car.speed*0.02, "down":false}
		var normal = separation.normalized()
		if normal.is_zero_approx(): normal = -Vector2(car.vx,car.vy).rotated(-car.heading).normalized()
		car.damage.contact(car,contact,normal,1.0/car.damage.POST_MASS)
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

func update_people(dt, car):
	crowd.update(dt,car)
