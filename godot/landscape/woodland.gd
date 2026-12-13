extends RefCounted
const Canopy = preload("res://landscape/canopy.gd")
const Grass = preload("res://landscape/meadow_grass.gd")
const S = 10.5
const CELL = 36.0
const DEFAULT_DETAIL = 72
const MIN_DETAIL = 36
const MAX_DETAIL = 168
const DETAIL_STEP = 12
const BLEND_METRES = 24
const LOD_SHADER = preload("res://landscape/tree_lod.gdshader")
const FAR_END = 850.0
const CARDS = [preload("res://landscape/fichte_fern.png"),preload("res://landscape/kiefer_fern.png"),preload("res://landscape/birke_fern.png")]
static var library = {}
static var lod_materials: Array[ShaderMaterial] = []
static var detail_metres = DEFAULT_DETAIL
static var forest_metres = FAR_END

static func set_forest_range(metres):
	forest_metres = metres
	for material in lod_materials:
		material.set_shader_parameter("forest_end",forest_metres*S)

static func set_detail(value):
	var saved = int(value) if typeof(value) in [TYPE_INT,TYPE_FLOAT] and is_finite(float(value)) else DEFAULT_DETAIL
	detail_metres = clampi(snappedi(saved,DETAIL_STEP),MIN_DETAIL,MAX_DETAIL)
	for material in lod_materials:
		material.set_shader_parameter("transition",fade_range())

static func fade_range():
	return Vector2(detail_metres,detail_metres+BLEND_METRES)*S

static func lod_material(base: StandardMaterial3D, billboard: bool):
	var m = ShaderMaterial.new()
	m.shader = LOD_SHADER
	m.set_shader_parameter("transition",fade_range())
	m.set_shader_parameter("forest_end",forest_metres*S)
	m.set_shader_parameter("diffuse_map",base.albedo_texture)
	m.set_shader_parameter("tint",base.albedo_color)
	m.set_shader_parameter("vertex_tint",base.vertex_color_use_as_albedo)
	m.set_shader_parameter("billboard",billboard)
	m.set_shader_parameter("roughness",base.roughness)
	m.set_shader_parameter("specular",base.metallic_specular)
	if base.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:
		m.set_shader_parameter("cutout",base.alpha_scissor_threshold)
	lod_materials.append(m)
	return m

static func shapes(original):
	if not library.is_empty(): return library
	for i in Canopy.FORMS.size():
		var kind = Canopy.FORMS[i]
		var tree = Canopy.tree(kind,original)
		for j in tree.get_surface_count():
			tree.surface_set_material(j,lod_material(tree.surface_get_material(j),false))
		library[kind] = tree
		var quad = QuadMesh.new()
		quad.size = Vector2.ONE*Canopy.FRAME
		quad.center_offset = Vector3.UP*Canopy.MID_HEIGHT
		var m = StandardMaterial3D.new()
		m.albedo_texture = CARDS[i]
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.32
		m.roughness = 0.93
		m.metallic_specular = 0.10
		quad.material = lod_material(m,true)
		library[kind+"_lod"] = quad
		if kind=="fichte":
			var ridge = quad.duplicate()
			ridge.material = lod_material(m,true)
			ridge.material.set_shader_parameter("distant_only",true)
			library[kind+"_fern"] = ridge
	return library

static func plant(habitat, kind, pos, dimensions, yaw, solid = true):
	habitat.part(kind,pos,dimensions,Basis(Vector3.UP,yaw))
	if solid: habitat.course.add_obstacle(Vector3(pos.x,pos.z,dimensions.x*0.019*S),dimensions.y*S)

static func stands(habitat):
	var course = habitat.course
	var rng = habitat.rng
	var cells = {}
	var alpine = course.open_stage
	var density = FastNoiseLite.new()
	density.seed = rng.randi()
	density.frequency = 0.019
	for i in range(0,course.points.size(),3):
		var p = course.points[i]
		if alpine and course.height_at(p.x,p.y)/S > 3610: continue
		var cell = Vector2i((p/(CELL*S)).floor())
		for x in range(-3,4):
			for y in range(-3,4): cells[cell+Vector2i(x,y)] = true
	var completed = 0
	for cell in cells:
		completed += 1
		if habitat.loading_feedback.is_valid():
			await habitat.report_build("Bergwald" if alpine else "Mischwald",roundi(course.points.size()*float(completed)/cells.size()))
		var base = Vector2(cell)*CELL
		var stand = density.get_noise_2d(base.x,base.y)
		for tree in (17 if alpine else 27):
			var p = base+Vector2(rng.randf(),rng.randf())*CELL
			if alpine and (p.x < 0 or p.y < 0 or p.x*S >= course.data.width or p.y*S >= course.data.height): continue
			var cover = density.get_noise_2d(p.x,p.y)
			if rng.randf() > smoothstep(-0.43,0.18,cover): continue
			var foot = p*S
			var near_road = not alpine or course.road_cells.has(Vector2i((foot/course.CELL).floor()))
			if near_road and course.nearest(foot.x,foot.y).y < course.data.roadWidth/2+(4.5+3*(1-cover))*S: continue
			var pos = habitat.ground_pos(foot)
			var tree_line = clampf((3530-pos.y/S)/170,0,1) if alpine else 1.0
			if tree_line < 0.12 or rng.randf() > tree_line: continue
			var h = rng.randf_range(9,20)*(0.78+0.28*cover)*tree_line
			if rng.randf()<0.20: h *= 0.46
			var kind = "fichte" if stand > -0.02 else "kiefer"
			if not alpine and rng.randf() < (0.33 if stand < 0.16 else 0.08): kind = "birke"
			var width = h*rng.randf_range(0.75,1.15)
			plant(habitat,kind,pos,Vector3(width,h,width),rng.randf()*TAU)

static func meadow(habitat):
	var course = habitat.course
	var rng = RandomNumberGenerator.new()
	rng.seed = 7134 if not course.open_stage else int(course.meta.seed) + 7134
	var distance = 0.0
	var alpine = course.open_stage and course.meta.biome == "alpine"
	var segments = course.points.size()-1 if course.open_stage else course.points.size()
	var step_count = 0
	var outer_rng = RandomNumberGenerator.new()
	outer_rng.seed = rng.seed+314
	for i in segments:
		var start = course.points[i]
		var span = course.points[(i+1)%course.points.size()]-start
		var length = span.length()/S
		if length < 0.001: continue
		if habitat.loading_feedback.is_valid(): await habitat.report_build("Wiesenhalme",i)
		var side = span.normalized().orthogonal()
		while distance < length:
			var center = start+span*(distance/length)
			distance += 2.0
			step_count += 1
			if alpine and course.height_at(center.x,center.y)/S > 3540: continue
			for sign_side in [-1,1]:
				# Ein aufgelockerter Wiesensaum setzt den Bewuchs seitlich über die dichte Zone hinaus fort.
				if step_count%2==0:
					for strip in 8:
						var offset = 18.0+strip*4.2+outer_rng.randf_range(-1.6,1.6)
						if outer_rng.randf()<smoothstep(27.0,55.0,offset): continue
						var foot = center+side*sign_side*(course.data.roadWidth*0.5+offset*S)
						if course.nearest(foot.x,foot.y).y<course.data.roadWidth*0.5+3.4*S: continue
						var surface = course.ground_at(foot.x,foot.y)
						if Vector2(surface.x,surface.z).length()>0.69: continue
						if alpine and outer_rng.randf()<smoothstep(3280,3540,surface.y/S): continue
						var rotation = Grass.slope_basis(surface,outer_rng.randf()*TAU)
						habitat.part("meadow",Vector3(foot.x,surface.y,foot.y),Vector3(1.65,0.97,1.65),rotation)
				for band in 12:
					var d = course.data.roadWidth/(2*S)+1.65+band*2.05+rng.randf_range(-0.25,0.25)
					var pos = center+side*sign_side*d*S
					# Zwischen Wiesen und dem lockeren Bewuchs der Hänge läuft der Saum aus.
					if band>=8 and rng.randf()<smoothstep(7.0,12.0,band)*0.90: continue
					if course.nearest(pos.x,pos.y).y/S < course.data.roadWidth/(2*S)+1.2: continue
					var ground = course.ground_at(pos.x,pos.y)
					var cover = 1.0-smoothstep(3280,3540,ground.y/S) if alpine else 1.0
					if rng.randf() >= cover or Vector2(ground.x,ground.z).length() > 0.85: continue
					var size = rng.randf_range(0.97,1.16)
					var rot = Grass.slope_basis(ground,rng.randf()*TAU)
					habitat.part("blades",Vector3(pos.x,ground.y,pos.y),Vector3(size,rng.randf_range(0.74,1.3)*lerpf(0.52,1.0,cover),size),rot)
		distance -= length
