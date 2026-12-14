extends Node3D
const Woods = preload("res://landscape/woodland.gd")
const TerrainMaterial = preload("res://landscape/terrain_material.gd")
const Scree = preload("res://landscape/scree.gd")
const S = 10.5
var course
var ridge
var meshes = {}
var batches = {}
var sign_parts = {}
var blade_material: ShaderMaterial
var meadow_material: ShaderMaterial
var outer_material: ShaderMaterial
var grass_batches = []
var grass_scale = 1.0
var grass_shadows = true
var tree_batches = []
var tree_slots = {}
var lamp_material: ShaderMaterial
var lamps: Array[OmniLight3D] = []
var rng = RandomNumberGenerator.new()

var loading_feedback: Callable
var next_feedback_ms = 0

func report_build(caption: String, point: int):
	if Time.get_ticks_msec() < next_feedback_ms: return
	await loading_feedback.call(caption, point, course.points.size())
	next_feedback_ms = Time.get_ticks_msec() + 40

func setup(stage, original, feedback = Callable()):
	loading_feedback = feedback
	course = stage
	rng.seed = int(stage.meta.seed)
	ground(original)
	var scree = Scree.new()
	scree.scatter(course.vertices,course.surfaces[1],true)
	if course.meta.surface != "asphalt": scree.scatter(course.vertices,course.surfaces[2],false)
	scree.flush(self)
	ridge = preload("res://landscape/ridges.gd").stage(course)
	if ridge: add_child(ridge)
	make_habitat_meshes(original)
	for style in [["post","e9e3cb"],["red","b44f38"],["dark","263634"],["steel","dadbce"]]:
		meshes[style[0]] = BoxMesh.new()
		meshes[style[0]].material = material(style[1])
	if stage.meta.biome == "eifel":
		await preload("res://stages/eifel/countryside.gd").new().build(self)
	else:
		await populate()
		await roadside_cover()
		if stage.meta.biome == "alpine":
			await Woods.stands(self)
			await talus_fields()
		else: await steppe_meadows()
		await Woods.meadow(self)
	gate(0,"START" if course.open_stage else "START / ZIEL")
	if course.open_stage: gate(course.points.size()-1,"ZIEL")
	for landmark in stage.meta.landmarks:
		if landmark[0] == "wind": turbine(Vector2(landmark[1],landmark[2])*S)
	flush()
	loading_feedback = Callable()

func set_dusk(enabled):
	if lamp_material: lamp_material.set_shader_parameter("dusk",enabled)
	for lamp in lamps: lamp.visible = enabled

func material(color):
	var m = StandardMaterial3D.new()
	m.albedo_color = Color(color)
	m.roughness = 0.87
	return m

func ground(original):
	var normals = PackedVector3Array()
	normals.resize(course.vertices.size())
	for i in range(0,course.faces.size(),3):
		var a = course.faces[i]
		var b = course.faces[i+1]
		var c = course.faces[i+2]
		var n = (course.vertices[c]-course.vertices[a]).cross(course.vertices[b]-course.vertices[a]).normalized()
		for j in [a,b,c]: normals[j] += n
	for i in normals.size(): normals[i] = normals[i].normalized()
	var mesh = ArrayMesh.new()
	for i in course.surfaces.size():
		var arrays = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = course.vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV] = course.road_uv
		arrays[Mesh.ARRAY_INDEX] = course.surfaces[i]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		# Bei Mischbelag kommen Asphalt und gepflasterter Rand als eigene Flächen hinzu.
		if i < 2 or i == 4:
			var terrain = TerrainMaterial.create(course)
			terrain.set_shader_parameter("verge",i != 0)
			if i != 0:
				TerrainMaterial.bind_road(terrain,original,course.meta.road_width*0.5)
				terrain.set_shader_parameter("paved_verge",i == 4 or course.meta.surface == "asphalt")
			mesh.surface_set_material(i,terrain)
			continue
		var paved = i == 3 or course.meta.surface == "asphalt"
		var road = TerrainMaterial.road(original,paved,course.meta.road_width*0.5)
		road.set_shader_parameter("curbed",i==3)
		mesh.surface_set_material(i,road)
	var node = MeshInstance3D.new()
	node.mesh = mesh
	add_child(node)

func part(key, pos, dimensions, rot = Basis.IDENTITY):
	# Räumlich gebündelt, damit entfernte Baumgruppen ausgeblendet werden können.
	var cell_width = 160*S
	if key in ["blades","meadow","wheat"]: cell_width = Woods.Grass.CELL*S
	elif key in Woods.Canopy.FORMS: cell_width = Woods.CELL*S
	elif key in ["grass","herbs","shrub"]: cell_width = 56*S
	var cell = Vector2i(floori(pos.x/cell_width),floori(pos.z/cell_width))
	if not batches.has(cell): batches[cell] = {}
	if not batches[cell].has(key): batches[cell][key] = []
	batches[cell][key].append(Transform3D(rot.scaled_local(dimensions*S),pos))

func instance_batch(mesh, pieces, custom = false):
	var mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = custom
	# Compatibility multipliziert die Zweigfarbe mit der Instanzfarbe.
	mm.use_colors = custom and RenderingServer.get_current_rendering_method()=="gl_compatibility"
	mm.mesh = mesh
	mm.instance_count = pieces.size()
	for i in pieces.size():
		mm.set_instance_transform(i,pieces[i])
		if mm.use_colors: mm.set_instance_color(i,Color.WHITE)
	var node = MultiMeshInstance3D.new()
	node.multimesh = mm
	return node

func flush():
	if blade_material:
		add_to_group("grass_lod")
		update_grass_quality()
	for cell in batches:
		for key in batches[cell]:
			var pieces = batches[cell][key]
			var tree = key in Woods.Canopy.FORMS
			var plate = key.begins_with("sign_")
			var node = instance_batch(meshes[key],pieces,tree or plate)
			if plate or key=="signpost":
				for i in pieces.size():
					var origin = pieces[i].origin
					sign_parts[origin].attach_instance(node.multimesh,i,pieces[i])
					if plate:
						# Beim Fliegen bleibt die Patina an derselben Stelle der Tafel.
						node.multimesh.set_instance_custom_data(i,Color(fposmod(origin.x*.037,1.),fposmod(origin.z*.017,1.),0.))
			if tree:
				# Identische Zellgrenzen halten Nah- und Fernwechsel synchron.
				var bounds = AABB(pieces[0].origin,Vector3.ZERO)
				for placement in pieces: bounds = bounds.expand(placement.origin)
				var cell_radius = bounds.size.length()*0.5
				bounds = bounds.grow(22*S)
				node.custom_aabb = bounds
				var far_node = instance_batch(meshes[key+"_lod"],pieces,true)
				far_node.custom_aabb = bounds
				# Kollisionspunkte und Stammpositionen stammen aus derselben Platzierung.
				# Der Menüfilm hat keine physischen Baumkontakte.
				if course:
					for i in pieces.size():
						var foot = pieces[i].origin
						tree_slots[Vector2(foot.x,foot.z)] = Vector2i(tree_batches.size(),i)
				tree_batches.append([node,far_node,cell_radius,Woods.Canopy.FORMS.find(key)])
				far_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(far_node)
			elif key in ["blades","meadow"]:
				# Die zweite Stufe teilt sich die Platzierungen mit den Nahhalmen.
				if key=="blades":
					var distant = instance_batch(meshes.meadow,pieces)
					configure_grass(distant,meadow_material)
					add_child(distant)
				configure_grass(node,outer_material if key=="meadow" else blade_material)
			elif key == "wheat":
				node.add_to_group("meadow_grass")
				node.visible = get_tree().get_meta("meadow_grass",true)
				node.visibility_range_end = 145*S+node.multimesh.get_aabb().size.length()*0.5
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			elif key in ["grass","herbs"]:
				node.visibility_range_end = 138*S+node.multimesh.get_aabb().size.length()*0.5
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			elif key == "shrub": node.visibility_range_end = 210*S+node.multimesh.get_aabb().size.length()*0.5
			elif key.ends_with("_fern"):
				node.visibility_range_end = 1150*S
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			elif key not in ["steel","dark"]: node.visibility_range_end = 720*S
			add_child(node)
	batches.clear()
	sign_parts.clear()
	if not tree_batches.is_empty():
		add_to_group("tree_lod")
		update_tree_ranges()

func configure_grass(node, grass: ShaderMaterial):
	node.material_override = grass
	node.add_to_group("meadow_grass")
	node.visible = get_tree().get_meta("meadow_grass",true)
	# Die Gitter haben bei jeder Dichte dieselben Grenzen, auch am Hang.
	var radius = node.multimesh.get_aabb().size.length()*0.5
	grass_batches.append([node,radius])
	update_grass_cell(node,radius)

func update_grass_quality():
	var density = get_tree().get_meta("grass_density",100)
	grass_scale = float(get_tree().get_meta("grass_range_m",Woods.Grass.DISTANT_END))/Woods.Grass.DISTANT_END
	grass_shadows = get_tree().get_meta("grass_shadows",true)
	meshes.blades = Woods.Grass.mesh(false,density)
	meshes.meadow = Woods.Grass.mesh(true,density)
	for mat in [blade_material,meadow_material,outer_material]:
		if not mat: continue
		mat.set_shader_parameter("range_scale",grass_scale)
		mat.set_shader_parameter("width_scale",sqrt(100.0/density))
	for cell in grass_batches: update_grass_cell(cell[0],cell[1])

func update_grass_cell(node, radius):
	var sparse = node.material_override!=blade_material
	var patch = meshes.meadow if sparse else meshes.blades
	if node.multimesh.mesh!=patch: node.multimesh.mesh = patch
	var reach = Woods.Grass.DISTANT_END if sparse else Woods.Grass.FADE_END
	node.visibility_range_end = reach*grass_scale*S+radius
	if node.material_override==meadow_material:
		node.visibility_range_begin = maxf(0,25*grass_scale*S-radius)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED if grass_shadows and not sparse else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func update_tree_ranges():
	var band = Woods.fade_range()
	for pair in tree_batches:
		# Godot blendet ganze Zellen aus. Auch ihr äußerster Stamm muss die Blende durchlaufen.
		pair[0].visibility_range_end = band.y+pair[2]
		pair[1].visibility_range_begin = maxf(0,band.x-pair[2])
		pair[1].visibility_range_end = Woods.forest_metres*S+pair[2]

func bend_grass(pos: Vector3, heading: float, speed: float):
	if not get_tree().get_meta("meadow_grass",true): return
	var wind = Vector2.from_angle(heading)*(1.0+clampf(speed/35.0,0.0,1.0))
	blade_material.set_shader_parameter("vehicle_position",pos/S)
	blade_material.set_shader_parameter("vehicle_flow",wind)

func ground_pos(p):
	return Vector3(p.x,course.height_at(p.x,p.y),p.y)

func populate():
	var alpine = course.meta.biome == "alpine"
	for i in range(0,course.points.size()-1,2):
		if loading_feedback.is_valid(): await report_build("Streckenausstattung",i)
		var center = course.points[i]
		var side = Vector2.from_angle(course.direction(i)).orthogonal()
		for j in (5 if alpine else 2):
			var sign_side = -1 if rng.randf()<0.5 else 1
			var p = center+side*sign_side*rng.randf_range(8,150 if alpine else 52)*S
			if course.nearest(p.x,p.y).y < course.data.roadWidth/2+3*S: continue
			var pos = ground_pos(p)
			var rot = Basis(Vector3.UP,rng.randf()*TAU)
			if (alpine and pos.y/S < 3500+rng.randf_range(-80,100)) or (not alpine and rng.randf()<0.035):
				var key = "fichte" if alpine else "birke"
				var h = rng.randf_range(6,16) if alpine else rng.randf_range(3,7)
				Woods.plant(self,key,pos,Vector3.ONE*h,rot.get_euler().y)
			else:
				var rock = alpine or rng.randf()<0.12
				var w = rng.randf_range(0.7,3.8) if rock else rng.randf_range(0.6,1.9)
				part("rock%d" % (i%3) if rock else "shrub",pos,Vector3(w,w*0.77,w*1.35),rot)
				if rock: course.add_obstacle(Vector3(p.x,p.y,w*0.45*S),w*0.46*S)
		if i%10 == 0:
			for direction in [-1,1]:
				var pos = ground_pos(center+side*direction*(course.data.roadWidth/2+1.6*S))
				part("post",pos+Vector3.UP*0.49*S,Vector3(0.12,0.98,0.12))
				part("red",pos+Vector3.UP*0.83*S,Vector3(0.127,0.16,0.127))

func make_habitat_meshes(original):
	meshes.merge(Woods.shapes(original))
	var dry = course != null and course.open_stage and course.meta.biome == "steppe"
	blade_material = Woods.Grass.material(dry)
	meadow_material = Woods.Grass.material(dry,true)
	outer_material = meadow_material.duplicate()
	outer_material.set_shader_parameter("outer_meadow",true)
	var flora = preload("res://landscape/flora.gd")
	var shapes = RandomNumberGenerator.new()
	shapes.seed = 1328
	var stone = ShaderMaterial.new()
	stone.shader = preload("res://landscape/boulder.gdshader")
	stone.set_shader_parameter("mineral",preload("res://landscape/granit.jpg"))
	for variant in 3: meshes["rock%d" % variant] = flora.boulder(shapes,stone)
	var leaves = ShaderMaterial.new()
	leaves.shader = preload("res://landscape/leaves.gdshader")
	leaves.set_shader_parameter("sprays",preload("res://landscape/bewuchs.png"))
	meshes.grass = flora.plant(0,leaves)
	meshes.herbs = flora.plant(1,leaves)
	var shrubs = leaves.duplicate()
	shrubs.set_shader_parameter("fade_end",210.0)
	meshes.shrub = flora.plant(2,shrubs)

func dress_circuit(track, feedback = Callable()):
	loading_feedback = feedback
	course = track
	var original = get_parent()
	# Die Bergkette ersetzt die nummerierten Einzelkegel der gepackten Strecke.
	for i in range(172,239):
		var cone = original.get_node_or_null("Teil%d" % i)
		if cone is MeshInstance3D and cone.mesh.surface_get_array_len(0) == 31: cone.hide()
	ridge = preload("res://landscape/ridges.gd").circuit(course)
	add_child(ridge)
	rng.seed = 70244
	make_habitat_meshes(original)
	# Die exportierten Baumgruppen werden durch dieselben Stammstandorte und ihren Nachwuchs ersetzt.
	for i in range(30,172): original.get_node("Teil%d" % i).hide()
	for i in int(course.data.treeCount):
		var tree = course.data.colliders[i]
		var height = tree[2]/(0.019*S)
		var kind = Woods.Canopy.FORMS[rng.randi_range(0,2)]
		Woods.plant(self,kind,ground_pos(Vector2(tree[0],tree[1])),Vector3.ONE*height,rng.randf()*TAU,false)
	await Woods.stands(self)
	await Woods.meadow(self)
	await roadside_cover()
	flush()
	loading_feedback = Callable()

func roadside_cover():
	var alpine = course.open_stage and course.meta.biome == "alpine"
	var half = course.data.roadWidth/(2*S)
	var stride = 2 if course.open_stage else 1
	for i in range(0,course.points.size()-1,stride):
		if loading_feedback.is_valid(): await report_build("Streckenrand",i)
		var side = Vector2.from_angle(course.direction(i)).orthogonal()
		for sign_side in [-1,1]:
			var p = course.points[i]+side*sign_side*(half+1.6+pow(rng.randf(),1.7)*21)*S
			var clearance = course.nearest(p.x,p.y).y/S-half-0.8
			if clearance < 0.6: continue
			var radius = minf(3.2,clearance)
			var high = alpine and course.height_at(p.x,p.y)/S > 3480
			for j in (11 if high else 14):
				var az = rng.randf()*TAU
				var foot = p+Vector2.from_angle(az)*rng.randf()*radius*S
				var size_m = rng.randf_range(0.55,1.22)
				var key = "herbs" if alpine or not course.open_stage else "grass"
				var dim = Vector3.ONE
				if high:
					key = "rock%d" % (j%3)
					size_m = rng.randf_range(0.13,0.84)
					dim = Vector3(1.3,0.62,0.9)
				elif j == 0 and rng.randf() < 0.53:
					key = "shrub"
				part(key,ground_pos(foot),dim*size_m,Basis(Vector3.UP,az))

func talus_fields():
	var width = course.meta.road_width
	for i in range(0,course.points.size()-1,5):
		if loading_feedback.is_valid(): await report_build("Geröllfelder",i)
		var road = course.points[i]
		if course.height_at(road.x,road.y)/S < 3430: continue
		var side = Vector2.from_angle(course.direction(i)).orthogonal()
		var p = road+side*rng.randf_range(width+4,112)*S*(-1 if rng.randf()<0.5 else 1)
		var slope = course.gradient(p.x,p.y)
		var downhill = -slope.normalized()
		for j in (20 if slope.length() > 0.19 else 9):
			var foot = p+(downhill*rng.randf_range(-6,13)+side*rng.randf_range(-4,4))*S
			var w = rng.randf_range(3.2,8.0) if j == 0 else rng.randf_range(0.22,2.4)
			var cell = Vector2i(floori(foot.x/course.CELL),floori(foot.y/course.CELL))
			if course.road_cells.has(cell) and course.nearest(foot.x,foot.y).y/S < width/2+w+1: continue
			part("rock%d" % (j%3),ground_pos(foot),Vector3(w*1.35,w*0.94,w*0.9),Basis(Vector3.UP,-downhill.angle()+rng.randf_range(-0.65,0.65)))
			if w >= 1.3: course.add_obstacle(Vector3(foot.x,foot.y,w*0.5*S),w*0.5*S)

func steppe_meadows():
	for i in range(0,course.points.size()-1,2):
		if loading_feedback.is_valid(): await report_build("Wiesen",i)
		var side = Vector2.from_angle(course.direction(i)).orthogonal()
		for direction in [-1,1]:
			for band in 3:
				var p = course.points[i]+side*direction*(course.meta.road_width*0.5+2+band*6+rng.randf_range(0,4))*S
				var clearance = minf(6,course.nearest(p.x,p.y).y/S-course.meta.road_width*0.5-0.8)
				if clearance < 0.8: continue
				for j in 17:
					var az = rng.randf()*TAU
					var foot = p+Vector2.from_angle(az)*rng.randf()*clearance*S
					var kind = "shrub" if j < 3 and band > 0 else "grass"
					var h = rng.randf_range(0.7,1.65) if kind == "grass" else rng.randf_range(0.75,1.4)
					part(kind,ground_pos(foot),Vector3.ONE*h,Basis(Vector3.UP,az))

func gate(i, caption):
	var h = course.direction(i)
	var side = Vector2.from_angle(h).orthogonal()
	var width = course.meta.road_width+2.6
	var pos = ground_pos(course.points[i])
	var basis = Basis(Vector3.UP,-h)
	for sign_side in [-1,1]:
		var foot = ground_pos(course.points[i]+side*sign_side*width*0.5*S)
		part("red",foot+Vector3.UP*2.35*S,Vector3(0.21,4.7,0.21))
		course.add_obstacle(Vector3(foot.x,foot.z,0.12*S),4.7*S)
	part("dark",pos+Vector3.UP*4.5*S,Vector3(0.24,0.80,width+0.3),basis)
	var label = Label3D.new()
	label.text = caption
	label.outline_size = 0
	label.font_size = 72
	label.pixel_size = 0.008*S
	label.position = pos+Vector3.UP*4.5*S-basis.x*0.14*S
	label.rotation.y = -h-PI/2
	add_child(label)

func turbine(p):
	var origin = ground_pos(p)
	var rotor = origin+Vector3(0,57*S,1.5*S)
	part("steel",origin+Vector3.UP*28.5*S,Vector3(2.2,57,2.2))
	part("steel",rotor,Vector3(2.4,2.5,4))
	for j in 3:
		var rot = Basis(Vector3.BACK,TAU*j/3+0.17)
		part("steel",rotor+rot.y*12*S,Vector3(1.05,24,0.38),rot)
