extends RefCounted

static func ring_mesh(vertices, columns, colors):
	var indices = PackedInt32Array()
	for row in range(vertices.size()/columns-1):
		for col in columns:
			var a = row*columns+col
			var b = row*columns+(col+1)%columns
			indices.append_array(PackedInt32Array([a,a+columns,b,b,a+columns,b+columns]))
	var normals = PackedVector3Array()
	normals.resize(vertices.size())
	for i in range(0,indices.size(),3):
		var a = indices[i]
		var b = indices[i+1]
		var c = indices[i+2]
		var normal = (vertices[c]-vertices[a]).cross(vertices[b]-vertices[a])
		for j in [a,b,c]: normals[j] += normal
	for i in normals.size(): normals[i] = normals[i].normalized()
	var arrays = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var mat = StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	mat.metallic_specular = 0.05
	mesh.surface_set_material(0,mat)
	var node = MeshInstance3D.new()
	node.mesh = mesh
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node

static func stage(course):
	var path = "res://stages/%s_horizon.json" % course.id
	if not ResourceLoader.exists(path): return null
	var data = load(path).data
	var vertices = course.unpack(data.xyz).to_vector3_array()
	var colors = PackedColorArray()
	var alpine = course.meta.biome == "alpine"
	for i in vertices.size():
		var p = vertices[i]
		var color = Color("526945") if course.meta.biome == "eifel" else Color("a69777")
		if alpine:
			color = Color("526655").lerp(Color("958b83"),smoothstep(3240,3640,p.y))
		colors.append(color)
		vertices[i] = p*course.SCALE
	return ring_mesh(vertices,int(data.columns),colors)

static func circuit(course):
	var vertices = PackedVector3Array()
	var colors = PackedColorArray()
	var noise = FastNoiseLite.new()
	noise.seed = 4207
	noise.frequency = 0.0007
	noise.fractal_octaves = 5
	var center = Vector2(course.data.width,course.data.height)*0.5
	var inner = center.length()+350
	var columns = 240
	for row in 34:
		var t = row/33.0
		for col in columns:
			var axis = Vector2.from_angle(TAU*col/columns)
			var p = center + axis*(inner+row*118)
			var relief = noise.get_noise_2d(p.x,p.y)
			var massif = 1.0-absf(noise.get_noise_2d(p.x*0.49,p.y*0.49))
			var height = maxf(0,massif*massif*1180+relief*1050-360)*smoothstep(0.0,0.42,t)
			vertices.append(Vector3(p.x,height-24,p.y))
			var color = Color("465c50").lerp(Color("818780"),smoothstep(220,670,height))
			colors.append(color.lerp(Color("c3cbc6"),smoothstep(650,970,height+relief*180)))
	return ring_mesh(vertices,columns,colors)
