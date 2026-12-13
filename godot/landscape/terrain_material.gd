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
		mat.set_shader_parameter("alpine",stage.meta.biome == "alpine")
		mat.set_shader_parameter("extent",Vector2(stage.meta.extent[0],stage.meta.extent[1]))
		var path = "res://stages/%s_land.jpg" % stage.id
		if ResourceLoader.exists(path):
			mat.set_shader_parameter("regional_color",load(path))
			mat.set_shader_parameter("with_map",true)
	return mat

static func road(original, paved: bool, half_width: float):
	var mat = ShaderMaterial.new()
	mat.shader = preload("res://stages/ground.gdshader")
	var source = original.get_node("Teil9" if paved else "Teil8").mesh.surface_get_material(0)
	mat.set_shader_parameter("aggregate",source.albedo_texture)
	mat.set_shader_parameter("surface_relief",ASPHALT if paved else GRAVEL)
	mat.set_shader_parameter("asphalt",paved)
	mat.set_shader_parameter("half_width",half_width)
	return mat

static func dress_circuit(track, course):
	var verge = create()
	verge.set_shader_parameter("verge",true)
	verge.set_shader_parameter("half_width",course.data.roadWidth/(2*10.5))
	verge.set_shader_parameter("ribbon_width",(course.data.roadWidth+2*course.data.vergeWidth)/10.5)
	var shoulder = track.get_node("Teil7")
	shoulder.material_override = verge
	# Das Bankett liegt als dünnes Band über dem schattenwerfenden Gelände.
	# Seine offene Außenkante würde einen dunklen Streifen auf dieselbe Wiese werfen.
	shoulder.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var materials = {}
	for pair in [[8,GRAVEL],[9,ASPHALT]]:
		var source = track.get_node("Teil%d" % pair[0]).mesh.surface_get_material(0)
		var mat
		if pair[0] == 8:
			mat = road(track,false,course.data.roadWidth/(2*10.5))
			mat.set_shader_parameter("normalized_ribbon",true)
		else:
			mat = source.duplicate()
			mat.ao_enabled = true
			mat.ao_texture = pair[1]
			mat.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
			mat.roughness_texture = pair[1]
			mat.heightmap_texture = pair[1]
		materials[source] = mat
	for part in track.get_children():
		if part is MeshInstance3D and part.mesh and part.mesh.get_surface_count() == 1:
			var source = part.mesh.surface_get_material(0)
			if materials.has(source): part.material_override = materials[source]
