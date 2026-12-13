extends Node3D
## Zwei Instanzpuffer für bodennahe Reifenspuren und aufsteigenden Staub.

const CAPACITY = 4000
const DUST_LIMIT = 700
var skids: MultiMesh
var clouds: MultiMesh
var cursor = 0
var particles = []
var prior = PackedVector3Array()

func batch(geometry, material, count):
	geometry.material = material
	var node = MultiMeshInstance3D.new()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	var multi = MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.mesh = geometry
	multi.instance_count = count
	multi.visible_instance_count = 0
	node.multimesh = multi
	return multi

func _ready():
	var mat = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	var plane = PlaneMesh.new()
	plane.size = Vector2.ONE
	skids = batch(plane, mat, CAPACITY)
	var dust = ShaderMaterial.new()
	dust.shader = preload("res://scripts/dust.gdshader")
	var quad = QuadMesh.new()
	quad.size = Vector2.ONE
	clouds = batch(quad, dust, DUST_LIMIT)

func clear():
	cursor = 0
	prior.clear()
	particles.clear()
	skids.visible_instance_count = 0
	clouds.visible_instance_count = 0

func update(dt, car, course, surface, handbrake):
	var current = PackedVector3Array()
	var drifting = absf(car.lateral_speed) > 4*car.SCALE or (car.spin_amount > 0.2 and car.speed > 10 and car.speed < 15*car.SCALE) or (handbrake and car.speed > 60)
	var amount = float(drifting) + car.speed/car.spec.maxSpeed * (0.7 if surface.name == "Schotter" else 0.35)
	var emit = surface.dust != null and randf() < amount
	if not car.airborne:
		var front = Vector2.from_angle(car.heading)
		for i in 2:
			var side = (-0.5 if i == 0 else 0.5)*car.spec.visualTrack
			var w = Vector2(car.x,car.y) - front*car.spec.cgToRear*car.SCALE + front.orthogonal()*side
			var pos = Vector3(w.x,course.height_at(w.x,w.y),w.y)
			current.append(pos)
			if drifting and prior.size() == 2 and surface.skid:
				add_mark(prior[i],pos,Color(surface.skid))
			if emit and particles.size() < DUST_LIMIT:
				var life = randf_range(0.7,1.5)
				particles.append({"pos":pos+Vector3.UP*3, "vel":Vector3(car.vx*0.15+randf_range(-25,25),randf_range(6,20),car.vy*0.15+randf_range(-25,25)),
					"size":randf_range(8,16), "life":life,"max_life":life,"color":Color(surface.dust)})
	prior = current
	for i in range(particles.size()-1,-1,-1):
		var p = particles[i]
		p.life -= dt
		if p.life <= 0:
			particles.remove_at(i)
			continue
		p.pos += p.vel*dt
		p.vel *= maxf(0,1-1.8*dt)
		p.size += dt*15
	for i in particles.size():
		var p = particles[i]
		clouds.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*p.size),p.pos))
		clouds.set_instance_color(i, Color(p.color,0.5*p.life/p.max_life))
	clouds.visible_instance_count = particles.size()

func add_mark(a, b, color):
	var delta = b-a
	var length = delta.length()
	if length < 0.5 or length > 60: return
	var front = delta.normalized()
	var right = front.cross(Vector3.UP).normalized()
	var basis = Basis(front*(length+0.2), right.cross(front), right*4.5)
	skids.set_instance_transform(cursor, Transform3D(basis,(a+b)*0.5+Vector3.UP*1.1))
	skids.set_instance_color(cursor,color)
	cursor = (cursor+1)%CAPACITY
	skids.visible_instance_count = mini(CAPACITY, skids.visible_instance_count+1)
