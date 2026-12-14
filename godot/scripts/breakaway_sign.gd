extends RefCounted
## Pfosten, Tafel und Schrift bewegen sich als eine Einheit. Alle Streckenmaße in Metern.
const S = 10.5
const G = 9.81
const RELEASE = 7.0
var foot: Vector3
var axis: Vector3
var pivot_height: float
var top: float
var mass: float
var meshes = []
var nodes = []
var fallen = false
var resting = false
var flying = false
var settling = false
var center: Vector3
var velocity: Vector3
var angle: float
var spin: float
var elapsed: float

func _init(base, width_axis, height, weight):
	foot = base
	axis = width_axis.normalized()
	top = height
	pivot_height = height*.59
	mass = weight

func post(course, base):
	var p = Vector2(base.x,base.z)
	course.signs[p] = self
	course.add_obstacle(Vector3(p.x,p.y,.065*S),top*S)

func attach_node(node):
	nodes.append([node,node.transform])

func attach_instance(batch,index,pose):
	meshes.append([batch,index,pose])

func write_pose(delta):
	for part in meshes: part[0].set_instance_transform(part[1],delta*part[2])
	for part in nodes: part[0].transform = delta*part[1]

func reset():
	if fallen: write_pose(Transform3D.IDENTITY)
	fallen = false
	resting = false

func hit(car,point,normal):
	if fallen: return
	var n = -normal.rotated(car.heading)
	var arm = point.rotated(car.heading)
	var v = Vector2(car.vx,car.vy)/S+Vector2(-arm.y,arm.x)*car.yaw_rate
	var speed = v.dot(n)
	if speed<=0.: return
	car.damage.contact(car,point,normal,1./mass)
	fallen = true
	elapsed = 0.
	angle = 0.
	var impulse = v*.22+n*speed*.78
	var travel = Vector3(impulse.x,0,impulse.y)
	if axis.cross(Vector3.UP).dot(travel)<0: axis = -axis
	settling = false
	flying = speed>RELEASE
	center = foot+Vector3.UP*pivot_height*S
	velocity = travel*.65+Vector3.UP*minf(10.,(speed-RELEASE)*.38)
	spin = clampf(1.7+speed/pivot_height*.72,2.,22.)

func advance(course,dt):
	if not fallen or resting: return
	elapsed += dt
	if settling:
		var flat = PI*.5+roundf((angle-PI*.5)/PI)*PI
		angle = move_toward(angle,flat,dt*6.)
		resting = is_equal_approx(angle,flat)
	elif not flying:
		# Bei langsamem Kontakt knickt der Fuß um und bleibt am Boden.
		spin += G*sin(angle)*dt/pivot_height
		angle = minf(PI*.5,angle+dt*spin)
		var rot = Basis(axis,angle)
		center = foot+rot.y*pivot_height*S
		if angle>=PI*.5: resting = true
	else:
		velocity.y -= G*dt
		velocity *= exp(-.32*dt)
		center += velocity*dt*S
		angle += spin*dt
		spin *= exp(-.55*dt)
	var rotation = Basis(axis,angle)
	if flying or settling or resting:
		# Beide Enden gegen das tatsächliche Gelände prüfen, auch am geneigten Bankett.
		var floor_y = -INF
		for distance in [-pivot_height,top-pivot_height]:
			var offset = rotation.y*distance*S
			var ground = course.height_at(center.x+offset.x,center.z+offset.z)
			floor_y = maxf(floor_y,ground-offset.y+.105*S)
		if center.y<=floor_y or resting or settling:
			center.y = floor_y
			if flying and velocity.y<0.:
				velocity.y = absf(velocity.y)*.19
				velocity.x *= .68
				velocity.z *= .68
				spin *= .34
				if velocity.length()<1. or elapsed>3.5:
					flying = false
					settling = true
	write_pose(Transform3D(rotation,center-rotation*(foot+Vector3.UP*pivot_height*S)))
