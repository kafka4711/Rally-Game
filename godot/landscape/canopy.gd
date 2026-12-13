extends RefCounted
## Baumhöhe eins. Die Geometrie und die Fernansichten verwenden dieselben Zweig- und Rindentexturen.
const FORMS = ["fichte","kiefer","birke"]
const SEED = 4139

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

static func spray(s, base, tip, width, bank, panel, shade):
	var side = (tip-base).cross(Vector3.UP).normalized()
	side.y = bank
	var middle = base.lerp(tip,0.54)-Vector3.UP*width*0.28
	var rows = [base,middle,tip]
	var widths = [0.39,1.0,0.45]
	for row in 2:
		for col in 2:
			for ij in [[0,0],[1,0],[0,1],[0,1],[1,0],[1,1]]:
				var j = row+ij[1]
				var k = col+ij[0]-1
				var offset = width*widths[j]
				var normal = (Vector3.UP+side*k*0.45).normalized()
				s.set_normal(normal)
				s.set_uv(Vector2((panel+(k+1)*0.5)*0.5,1.0-j*0.5))
				s.set_color(Color.WHITE*shade)
				s.add_vertex(rows[j]+k*offset*side-Vector3.UP*absf(k)*offset*0.4)

static func tree(kind, original):
	var rng = RandomNumberGenerator.new()
	rng.seed = SEED+FORMS.find(kind)
	var birch = kind == "birke"
	var pine = kind == "kiefer"
	var wood = SurfaceTool.new()
	var needles = SurfaceTool.new()
	wood.begin(Mesh.PRIMITIVE_TRIANGLES)
	needles.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lean = Vector3(rng.randf_range(-0.06,0.06),0,rng.randf_range(-0.05,0.05))
	ring(wood,Vector3.DOWN*0.025,Vector3.UP*0.48+lean*0.2,0.019,0.012,8)
	ring(wood,Vector3.UP*0.48+lean*0.2,Vector3.UP+lean,0.012,0.0012,7)
	var base_height = 0.26 if birch else (0.46 if pine else 0.12)
	var limbs = 46 if birch else (56 if pine else 89)
	for i in limbs:
		var t = float(i)/limbs
		var level = lerpf(base_height,0.98,t)+rng.randf_range(-0.023,0.023)
		var angle = i*2.39996+rng.randf_range(-0.25,0.25)
		var axis = Vector3(cos(angle),0,sin(angle))
		var root = Vector3.UP*level+lean*level*level
		var span = (0.04+0.24*pow(1-t,0.72))*rng.randf_range(0.74,1.18)
		if birch or pine: span *= 0.55+0.72*sin(PI*pow(t,0.65))
		var rise = span*(0.40 if birch else (0.21 if pine else -0.22))
		var elbow = root+axis*span*0.61+Vector3.UP*rise
		var end = root+axis*span+Vector3.UP*(rise+span*rng.randf_range(-0.14,0.17))
		ring(wood,root,elbow,0.002+span*0.015,0.0014,3)
		var shade = rng.randf_range(0.73,0.99)
		spray(needles,root.lerp(elbow,0.38),end,span*0.39,rng.randf_range(-0.5,0.5),i%2,shade)
		for sign_side in [-1,1]:
			var fork = axis.rotated(Vector3.UP,sign_side*rng.randf_range(0.45,0.92))
			var origin = root.lerp(elbow,rng.randf_range(0.58,0.97))
			var tip = origin+fork*span*0.76+Vector3.UP*span*(-0.39 if birch else -0.24)
			spray(needles,origin,tip,span*0.29,sign_side*0.72,i%2,shade)
	var trunk_material = original.get_node("Teil32" if birch else "Teil30").multimesh.mesh.surface_get_material(0).duplicate()
	trunk_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	wood.set_material(trunk_material)
	var foliage = original.get_node("Teil33" if birch else "Teil31").multimesh.mesh.surface_get_material(0).duplicate()
	foliage.cull_mode = BaseMaterial3D.CULL_DISABLED
	foliage.vertex_color_use_as_albedo = true
	foliage.alpha_scissor_threshold = 0.29
	needles.set_material(foliage)
	var mesh = wood.commit()
	needles.commit(mesh)
	return mesh
