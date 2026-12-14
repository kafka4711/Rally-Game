extends RefCounted
const Woods = preload("res://landscape/woodland.gd")
const Farm = preload("res://stages/eifel/farm.gd")
const S = 10.5
var world
var course
var rng

func build(landscape):
	world = landscape
	course = world.course
	rng = world.rng
	var farm = Farm.new()
	world.lamp_material = farm.material
	for i in 4: world.meshes["farm%d"%i] = farm.house(i)
	world.meshes.chapel = farm.chapel()
	world.meshes.fence = farm.fence()
	world.meshes.wall = farm.wall()
	world.meshes.lantern = farm.lantern()
	world.meshes.signpost = farm.signpost()
	world.meshes.bale = farm.bale()
	world.meshes.wheat = wheat()
	village()
	for i in course.points.size():
		if world.loading_feedback.is_valid(): await world.report_build("Höfe und Fluren",i)
		var m = i*5
		if course.data.asphalt[i]: continue
		var woods = (m>=1410 and m<1950) or (m>=3530 and m<3890)
		for side in [-1,1]:
			for k in 3:
				var p = foot(m+k*1.67,side*rng.randf_range(4.32,4.76))
				world.part("blades",p,Vector3(1.,rng.randf_range(.66,1.12),1.),Basis(Vector3.UP,rng.randf()*TAU))
				if rng.randf()<.26: world.part("herbs",p,Vector3.ONE*.76,Basis(Vector3.UP,rng.randf()*TAU))
			if woods:
				forest(m,side)
			elif m<810 or m>=1170:
				field(m,side)
	# Einzelne Baumreihen markieren die Feldgrenzen und die bewaldeten Höhenzüge.
	for i in range(0,course.points.size(),6):
		for side in [-1,1]:
			for j in 7:
				var p = foot(i*5,side*rng.randf_range(135,226))+Vector3(rng.randf_range(-32,32),0,rng.randf_range(-32,32))*S
				if course.nearest(p.x,p.z).y < 95*S: continue
				p.y = course.height_at(p.x,p.z)
				tree(p,rng.randf_range(9.,19.))

func heading(m):
	return course.direction(floori(m/5.))

func foot(m,d):
	m = fposmod(m,course.meta.length_m)
	var i = floori(m/5.)
	var tangent = Vector2.from_angle(heading(m))
	var p = course.points[i]+(tangent*(m-i*5)+Vector2(-tangent.y,tangent.x)*d)*S
	return world.ground_pos(p)

func solid(pos,radius,height):
	course.add_obstacle(Vector3(pos.x,pos.z,radius*S),height*S)

func building(m,d,style,turn = 0.):
	var pos = foot(m,d)
	var rot = Basis(Vector3.UP,-heading(m)+(PI if d>0 else 0)+turn)
	world.part("chapel" if style==4 else "farm%d"%style,pos,Vector3.ONE,rot)
	# Ketten überlappender Kreise folgen den Fassaden, einschließlich der Giebelseiten.
	var width = Farm.WIDTHS[style]
	var depth = Farm.DEPTHS[style]
	for side in [-1,1]:
		for i in int(width):
			solid(pos+(rot.x*(i+.5-width*.5)+rot.z*side*(depth*.5-.53))*S,.59,6.)
		for i in range(1,int(depth)-1):
			solid(pos+(rot.z*(i+.5-depth*.5)+rot.x*side*(width*.5-.53))*S,.59,6.)
	if style==4: solid(pos+rot.x*6.7*S,2.54,16.)

func village():
	for entry in [[845,-13,3],[863,9,0],[872,-10,1],[884,11,3],[896,-9,2],
			[908,9,1],[922,-12,0],[947,-16,4],[964,10,2],[976,-8.6,1],
			[988,8.5,0],[996,-10,2],[1008,10,3],[1017,-11,0],[1030,10,1],
			[1051,14,2],[1072,-10,3],[1080,9,0],[1094,-8,1],[1106,12,2],
			[1121,-13,3],[1134,12,3],[883,-30,3],[965,33,1],[1000,34,2],
			[995,-33,3],[1102,33,3]]:
		building(entry[0],entry[1],entry[2],rng.randf_range(-.08,.08))
	for entry in [[852,6],[885,-6],[909,-7],[934,9],[960,-6],[1015,6],
			[1042,-8],[1070,7],[1104,-7],[1120,8],[1145,-8]]:
		tree(foot(entry[0],entry[1]),rng.randf_range(7.,11.),"birke")
	for entry in [[812,1,16],[863,-1,7],[890,1,5],[979,1,6],[1094,1,6],[1127,-1,18]]:
		fence(entry[0],entry[1],entry[2])
	for entry in [[830,-1,7],[874,1,7],[902,-1,5],[926,-1,13],[946,1,6],
			[975,1,4],[1001,-1,5],[1024,1,7],[1058,-1,6],[1099,1,5],[1114,-1,7]]:
		fence(entry[0],entry[1],entry[2],true)
	for m in range(832,1150,5):
		for side in [-1,1]:
			var p = foot(m,side*rng.randf_range(19.,26.))
			if course.nearest(p.x,p.z).y > 17.*S:
				tree(p,rng.randf_range(8.,16.),"birke")
			if rng.randf()<.5:
				world.part("shrub",foot(m,side*4.79),Vector3.ONE*rng.randf_range(.8,1.72))
	for m in range(845,1145,34):
		var p = foot(m,3.67 if m%68<34 else -3.67)
		world.part("lantern",p,Vector3.ONE)
		solid(p,.1,4.)
		var light = OmniLight3D.new()
		light.position = p+Vector3.UP*4.1*S
		light.light_color = Color("ffbe77")
		light.light_energy = 1.7
		light.omni_range = 7.2*S
		light.distance_fade_enabled = true
		light.distance_fade_begin = 64*S
		light.distance_fade_length = 24*S
		light.visible = false
		world.add_child(light)
		world.lamps.append(light)
	preload("res://stages/eifel/signs.gd").new().install(self)

func fence(m,side,count,stone = false):
	var offset = side*(4.27 if stone else 5.15)
	for j in count:
		var s = m+j*2.5
		var a = foot(s,offset)
		var b = foot(s+2.5,offset)
		var x = a.direction_to(b)
		var z = x.cross(Vector3.UP).normalized()
		world.part("wall" if stone else "fence",(a+b)*.5,Vector3(a.distance_to(b)/(S*2.5),1,1),Basis(x,z.cross(x),z))
		if stone:
			for k in 5: solid(a.lerp(b,k*.2),.27,1.04)
			var bush = foot(s+1.,offset+side*.96)
			world.part("shrub",bush,Vector3.ONE*rng.randf_range(1.34,2.17),Basis(Vector3.UP,rng.randf()*TAU))
			world.part("blades",bush,Vector3.ONE*.92)
		else: solid(a,.09,1.15)

func tree(p,h,kind = ""):
	if kind=="": kind = ["birke","fichte","kiefer"][rng.randi_range(0,2)]
	Woods.plant(world,kind,p,Vector3.ONE*h,rng.randf()*TAU)

func forest(m,side):
	for j in 14:
		var p = foot(m+rng.randf()*5.,side*rng.randf_range(5.5,85.))
		if course.nearest(p.x,p.z).y<5.2*S: continue
		tree(p,rng.randf_range(8.,20.),"fichte" if rng.randf()<.45 else "")
	for j in 5:
		var p = foot(m+rng.randf()*5.,side*rng.randf_range(5.6,14.))
		world.part("shrub",p,Vector3.ONE*rng.randf_range(1.1,2.8),Basis(Vector3.UP,rng.randf()*TAU))
		world.part("meadow",p,Vector3.ONE*1.55)

func field(m,side):
	var station = m+(123 if side<0 else 0)
	if station%160<6:
		for j in 17:
			var p = foot(m+rng.randf()*2,side*(7.+j*2.8))
			if j%5==1: tree(p,rng.randf_range(6.,12.),"birke")
			world.part("shrub",p,Vector3.ONE*rng.randf_range(2.,3.7),Basis(Vector3.UP,rng.randf()*TAU))
	var crop = int(station/160)%3
	if crop==0:
		for j in 10:
			var p = foot(m+2.5,side*(7.6+j*3.92+rng.randf_range(-.31,.31)))
			if course.nearest(p.x,p.z).y < 6.3*S: continue
			var ground = course.ground_at(p.x,p.z)
			var x = Basis(Vector3.UP,-heading(m)).x
			var y = Vector3(-ground.x,1.,-ground.z).normalized()
			var z = x.cross(y).normalized()
			world.part("wheat",p,Vector3(1.,rng.randf_range(.9,1.14),1.),Basis(y.cross(z),y,z))
	elif crop==2 and m%20==0:
		for j in 2:
			var p = foot(m+rng.randf_range(0.,6.),side*rng.randf_range(8.,37.))
			if course.nearest(p.x,p.z).y<7.*S: continue
			world.part("bale",p+Vector3.UP*.76*S,Vector3.ONE,Basis(Vector3.UP,rng.randf()*TAU))
			solid(p,.76,1.55)
	if m in [185,525,1240,2100,2650,3270,4100,4630] and side==1: fence(m,side,25)

func wheat():
	var mat = ShaderMaterial.new()
	mat.shader = preload("res://stages/eifel/wheat.gdshader")
	mat.set_shader_parameter("heads",preload("res://stages/eifel/aehren.png"))
	var patch = SurfaceTool.new()
	patch.begin(Mesh.PRIMITIVE_TRIANGLES)
	patch.set_material(mat)
	patch.set_normal(Vector3.UP)
	for j in 12:
		var crosswise = j>=7
		var axis = Vector3.BACK if crosswise else Vector3.RIGHT
		var half = 2.12 if crosswise else 2.68
		var base = axis.cross(Vector3.UP)*((j-9)*.95 if crosswise else (j-3)*.59)
		axis = axis.rotated(Vector3.UP,rng.randf_range(-.15,.15))
		var shift = rng.randf()
		for uv in [Vector2.ZERO,Vector2.ONE,Vector2.RIGHT,Vector2.ZERO,Vector2.DOWN,Vector2.ONE]:
			patch.set_uv(Vector2(uv.x*half+shift,uv.y))
			patch.add_vertex(base+axis*((uv.x*2.-1.)*half)+Vector3.UP*(uv.y*1.16-.12))
	return patch.commit()
