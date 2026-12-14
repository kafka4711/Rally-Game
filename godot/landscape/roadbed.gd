extends RefCounted
## Querabstand, Station und Belag werden auf den vorhandenen Geländedreiecken interpoliert.
## Dasselbe Abstandsband begrenzt die Verteilung der Steine auf diesen Dreiecken.
const S = 10.5
const CELL = 14.0
const Scree = preload("res://landscape/scree.gd")
var half_width: float
var verge: float
var cells = {}
var segments = []
var scree = Scree.new()

func _init(line: PackedVector2Array, paved: Array, half: float, bank_width: float):
	half_width = half
	verge = bank_width
	var station = 0.0
	var margin = Vector2.ONE*(half+bank_width+5.0)
	for i in line.size():
		var a = line[i]
		var b = line[(i+1)%line.size()]
		var span = b-a
		var length_m = span.length()
		if length_m < 0.001: continue
		var segment = segments.size()
		segments.append([a,span/length_m,length_m,station,float(not paved.is_empty() and paved[i])])
		station += length_m
		var low = Vector2i(((a.min(b)-margin)/CELL).floor())
		var high = Vector2i(((a.max(b)+margin)/CELL).floor())
		for x in range(low.x,high.x+1):
			for y in range(low.y,high.y+1):
				var key = Vector2i(x,y)
				if not cells.has(key): cells[key] = []
				cells[key].append(segment)

func coordinates(p: Vector2) -> Vector4:
	var best = INF
	var result = Vector4(0,0,half_width+verge+6,0)
	for index in cells.get(Vector2i((p/CELL).floor()),[]):
		var seg = segments[index]
		var offset = p-seg[0]
		var along = clampf(offset.dot(seg[1]),0,seg[2])
		var delta = offset-seg[1]*along
		var d2 = delta.length_squared()
		if d2 >= best: continue
		best = d2
		result = Vector4(seg[1].cross(delta),seg[3]+along,sqrt(d2),seg[4])
	return result

func dress(arrays: Array, material: ShaderMaterial) -> ArrayMesh:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var uv = PackedVector2Array()
	var info = PackedVector2Array()
	uv.resize(vertices.size())
	info.resize(vertices.size())
	for i in vertices.size():
		var v = vertices[i]
		var point = coordinates(Vector2(v.x,v.z)/S)
		uv[i] = Vector2(point.x,point.y)
		info[i] = Vector2(point.z,point.w)
	for i in range(0,indices.size(),3):
		var a = info[indices[i]]
		var b = info[indices[i+1]]
		var c = info[indices[i+2]]
		if minf(a.x,minf(b.x,c.x)) >= half_width+verge: continue
		var face = []
		for j in range(i,i+3):
			var k = indices[j]
			var v = vertices[k]
			face.append(Vector4(v.x,v.y,v.z,info[k].x))
		var bank = scree.exposed_polygon(face,half_width,1)
		if not bank.is_empty(): scatter_face(scree.exposed_polygon(bank,-(half_width+verge),-1),true)
		if maxf(a.y,maxf(b.y,c.y)) < 0.5: scatter_face(scree.exposed_polygon(face,-half_width,-1),false)
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = info
	var mesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	mesh.surface_set_material(0,material)
	return mesh

func scatter_face(poly: Array, bank: bool):
	for i in range(1,poly.size()-1):
		var a = poly[0]
		var b = poly[i]
		var c = poly[i+1]
		scree.triangle(Vector3(a.x,a.y,a.z),Vector3(b.x,b.y,b.z),Vector3(c.x,c.y,c.z),bank)
