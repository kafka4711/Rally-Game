extends MultiMeshInstance3D
## Acht leicht durchhängende Stoffbahnen mit eingefasstem Rand und gemeinsamem Griff.
const COLORS = ["bd3342","ecb21e","165287","245855","272c3e","a95c32"]
const HANDLE = Vector3(.38,1.22,.218)
const CROWN = Vector3(.04,2.29,.02)
const PANELS = 8

static func cloth(a,t,r):
	var angle = TAU*(a+t)/PANELS
	var scallop = sin(PI*t)
	var radius = .72*r*(1.0-.056*scallop)
	return CROWN+Vector3(cos(angle)*radius,-.315*r*r-.032*scallop*r,sin(angle)*radius)

static func triangle(st,a,b,c,color):
	var n = (c-a).cross(b-a).normalized()
	st.set_normal(n)
	st.set_color(color)
	for v in [a,b,c]: st.add_vertex(v)

static func shaft(st,start,end,radius):
	var axis = (end-start).normalized()
	var x = axis.cross(Vector3.RIGHT).normalized()
	var z = axis.cross(x)
	for j in 8:
		var l = (x*cos(TAU*j/8)+z*sin(TAU*j/8))*radius
		var r = l.rotated(axis,TAU/8)
		var dark = Color(.075,.085,.098)
		triangle(st,start+l,start+r,end+l,dark)
		triangle(st,start+r,end+r,end+l,dark)

static func canopy():
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for a in PANELS:
		for j in 5:
			var t = j/5.0
			var u = (j+1)/5.0
			for r in 6:
				var lo = r*.19
				var hi = minf(1,lo+.19)
				var tint = Color.WHITE if a%2==0 else Color(.77,.77,.77)
				if r==5: tint = Color(.31,.31,.31)
				var v = cloth(a,t,lo)
				var w = cloth(a,u,lo)
				var b = cloth(a,t,hi)
				var c = cloth(a,u,hi)
				triangle(st,v,b,c,tint)
				if r>0: triangle(st,v,c,w,tint)
		for j in 5: shaft(st,cloth(a,0,j*.2),cloth(a,0,(j+1)*.2),.005)
	shaft(st,HANDLE-Vector3.UP*.13,CROWN+Vector3.UP*.055,.013)
	shaft(st,HANDLE-Vector3.UP*.12,HANDLE+Vector3.UP*.04,.025)
	var mat = StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = .41
	st.set_material(mat)
	return st.commit()

func _init(people):
	var chosen = []
	for p in people:
		if p.has("road") or p.outfit%3!=0: continue
		if chosen.any(func(other): return p.start.distance_squared_to(other.start)<pow(1.48*10.5,2)): continue
		p.umbrella = chosen.size()
		chosen.append(p)
	var mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = canopy()
	mm.instance_count = chosen.size()
	for i in chosen.size():
		mm.set_instance_color(i,Color(COLORS[(chosen[i].outfit/3)%COLORS.size()]).srgb_to_linear())
	multimesh = mm
