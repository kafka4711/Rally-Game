extends RefCounted
## Baumhöhe eins. Die Geometrie und die Fernansichten verwenden dieselben Zweig- und Rindentexturen.
const FORMS = ["fichte","kiefer","birke"]
const SEED = 4139
const VIEWS = 8
const FRAME = 1.16
const MID_HEIGHT = 0.50
const SPRAYS = preload("res://landscape/zweige.png")

static func ring(s, base, tip, lower, upper, sides):
	var axis = (tip-base).normalized()
	var along = axis.cross(Vector3.BACK).normalized()
	var across = along.cross(axis)
	for i in sides:
		var a = TAU*i/sides
		var b = TAU*(i+1)/sides
		var n = along*cos(a)+across*sin(a)
		var m = along*cos(b)+across*sin(b)
		var u = float(i)/sides
		var v = float(i+1)/sides
		for point in [[base+n*lower,n,u,0],[tip+n*upper,n,u,2],[base+m*lower,m,v,0],
			[base+m*lower,m,v,0],[tip+n*upper,n,u,2],[tip+m*upper,m,v,2]]:
			s.set_normal(point[1])
			s.set_uv(Vector2(point[2],point[3]))
			s.add_vertex(point[0])

## Die Normalen folgen der Wölbung des Zweigbüschels und dem Außenrand der Krone.
static func spray(s, base, tip, width, bank, panel, shade, droop):
	var side = (tip-base).cross(Vector3.UP).normalized()
	var radial = Vector3(tip.x,0,tip.z).normalized()
	side = (side+Vector3.UP*bank).normalized()
	var middle = base.lerp(tip,0.53)+Vector3.UP*droop
	var rows = [base,middle,tip]
	var widths = [0.57,1.0,0.82]
	for row in 2:
		for col in 2:
			for ij in [[0,0],[1,0],[0,1],[0,1],[1,0],[1,1]]:
				var j = row+ij[1]
				var k = col+ij[0]-1
				var offset = width*widths[j]
				var normal = (Vector3.UP*(0.78-j*0.16)+radial*(0.37+j*0.18)+side*k*0.72).normalized()
				s.set_normal(normal)
				s.set_uv(Vector2((panel%2+0.5+k*0.49)*0.5,(floori(panel/2.0)+0.99-j*0.49)/3.0))
				var light = shade*(0.64+0.18*j+0.04*absf(k))
				s.set_color(Color(light,light,light,1.0))
				s.add_vertex(rows[j]+k*offset*side-Vector3.UP*absf(k)*offset*0.46)

static func tree(kind, original):
	var rng = RandomNumberGenerator.new()
	var species = FORMS.find(kind)
	rng.seed = SEED+species
	var birch = kind == "birke"
	var pine = kind == "kiefer"
	var wood = SurfaceTool.new()
	var needles = SurfaceTool.new()
	wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	needles.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lean = Vector3(rng.randf_range(-0.05,0.05),0,rng.randf_range(-0.04,0.04))
	var bend = Vector3(0.018,0,-0.012) if pine or birch else Vector3(0.004,0,0.004)
	var last = Vector3.DOWN*0.038
	var radius = 0.024
	# Wurzelanlauf, langsam auslaufende Stammverjüngung und ein schlanker Wipfel.
	for level in [0.047,0.22,0.44,0.65,0.83,1.0]:
		var next = Vector3.UP*level+lean*level*level+bend*sin(level*TAU)
		var r = 0.0007+0.018*pow(1.0-level,0.86)
		ring(wood,last,next,radius,r,9)
		last = next
		radius = r
	# Abgestorbene untere Äste brechen in unterschiedlicher Entfernung vom Stamm.
	for i in (4 if species==0 else 12):
		var h = rng.randf_range(0.11,0.42 if pine else 0.28)
		var origin = Vector3.UP*h+lean*h*h+bend*sin(h*TAU)
		var axis = Vector3(cos(i*2.39),rng.randf_range(-0.27,0.67),sin(i*2.39))
		var stub = origin+axis*rng.randf_range(0.025,0.091)
		ring(wood,origin,stub,0.004,0.0014,4)
		ring(wood,stub,stub+axis.rotated(Vector3.UP,0.6)*0.03+Vector3.UP*0.012,0.0014,0.0002,3)
	var base_height = [0.155,0.35,0.235][species]
	var limbs = [117,54,49][species]
	for i in limbs:
		var t = float(i)/limbs
		var level = lerpf(base_height,0.985,t)+rng.randf_range(-0.014,0.014)
		var angle = i*2.39996+rng.randf_range(-0.32,0.32)
		var axis = Vector3(cos(angle),0,sin(angle))
		var root = Vector3.UP*level+lean*level*level+bend*sin(level*TAU)
		var span = (0.025+0.195*pow(1-t,0.74))*rng.randf_range(0.72,1.19)
		span *= 0.98+0.115*sin(angle*3.0+level*5.0)
		if birch or pine: span *= 0.56+0.74*sin(PI*pow(t,0.72))
		var rise = span*([lerpf(-0.31,0.31,t),0.50,0.87][species]+rng.randf_range(-0.24,0.20))
		var elbow = root+axis*span*0.53+Vector3.UP*(rise*0.72-span*0.085)
		var end = root+axis*span+Vector3.UP*rise
		ring(wood,root,elbow,0.001+span*0.017,0.0017,4)
		ring(wood,elbow,end,0.0017,0.0004,3)
		var shade = rng.randf_range(0.68,1.07)*(0.72+0.34*t)
		var panel = species*2+i%2
		if pine or birch:
			# Astquirle mit einzelnen Endbüscheln und hängenden Birkenreisern.
			for twig in 5:
				var u = 0.12+twig*0.20
				var fork = axis.rotated(Vector3.UP,(-1 if twig%2 else 1)*rng.randf_range(0.51,1.35))
				var start = elbow.lerp(end,u)
				var extent = span*rng.randf_range(0.41,0.69)
				var joint = start+(fork+Vector3.UP*rng.randf_range(0.33,0.85))*extent*0.61
				ring(wood,start,joint,0.0017,0.0006,3)
				var w = extent*rng.randf_range(0.47,0.71)
				var tip = joint+fork*extent*0.63+Vector3.UP*extent*rng.randf_range(-0.31,0.42)
				spray(needles,start,tip,w,rng.randf_range(-0.88,0.88),panel,shade,extent*0.18)
				var down = rng.randf_range(0.52,1.20) if birch else rng.randf_range(0.13,0.52)
				var fringe = joint+(fork*0.58-Vector3.UP*down)*extent
				spray(needles,joint,fringe,w*0.72,0.72 if twig%2 else -0.72,panel,shade*1.08,extent*0.15)
			continue
		var width = span*0.32
		spray(needles,root.lerp(elbow,0.48),end+axis*span*0.13,width,rng.randf_range(-0.7,0.7),panel,shade,-span*0.058)
		for sign_side in [-1,1]:
			var fork = axis.rotated(Vector3.UP,sign_side*rng.randf_range(0.48,1.02))
			var origin = root.lerp(elbow,rng.randf_range(0.65,1.0))
			var fall = rng.randf_range(-0.47,0.05)
			var tip = origin+fork*span*rng.randf_range(0.48,0.81)+Vector3.UP*span*fall
			spray(needles,origin,tip,width*0.84,sign_side*rng.randf_range(0.48,1.68),panel,shade,span*0.09)
			if i%5!=0:
				var outer = elbow.lerp(end,0.58)
				var fringe = outer+fork*span*0.38+Vector3.DOWN*span*0.39
				spray(needles,outer,fringe,width*0.54,-sign_side*1.12,panel,shade*1.08,span*0.045)
	var trunk_material = original.get_node("Teil32" if birch else "Teil30").multimesh.mesh.surface_get_material(0).duplicate()
	trunk_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	wood.set_material(trunk_material)
	var foliage = StandardMaterial3D.new()
	foliage.albedo_texture = SPRAYS
	foliage.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	foliage.vertex_color_use_as_albedo = true
	foliage.alpha_scissor_threshold = 0.32
	foliage.roughness = 0.91
	foliage.metallic_specular = 0.11
	needles.set_material(foliage)
	wood.index()
	needles.index()
	var mesh = wood.commit()
	needles.commit(mesh)
	return mesh
