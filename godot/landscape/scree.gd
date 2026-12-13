extends RefCounted
## Eine Instanz beschreibt eine Fläche auf einem tatsächlich gezeichneten Dreieck.
## Der Vertexshader streut eine Gruppe gebrochener Steine baryzentrisch darauf.
const S = 10.5
const CELL = 18.0
const STONES = 20
const SHADER = preload("res://landscape/scree.gdshader")
static var cluster: ArrayMesh
var batches = {}
var rng = RandomNumberGenerator.new()

func _init():
	rng.seed = 19087

static func stone_mesh() -> ArrayMesh:
	if cluster: return cluster
	var forms = RandomNumberGenerator.new()
	forms.seed = 6281
	var surface = SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for stone in STONES:
		var count = forms.randi_range(5,7)
		var lower = PackedVector3Array()
		var upper = PackedVector3Array()
		var crown = Vector3(forms.randf_range(-0.2,0.2),forms.randf_range(0.45,0.82),0.09)
		for j in count:
			var azimuth = TAU*(j+forms.randf_range(-0.19,0.19))/count
			var edge = Vector3(cos(azimuth),0,sin(azimuth))*forms.randf_range(0.76,1.14)
			lower.append(edge-Vector3.UP*0.17)
			upper.append(edge*forms.randf_range(0.51,0.88)+Vector3.UP*forms.randf_range(0.17,0.46))
		for j in count:
			var k = (j+1)%count
			for p in [lower[j],lower[k],upper[j],lower[k],upper[k],upper[j],upper[j],upper[k],crown,lower[k],lower[j],Vector3.DOWN*0.18]:
				surface.set_uv(Vector2(stone+0.5,0))
				surface.add_vertex(p)
	surface.index()
	cluster = surface.commit()
	return cluster

## Bei überlappenden Bändern nur den außerhalb der Fahrbahn sichtbaren Rand besiedeln.
func exposed_polygon(points: Array, limit: float, sign_side: float) -> Array:
	var result = []
	var last = points.back()
	for point in points:
		var a = last.w*sign_side-limit
		var b = point.w*sign_side-limit
		if (a > 0) != (b > 0): result.append(last.lerp(point,a/(a-b)))
		if b > 0: result.append(point)
		last = point
	return result

func scatter(vertices: PackedVector3Array, indices: PackedInt32Array, shoulder: bool, uv = null, hidden_half = 0.0):
	for i in range(0,indices.size(),3):
		var a = vertices[indices[i]]
		var b = vertices[indices[i+1]]
		var c = vertices[indices[i+2]]
		if hidden_half <= 0.0:
			triangle(a,b,c,shoulder)
			continue
		var polygon = []
		for j in range(i,i+3):
			var p = vertices[indices[j]]
			polygon.append(Vector4(p.x,p.y,p.z,uv[indices[j]].x-0.5))
		for side in [-1,1]:
			var clipped = exposed_polygon(polygon,hidden_half,side)
			for k in range(1,clipped.size()-1):
				var t = clipped[0]
				var u = clipped[k]
				var v = clipped[k+1]
				triangle(Vector3(t.x,t.y,t.z),Vector3(u.x,u.y,u.z),Vector3(v.x,v.y,v.z),true)

func triangle(a: Vector3,b: Vector3,c: Vector3,shoulder: bool):
	var cross_product = (c-a).cross(b-a)
	var area = cross_product.length()/(2*S*S)
	if area < 0.0001: return
	var expected = area*(25.0 if shoulder else 17.0)/STONES
	var count = floori(expected)
	if rng.randf() < expected-count: count += 1
	if count == 0: return
	var center = (a+b+c)/(3*CELL*S)
	var cell = Vector2i(floori(center.x),floori(center.z))
	if not batches.has(cell): batches[cell] = []
	var up = cross_product.normalized()
	if up.y < 0: up = -up
	var placement = Transform3D(Basis(b-a,up,c-a),a)
	for group in count:
		batches[cell].append([placement,Color(rng.randf(),float(shoulder),0,1)])

func flush(parent: Node3D):
	var material = ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter("grain",preload("res://landscape/granit.jpg"))
	for cell in batches:
		var pieces = batches[cell]
		var mm = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = stone_mesh()
		mm.instance_count = pieces.size()
		var bounds = AABB(pieces[0][0].origin,Vector3.ZERO)
		for i in pieces.size():
			var placement = pieces[i][0] as Transform3D
			mm.set_instance_transform(i,placement)
			mm.set_instance_custom_data(i,pieces[i][1])
			for p in [placement.origin,placement.origin+placement.basis.x,placement.origin+placement.basis.z]:
				bounds = bounds.expand(p)
		mm.custom_aabb = bounds.grow(0.3*S)
		var node = MultiMeshInstance3D.new()
		node.name = "Geroell"
		node.multimesh = mm
		node.material_override = material
		node.visibility_range_end = 48*S + bounds.size.length()*0.5
		parent.add_child(node,true)
	batches.clear()
