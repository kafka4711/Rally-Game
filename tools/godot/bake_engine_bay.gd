extends SceneTree
## Erzeugt das Motorraumfoto aus eigener Geometrie in Metern, ohne externe Modelle.
var bay = Node3D.new()
var paint = {}
var rng = RandomNumberGenerator.new()

func _initialize():
	call_deferred("bake")

func finish(key, tint, metal, rough):
	var m = StandardMaterial3D.new()
	m.albedo_color = Color(tint)
	m.metallic = metal
	m.roughness = rough
	paint[key] = m

func part(mesh, pos, material, rot = Vector3.ZERO):
	var node = MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = paint[material]
	node.position = pos
	node.rotation = rot
	bay.add_child(node)
	return node

func box(pos, size, material, rot = Vector3.ZERO):
	var mesh = BoxMesh.new()
	mesh.size = size
	return part(mesh,pos,material,rot)

func round_part(pos, radius, height, material, sides = 48):
	var mesh = CylinderMesh.new()
	mesh.radial_segments = sides
	mesh.rings = 1
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	return part(mesh,pos,material)

func bolt(pos, radius = 0.012):
	round_part(pos,radius*1.28,0.004,"darksteel")
	round_part(pos+Vector3.UP*0.006,radius,0.009,"zinc",6).rotation.y = rng.randf()*TAU

func cover(center, width, length, height, radius, mat):
	# Abgerundeter Gussdeckel mit umlaufender Fase und planer Oberseite.
	var mesh = SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings = []
	for section in [[0.0,0.004],[0.12,0.0],[0.82,0.0],[1.0,0.012]]:
		var ring = []
		for quadrant in 4:
			var start = quadrant*PI/2
			var corner = Vector2(signf(cos(start+PI/4))*(width/2-radius),signf(sin(start+PI/4))*(length/2-radius))
			for j in 9:
				var p = corner+Vector2.from_angle(start+j*PI/16)*(radius-section[1])
				ring.append(Vector3(p.x,height*section[0],p.y))
		rings.append(ring)
	for i in rings[0].size():
		var j = (i+1)%rings[0].size()
		for k in 3:
			for vertex in [rings[k][i],rings[k][j],rings[k+1][i],rings[k][j],rings[k+1][j],rings[k+1][i]]: mesh.add_vertex(vertex)
		for vertex in [Vector3.UP*height,rings[3][i],rings[3][j]]: mesh.add_vertex(vertex)
	mesh.generate_normals()
	part(mesh.commit(),center,mat)

func hose(points, radius, mat, ribbed = false):
	var path = Curve3D.new()
	path.bake_interval = 0.008
	for i in points.size():
		var tangent = (points[mini(i+1,points.size()-1)]-points[maxi(i-1,0)])/6
		path.add_point(points[i],-tangent,tangent)
	var mesh = SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count = ceili(path.get_baked_length()/(0.003 if ribbed else 0.015))
	var previous = []
	var previous_normals = []
	for i in range(count+1):
		var d = path.get_baked_length()*i/count
		var point = path.sample_baked(d,true)
		var axis = (path.sample_baked(minf(path.get_baked_length(),d+0.002),true)-path.sample_baked(maxf(d-0.002,0),true)).normalized()
		var right = axis.cross(Vector3(0.13,0.98,0.16)).normalized()
		var up = right.cross(axis)
		var ring = []
		var normals = []
		for j in 16:
			var n = right*cos(TAU*j/16)+up*sin(TAU*j/16)
			normals.append(n)
			ring.append(point+n*radius*(1+0.055*cos(d*TAU/0.009) if ribbed else 1.0))
		if i:
			for j in 16:
				var k = (j+1)%16
				for pair in [[previous[j],previous_normals[j]],[previous[k],previous_normals[k]],[ring[j],normals[j]],[previous[k],previous_normals[k]],[ring[k],normals[k]],[ring[j],normals[j]]]:
					mesh.set_normal(pair[1])
					mesh.add_vertex(pair[0])
		previous = ring
		previous_normals = normals
	part(mesh.commit(),Vector3.ZERO,mat)

func engine():
	box(Vector3(0,-0.13,0),Vector3(2.2,0.10,1.52),"shadow")
	box(Vector3(0,0.17,-0.64),Vector3(2.1,0.46,0.09),"steel",Vector3(-0.15,0,0))
	for side in [-1,1]:
		var x = 0.83*side
		cover(Vector3(x,0.02,0),0.38,1.46,0.22,0.10,"body")
		round_part(Vector3(x,0.24,-0.24),0.15,0.085,"body")
		round_part(Vector3(x,0.29,-0.24),0.08,0.025,"rubber")
		bolt(Vector3(x,0.31,-0.24),0.027)
		for j in 3:
			var a = TAU*j/3
			bolt(Vector3(x+0.11*cos(a),0.289,-0.24+0.11*sin(a)))
	box(Vector3(0,0.22,0.61),Vector3(1.90,0.10,0.09),"body")
	box(Vector3(0,0.10,0.50),Vector3(1.24,0.27,0.065),"shadow")
	for j in 96:
		box(Vector3((j-48)*0.012,0.098,0.545),Vector3(0.0035,0.23,0.003),"aluminium")
	for i in 8: bolt(Vector3((i-3.5)*0.23,0.274,0.61))
	cover(Vector3(0.065,0.0,-0.03),0.88,0.39,0.27,0.052,"steel")
	cover(Vector3(0.065,0.27,-0.03),0.91,0.40,0.025,0.055,"rubber")
	cover(Vector3(0.065,0.295,-0.03),0.90,0.39,0.095,0.052,"red")
	for j in 6:
		box(Vector3(0.08,0.391,-0.157+j*0.030),Vector3(0.69,0.009,0.009),"aluminium")
	var stamp = Label3D.new()
	stamp.text = "20V   /   TURBO"
	stamp.font_size = 70
	stamp.pixel_size = 0.00055
	stamp.outline_size = 0
	stamp.modulate = Color("d2c2aa")
	stamp.position = Vector3(0.08,0.392,0.061)
	stamp.rotation.x = -PI/2
	bay.add_child(stamp)
	for side in [-1,1]:
		for i in 6: bolt(Vector3(-0.32+i*0.155,0.384,-0.03+side*0.176),0.010)
	round_part(Vector3(0.39,0.403,0.055),0.048,0.030,"rubber",16)
	box(Vector3(0.39,0.422,0.055),Vector3(0.061,0.012,0.018),"steel")
	for i in 5:
		var x = -0.25+i*0.151
		var boot = Vector3(x,0.408,-0.11)
		round_part(boot,0.028,0.035,"rubber")
		hose([boot,boot+Vector3(-0.012,0.041,-0.013),Vector3(x-0.06,0.445,-0.20-i*0.008),Vector3(-0.41,0.35+i*0.011,-0.26-i*0.009),Vector3(-0.50,0.26,-0.24)],0.008,"lead")
		hose([Vector3(x,0.17,0.10),Vector3(x,0.21,0.225),Vector3(x+0.029,0.27,0.286),Vector3(x+0.05,0.23,0.343)],0.042,"aluminium")
	cover(Vector3(0.07,0.18,0.31),0.81,0.14,0.095,0.046,"aluminium")
	hose([Vector3(0.40,0.22,0.32),Vector3(0.52,0.23,0.32),Vector3(0.58,0.26,0.20),Vector3(0.61,0.25,0.08)],0.056,"rubber",true)
	for x in [0.445,0.47]:
		round_part(Vector3(x,0.22,0.32),0.059,0.010,"zinc").rotation.z = PI/2
		box(Vector3(x,0.278,0.32),Vector3(0.018,0.009,0.012),"darksteel")
	cover(Vector3(0.575,0.14,-0.085),0.235,0.34,0.13,0.032,"rubber")
	for i in 10: box(Vector3(0.575,0.271,-0.21+i*0.028),Vector3(0.196,0.012,0.009),"steel")
	cover(Vector3(-0.60,0.03,0.16),0.29,0.37,0.21,0.02,"rubber")
	for i in [-1,1]:
		var post = Vector3(-0.60+i*0.095,0.253,0.22)
		round_part(post,0.022,0.027,"zinc")
		hose([post,post+Vector3(0,0.029,0.063),Vector3(-0.67+i*0.07,0.16,0.41),Vector3(-0.36,0.11,0.48)],0.011,"red" if i==1 else "rubber")
	hose([Vector3(-0.36,0.22,-0.02),Vector3(-0.46,0.27,0.09),Vector3(-0.44,0.24,0.33),Vector3(-0.29,0.19,0.45)],0.035,"rubber",true)
	for i in 3:
		hose([Vector3(0.41,0.12,-0.12-i*0.025),Vector3(0.49+i*0.018,0.17,-0.24),Vector3(0.53+i*0.02,0.25,-0.41),Vector3(0.22,0.28+i*0.024,-0.53),Vector3(-0.31,0.22+i*0.025,-0.54)],0.008,"zinc")
	round_part(Vector3(0.57,0.19,-0.38),0.069,0.13,"reservoir")
	round_part(Vector3(0.57,0.27,-0.38),0.043,0.031,"amber",14)
	hose([Vector3(-0.38,0.31,-0.22),Vector3(-0.46,0.34,-0.35),Vector3(-0.33,0.39,-0.47),Vector3(0.19,0.36,-0.52)],0.023,"rubber",true)
	# Die Spritzwand und der vordere Querträger fassen den engen Bildausschnitt ein.
	box(Vector3(0,0.39,-0.62),Vector3(2,0.026,0.12),"rubber")
	for i in 58:
		box(Vector3((i-29)*0.027,0.407,-0.62),Vector3(0.009,0.009,0.087),"steel")

func lamp(pos, tint, power, size_m):
	var light = OmniLight3D.new()
	light.position = pos
	light.light_color = Color(tint)
	light.light_energy = power
	light.omni_range = 4
	light.light_size = size_m
	light.shadow_enabled = true
	bay.add_child(light)

func bake():
	rng.seed = 1684
	for row in [["shadow","101718",0.15,0.8],["body","a23924",0.48,0.31],["red","a93923",0.38,0.47],["steel","444e52",0.64,0.48],["aluminium","a7b3b4",0.79,0.35],["zinc","a6afb0",0.80,0.28],["darksteel","484e50",0.64,0.36],["lead","24282a",0.05,0.40],["rubber","262b2c",0.04,0.62],["reservoir","c0bba3",0.09,0.39],["amber","c8a644",0.20,0.43]]:
		finish(row[0],row[1],row[2],row[3])
	var surface = NoiseTexture2D.new()
	var grain = FastNoiseLite.new()
	grain.frequency = 0.30
	surface.noise = grain
	surface.as_normal_map = true
	surface.bump_strength = 0.6
	await surface.changed
	for key in ["red","rubber","aluminium","steel","reservoir"]:
		var m = paint[key]
		m.normal_enabled = true
		m.normal_texture = surface
		m.normal_scale = 0.33 if key == "red" else 0.17
		m.uv1_triplanar = true
		m.uv1_scale = Vector3.ONE*5
	var view = SubViewport.new()
	view.size = Vector2i(1920,1080)
	view.own_world_3d = true
	view.msaa_3d = Viewport.MSAA_4X
	root.add_child(view)
	view.add_child(bay)
	var camera = Camera3D.new()
	var env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("192126")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("b1c2c7")
	env.ambient_light_energy = 0.52
	env.ssao_enabled = true
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	camera.environment = env
	camera.near = 0.02
	camera.fov = 39
	bay.add_child(camera)
	camera.position = Vector3(-0.75,1.24,0.94)
	camera.look_at(Vector3(-0.19,0.22,-0.01))
	engine()
	lamp(Vector3(-0.3,1.18,0.7),"fff1d2",1.20,0.38)
	lamp(Vector3(0.75,0.90,-0.5),"a9cced",1.10,0.30)
	lamp(Vector3(-0.8,0.62,-0.4),"e7bfa1",0.33,0.15)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	for i in 10: await RenderingServer.frame_post_draw
	var err = view.get_texture().get_image().save_jpg("res://settings/motorraum.jpg",0.94)
	quit(0 if err == OK else 1)
