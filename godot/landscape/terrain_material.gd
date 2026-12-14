extends RefCounted
const GRAVEL = preload("res://landscape/schotter_relief.png")
const ASPHALT = preload("res://landscape/asphalt_relief.png")
const VERGE = preload("res://landscape/bankett_relief.png")

static func create(stage = null):
	var mat = ShaderMaterial.new()
	mat.shader = preload("res://landscape/countryside.gdshader")
	mat.set_shader_parameter("stone_tile",preload("res://landscape/granit.jpg"))
	mat.set_shader_parameter("meadow_tile",preload("res://landscape/trockenrasen.jpg"))
	mat.set_shader_parameter("soil_tile",preload("res://landscape/waldboden.jpg"))
	mat.set_shader_parameter("shoulder_relief",VERGE)
	mat.set_shader_parameter("relief_tile",preload("res://landscape/bodenrelief.png"))
	mat.set_shader_parameter("woodland",stage == null)
	if stage:
		if stage.meta.biome == "eifel":
			mat.set_shader_parameter("woodland",true)
			mat.set_shader_parameter("farmland",true)
			mat.set_shader_parameter("village",Vector2(stage.meta.asphalt_segments[0],stage.meta.asphalt_segments[1])*5.0)
		mat.set_shader_parameter("alpine",stage.meta.biome == "alpine")
		mat.set_shader_parameter("extent",Vector2(stage.meta.extent[0],stage.meta.extent[1]))
		var path = "res://stages/%s_land.jpg" % stage.id
		if ResourceLoader.exists(path):
			mat.set_shader_parameter("regional_color",load(path))
			mat.set_shader_parameter("with_map",true)
	return mat

static func bind_road(mat, original, half_width: float):
	mat.set_shader_parameter("aggregate",original.get_node("Teil8").mesh.surface_get_material(0).albedo_texture)
	mat.set_shader_parameter("paved_tile",original.get_node("Teil9").mesh.surface_get_material(0).albedo_texture)
	mat.set_shader_parameter("surface_relief",GRAVEL)
	mat.set_shader_parameter("paved_relief",ASPHALT)
	mat.set_shader_parameter("shoulder_relief",VERGE)
	mat.set_shader_parameter("half_width",half_width)

static func road(original, paved: bool, half_width: float):
	var mat = ShaderMaterial.new()
	mat.shader = preload("res://stages/ground.gdshader")
	bind_road(mat,original,half_width)
	mat.set_shader_parameter("asphalt",paved)
	return mat

static func integrated(original, half_width: float, woodland: bool):
	var mat = create()
	bind_road(mat,original,half_width)
	mat.set_shader_parameter("roadbed",true)
	mat.set_shader_parameter("woodland",woodland)
	mat.set_shader_parameter("markings",woodland)
	return mat

static func dress_circuit(track, course):
	var line = PackedVector2Array()
	for p in course.points: line.append(p/10.5)
	var half = course.data.roadWidth/21.0
	var bed = preload("res://landscape/roadbed.gd").new(line,course.data.asphalt,half,course.data.vergeWidth/10.5)
	var floor_node = track.get_node("Teil2")
	var arrays = floor_node.mesh.surface_get_arrays(0)
	var vertices = arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var normals = arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array
	# Das alte Bodengitter war unter der Straße abgesenkt. Fahrhöhe und Gelände wieder vereinen.
	for i in vertices.size():
		var v = vertices[i]
		var ground = course.ground_at(v.x,v.z)
		vertices[i].y = ground.y
		var slope = course.gradient(v.x,v.z)
		normals[i] = Vector3(-slope.x,1,-slope.y).normalized()
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	floor_node.mesh = bed.dress(arrays,integrated(track,half,true))
	for i in range(7,13): track.get_node("Teil%d" % i).hide()
	bed.scree.flush(track)
