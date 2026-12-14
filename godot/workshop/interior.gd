extends Node3D
## Maße in Metern. Gleichartige Teile werden zusammen gezeichnet.
const Surface = preload("res://workshop/surface.gdshader")
const Profiles = preload("res://workshop/profiles.gd")
const FloorVisibility = preload("res://workshop/floor_visibility.png")
const Glass = preload("res://workshop/glazing.gdshader")
const ROOM_LAYER = 2
const SCALE = 10.5
const DECK = 0.76
@export var environment: Environment
@export var light_data: LightmapGIData
var staged_build = false
var materials = {}
var batches = {}
var shapes = {}
var rollers = []
var axle_nodes = []

func material(id, color, roughness, metallic = 0.0, finish = 0):
	var m = ShaderMaterial.new()
	m.shader = Surface
	m.set_shader_parameter("room_origin",global_position)
	m.set_shader_parameter("pigment", Color(color))
	m.set_shader_parameter("rough", roughness)
	m.set_shader_parameter("metal", metallic)
	m.set_shader_parameter("finish", finish)
	materials[id] = m

func part(shape, mat, pos, size, angles = Vector3.ZERO):
	var key = shape + ":" + mat
	if not batches.has(key): batches[key] = []
	batches[key].append(Transform3D(Basis.from_euler(angles).scaled_local(size),pos))

func box(mat, x,y,z, w,h,d):
	part("box", mat, Vector3(x,y,z), Vector3(w,h,d))

func casing(mat, pos, size, radius):
	var profile = "case_%s_%s" % [size,radius]
	if not shapes.has(profile): shapes[profile] = Profiles.folded_case(size,radius)
	part(profile,mat,pos,Vector3.ONE)

func shaft(mat, a, b, radius):
	var direction = b-a
	var rotation = Quaternion(Vector3.UP,direction.normalized())
	cylinder(mat,(a+b)*0.5,radius,direction.length(),rotation.get_euler())

func ring(mat, pos, radius, width, angles):
	part("ring",mat,pos,Vector3(radius,width,radius),angles)

func beam(mat, a, b, width, depth):
	var delta = b-a
	var side = Vector3.BACK if absf(delta.normalized().z) < 0.9 else Vector3.RIGHT
	var basis = Basis.looking_at(delta,side)
	part("box", mat, (a+b)/2, Vector3(width,depth,delta.length()),basis.get_euler())

func cylinder(mat, pos, radius, length, angles = Vector3.ZERO):
	part("round",mat,pos,Vector3(radius,length,radius),angles)

func glow(id, color, energy):
	var m = StandardMaterial3D.new()
	m.albedo_color = Color(color)
	m.emission_enabled = true
	m.emission = m.albedo_color
	m.emission_energy_multiplier = energy
	materials[id] = m

func _ready():
	if not staged_build: build()

func build(feedback = Callable()):
	if RenderingServer.get_current_rendering_method() == "forward_plus":
		environment.ssao_enabled = true
		environment.ssr_enabled = true
		environment.glow_enabled = true
	shapes.box = BoxMesh.new()
	shapes.cap = SphereMesh.new()
	shapes.cap.radial_segments = 24
	shapes.cap.rings = 12
	shapes.round = CylinderMesh.new()
	shapes.round.top_radius = 1
	shapes.round.bottom_radius = 1
	shapes.round.height = 1
	shapes.round.radial_segments = 24
	shapes.ring = TorusMesh.new()
	shapes.ring.inner_radius = 0.59
	shapes.ring.outer_radius = 1.0
	shapes.ring.rings = 40
	shapes.ring.ring_segments = 12
	material("beton","#9a9990",0.48,0,1)
	materials.beton.set_shader_parameter("floor_visibility",FloorVisibility)
	material("kalk","#d6cdb9",0.91,0,2)
	material("sockel","#456561",0.64,0,2)
	material("stahl","#384244",0.46,0.38)
	material("zink","#aeaba1",0.34,0.72,4)
	material("chrom","#cfcec1",0.19,0.86,4)
	material("lack","#a43f30",0.31,0.12)
	material("blau","#35575d",0.33,0.23)
	material("signal","#de9b42",0.48,0.08)
	material("gummi","#2f302e",0.85)
	material("holz","#b48a59",0.43,0,3)
	material("riffel","#666a67",0.50,0.65,5)
	material("loch","#4c5856",0.58,0.38,6)
	material("elfenbein","#ddd3b9",0.48,0.1)
	materials.glas = ShaderMaterial.new()
	materials.glas.shader = Glass
	materials.glas.set_shader_parameter("room_origin",global_position)
	glow("lampe","#fff3d4",2.0)
	if feedback.is_valid(): await feedback.call("Gebäude und Hebebühne aufbauen …",0.48)
	shell()
	lift()
	if feedback.is_valid(): await feedback.call("Werkzeug und Prüfstand einrichten …",0.60)
	trolley(Vector3(1.74,0,-2.52))
	bench()
	services()
	compressor(Vector3(-7.48,0,-4.45))
	storage()
	fixtures()
	if feedback.is_valid(): await feedback.call("Werkstattmodelle zusammenfügen …",0.76)
	for key in batches:
		var pieces = key.split(":")
		if key in ["box:beton","box:kalk","box:sockel","box:riffel"]:
			for i in batches[key].size():
				add_lightmap_surface(pieces[1], i, batches[key][i])
			continue
		var mm = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = shapes[pieces[0]]
		mm.instance_count = batches[key].size()
		for i in mm.instance_count: mm.set_instance_transform(i,batches[key][i])
		var node = MultiMeshInstance3D.new()
		node.multimesh = mm
		node.material_override = materials[pieces[1]]
		node.layers = ROOM_LAYER
		if pieces[1] == "glas": node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
	batches.clear()
	if feedback.is_valid(): await feedback.call("Beleuchtung vorbereiten …",0.90)
	install_lighting()
	var gi = LightmapGI.new()
	gi.name = "Raumlicht"
	# Reichweiten der Lampen und Positionen der Lichtproben sind in Welteinheiten.
	gi.scale = Vector3.ONE / SCALE
	gi.interior = true
	gi.environment_mode = LightmapGI.ENVIRONMENT_MODE_DISABLED
	gi.bounces = 3
	gi.light_data = light_data
	add_child(gi)

func add_lightmap_surface(mat, index, pose):
	var mesh = BoxMesh.new()
	mesh.size = pose.basis.get_scale()
	mesh.add_uv2 = true
	var panel = MeshInstance3D.new()
	panel.name = "Flaeche_%s_%d" % [mat, index]
	panel.mesh = mesh
	panel.material_override = materials[mat]
	panel.layers = ROOM_LAYER
	panel.transform = pose.orthonormalized()
	add_child(panel)

func fixtures():
	for x in [-5.4,0.0,5.4]:
		for z in [-3.65,3.65]:
			for dx in [-0.8,0.8]: cylinder("stahl",Vector3(x+dx,4.87,z),0.012,0.61)
			casing("stahl",Vector3(x,4.53,z),Vector3(2.45,0.11,0.35),0.035)
			for dz in [-0.09,0.09]:
				shaft("lampe",Vector3(x-1.14,4.46,z+dz),Vector3(x+1.14,4.46,z+dz),0.031)

func spot(pos, target, tint, energy, angle, reach):
	var lamp = SpotLight3D.new()
	add_child(lamp)
	lamp.global_transform = Transform3D(Basis.IDENTITY,to_global(pos))
	lamp.look_at(to_global(target))
	lamp.light_bake_mode = Light3D.BAKE_DYNAMIC
	lamp.light_color = Color(tint)
	# Im linearen Renderpfad muss die Distanzdämpfung den Weltmaßstab berücksichtigen.
	lamp.light_energy = energy * (pow(SCALE,0.55) if RenderingServer.get_current_rendering_method() == "forward_plus" else 1.0)
	lamp.spot_range = reach*SCALE
	lamp.spot_angle = angle
	lamp.spot_attenuation = 0.55
	lamp.spot_angle_attenuation = 0.52

func install_lighting():
	# Streifendes Tageslicht fällt durch die ausgesparten Fenster und ihre Stahlprofile.
	var sun = DirectionalLight3D.new()
	add_child(sun)
	sun.global_transform = Transform3D(Basis.IDENTITY,global_position)
	sun.rotation = Basis.looking_at(Vector3(0.38,-0.46,1).normalized()).get_euler()
	sun.light_bake_mode = Light3D.BAKE_DYNAMIC
	sun.light_color = Color("#fff1d2")
	sun.light_energy = 0.90
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 23*SCALE
	preload("res://rendering/contact_shadows.gd").attach(sun)
	sun.shadow_bias = 0.055
	sun.shadow_normal_bias = 0.72
	# Großflächiges Fülllicht unter der Deckenleiste. Das Sonnenlicht zeichnet die Fensterschatten.
	spot(Vector3(0,4.40,3.65),Vector3(0,0.65,0),"#fff0d4",1.3,68,11)
	spot(Vector3(0,4.42,-3.65),Vector3(0,0.7,-2.9),"#f3f5ff",1.05,67,10)
	spot(Vector3(-5.4,4.42,3.65),Vector3(-5.8,0.8,0),"#ffebc1",1.0,64,10)
	spot(Vector3(5.4,4.42,-3.65),Vector3(5.5,1.0,-5.7),"#ffffef",1.1,62,9)
	# Die Arbeitsleuchten beleuchten die Werkbank und die Wand in getrennten Lichtkegeln.
	for x in [-3.6,0.0,3.6]:
		spot(Vector3(x,2.46,-6.91),Vector3(x,1.05,-6.63),"#ffe6b5",1.58,66,3.2)
	var fill = OmniLight3D.new()
	add_child(fill)
	fill.global_transform = Transform3D(Basis.IDENTITY,to_global(Vector3(-4.3,3.90,-4.4)))
	fill.light_bake_mode = Light3D.BAKE_DYNAMIC
	fill.omni_range = 14*SCALE
	fill.omni_attenuation = 0.30
	fill.light_energy = 1.05 if RenderingServer.get_current_rendering_method() == "forward_plus" else 0.62
	fill.light_color = Color("#fff4e6")
	# Die Sonde erfasst nur die Halle. Lack und Chrom spiegeln sie auch beim Fahrzeugwechsel.
	var probe = ReflectionProbe.new()
	probe.size = Vector3(17.9,5.55,14.9)*SCALE
	probe.box_projection = true
	probe.interior = true
	probe.enable_shadows = true
	probe.cull_mask = ROOM_LAYER
	probe.ambient_mode = ReflectionProbe.AMBIENT_COLOR
	probe.ambient_color = Color("#d0cfc7")
	probe.ambient_color_energy = 0.36
	probe.intensity = 0.60
	add_child(probe)
	probe.global_transform = Transform3D(Basis.IDENTITY,to_global(Vector3(0,2.77,0)))

func shell():
	box("beton",0,-0.12,0,18,0.24,15)
	var ceiling = Transform3D(Basis.from_scale(Vector3(18,0.16,15)),Vector3(0,5.65,0))
	add_lightmap_surface("stahl",0,ceiling)
	for side in [-1,1]:
		box("kalk",side*9,2.8,0,0.2,5.6,15)
		box("sockel",side*8.88,0.71,0,0.05,1.42,15)
		var z = side*7.5
		box("kalk",0,1.38,z,18,2.76,0.2)
		box("kalk",0,5.02,z,18,1.16,0.2)
		box("sockel",0,0.71,z-side*0.12,18,1.42,0.05)
		box("signal",0,1.46,z-side*0.12,18,0.055,0.04)
		for x in [-8.8,-4.4,0,4.4,8.8]:
			box("kalk",x,3.6,z,0.50,1.68,0.2)
			box("stahl",x,2.79,z-side*0.18,0.17,5.58,0.23)
		for x in [-6.6,-2.2,2.2,6.6]:
			box("glas",x,3.60,z,3.9,1.68,0.045)
			for j in 5: box("stahl",x-1.95+j*0.975,3.60,z-side*0.08,0.052,1.72,0.085)
			for y in [2.77,3.52,4.43]: box("stahl",x,y,z-side*0.08,3.96,0.050,0.095)
			box("zink",x,2.73,z-side*0.14,4.02,0.055,0.36)
	for x in [-8,-4,0,4,8]:
		box("stahl",x,5.07,0,0.17,0.16,14.9)
		for z in range(-7,7,2):
			beam("zink",Vector3(x,5.1,z),Vector3(x,5.54,z+1),0.065,0.065)
			beam("zink",Vector3(x,5.54,z+1),Vector3(x,5.1,z+2),0.065,0.065)
	# Sektionaltor mit Gelenken, Sichtfeldern, Antrieb und gummierter Abschlusskante.
	box("stahl",-8.78,2.13,0,0.20,4.26,5.40)
	for i in 9:
		var y = 0.25+i*0.45
		box("blau",-8.65,y,0,0.14,0.435,5.13)
		for j in 3: box("stahl",-8.573,y-0.12+j*0.11,0,0.012,0.016,5.05)
		for z in [-1.84,0,1.84]: box("zink",-8.554,y+0.21,z,0.03,0.12,0.083)
	for z in [-1.75,-0.58,0.58,1.75]:
		box("gummi",-8.55,2.50,z,0.06,0.34,0.84)
		box("glas",-8.51,2.50,z,0.025,0.26,0.73)
	for band in [0.0,0.45]:
		box("elfenbein",-8.566,1.15+band,0,0.015,0.431,5.08)
		for j in 3: box("zink",-8.553,1.05+band+j*0.11,0,0.01,0.012,5.05)
	for z in [-2.50,-2.34,-2.18]: box("lack",-8.546,1.37,z,0.012,0.86,0.080)
	lettering("RALLYE  /  SERVICE",Vector3(-8.51,1.40,0),PI/2,0.0058,Color("#213b39"))
	for z in [-2.7,2.7]: box("zink",-8.58,2.14,z,0.18,4.26,0.10)
	shaft("zink",Vector3(-8.57,4.36,-2.76),Vector3(-8.57,4.36,2.76),0.083)
	for z in [-1.69,1.69]: box("signal",0,0.008,z,7.7,0.016,0.065)
	for x in [-3.84,3.84]:
		for z in [-1.39,1.39]: box("signal",x,0.009,z,0.065,0.018,0.60)
	box("stahl",0,0.008,2.78,6.8,0.016,0.16)
	for i in 70: box("zink",-3.39+i*0.098,0.019,2.78,0.035,0.012,0.14)

func lift():
	for side in [-1,1]:
		var z = 0.79*side
		casing("stahl",Vector3(0,0.067,z),Vector3(4.5,0.134,0.61),0.025)
		for end in [-1,1]:
			var a = Vector3(end*1.52,0.135,z+end*0.095)
			var b = Vector3(-end*1.52,DECK-0.15,z+end*0.095)
			beam("signal",a,b,0.13,0.12)
			for pin in [a,b,(a+b)*0.5]:
				cylinder("stahl",pin,0.091,0.31,Vector3(PI/2,0,0))
				cylinder("zink",pin,0.059,0.325,Vector3(PI/2,0,0))
			var bottom = Vector3(end*0.92,0.15,z+side*0.21)
			var top = Vector3(-end*0.55,0.49,z+side*0.21)
			shaft("chrom",bottom,top,0.039)
			shaft("lack",bottom,bottom.lerp(top,0.57),0.066)
			var cap = Vector3(end*2.39,DECK-0.10,z)
			var toe = Vector3(end*3.48,0.056,z)
			beam("riffel",cap,toe,0.075,0.65)
			for j in 8:
				var pos = cap.lerp(toe,(j+0.5)/8.0)
				box("zink",pos.x,pos.y+0.065,z,0.033,0.026,0.61)
		casing("blau",Vector3(0,DECK-0.105,z),Vector3(4.82,0.19,0.67),0.029)
		box("riffel",0,DECK-0.018,z,4.76,0.038,0.63)
		for i in 12:
			var bx = -2.20+i*0.40
			cylinder("zink",Vector3(bx,DECK-0.105,z+side*0.34),0.026,0.024,Vector3(PI/2,0,0))
		for end in [-1,1]:
			for j in 4:
				part("box","signal",Vector3(end*(1.9+j*0.12),DECK-0.105,z+side*0.342),Vector3(0.055,0.14,0.012),Vector3(0,0,-0.39))
	for i in 4:
		var axle = Node3D.new()
		add_child(axle)
		axle_nodes.append(axle)
		for side in [-1,1]:
			var drum = MeshInstance3D.new()
			drum.mesh = shapes.round
			drum.material_override = materials.zink
			drum.rotation.x = PI/2
			drum.scale = Vector3(0.15,0.48,0.15)
			drum.position = Vector3(side*0.13,0,0)
			axle.add_child(drum)
			var stripe = MeshInstance3D.new()
			stripe.mesh = shapes.box
			stripe.material_override = materials.stahl
			stripe.scale = Vector3(0.09,0.99,0.025)
			stripe.position.z = 0.996
			drum.add_child(stripe)
			rollers.append(drum)

func fit_car(spec):
	for i in 4:
		var x = spec.cgToFront if i < 2 else -spec.cgToRear
		var z = (spec.trackFront if i < 2 else spec.trackRear)*(-0.5 if i%2 == 0 else 0.5)
		axle_nodes[i].position = Vector3(x,DECK-0.045,z)
	var contact = sqrt(pow(spec.tireRadius+0.15,2)-0.13*0.13)
	return to_global(Vector3(0,DECK-0.045+contact-spec.tireRadius,0))

func spin(angle):
	for drum in rollers: drum.rotate_object_local(Vector3.UP,angle)

func trolley(p):
	var x = p.x
	var z = p.z
	for dx in [-0.44,0.44]:
		for dz in [-0.24,0.24]:
			var hub = p+Vector3(dx,0.103,dz)
			cylinder("gummi",hub,0.10,0.08,Vector3(PI/2,0,0))
			cylinder("zink",hub,0.047,0.094,Vector3(PI/2,0,0))
			box("zink",x+dx,0.174,z+dz,0.095,0.12,0.11)
	casing("lack",p+Vector3(0,0.66,0),Vector3(1.13,0.90,0.66),0.043)
	casing("gummi",p+Vector3(0,1.12,0),Vector3(1.18,0.075,0.69),0.028)
	box("stahl",x,0.66,z+0.332,1.01,0.78,0.016)
	for i in 6:
		var y = 0.36+i*0.124
		var pull = 0.19 if i == 5 else 0.0
		if pull:
			box("stahl",x,y-0.01,z+0.38,0.94,0.065,0.40)
			for j in 8: cylinder("chrom",Vector3(x-0.36+j*0.082,y+0.04,z+0.44),0.019+j*0.0016,0.065)
		casing("lack",Vector3(x,y,z+0.354+pull),Vector3(0.98,0.112,0.05),0.012)
		box("chrom",x,y+0.032,z+0.391+pull,0.91,0.022,0.043)
	for dz in [-0.22,0.22]:
		shaft("zink",p+Vector3(0.55,1.01,dz),p+Vector3(0.66,1.01,dz),0.019)
	shaft("gummi",p+Vector3(0.66,1.01,-0.22),p+Vector3(0.66,1.01,0.22),0.027)
	# Stecknüsse und Ratsche in der gummierten Deckelmulde.
	for j in 5:
		var center = p+Vector3(-0.4+j*0.09,1.20,-0.17)
		cylinder("chrom",center,0.028+j*0.003,0.08)
		cylinder("gummi",center+Vector3.UP*0.041,0.016+j*0.002,0.003)
	shaft("chrom",p+Vector3(-0.18,1.18,0.15),p+Vector3(0.21,1.18,0.05),0.018)
	cylinder("zink",p+Vector3(-0.18,1.18,0.15),0.043,0.036)
	shaft("gummi",p+Vector3(0.10,1.18,0.08),p+Vector3(0.26,1.18,0.04),0.029)

func drawers(x):
	casing("blau",Vector3(x,0.54,-6.59),Vector3(1.25,0.83,0.72),0.028)
	for i in 4:
		var y = 0.235+i*0.19
		casing("lack",Vector3(x,y,-6.19),Vector3(1.18,0.173,0.06),0.018)
		box("zink",x,y+0.051,-6.145,1.04,0.029,0.043)
		box("elfenbein",x-0.43,y-0.02,-6.15,0.11,0.043,0.012)

func vise(x):
	var z = -6.31
	cylinder("stahl",Vector3(x,1.13,z),0.18,0.09)
	casing("blau",Vector3(x,1.27,z),Vector3(0.49,0.22,0.25),0.065)
	for dx in [-0.15,0.13]:
		casing("blau",Vector3(x+dx,1.39,z),Vector3(0.125,0.19,0.30),0.032)
		box("chrom",x+dx,1.48,z,0.11,0.058,0.29)
	shaft("chrom",Vector3(x-0.32,1.27,z),Vector3(x-0.14,1.27,z),0.036)
	shaft("zink",Vector3(x-0.30,1.10,z-0.06),Vector3(x-0.30,1.38,z+0.04),0.015)

func bench():
	for x in [-3.6,0.0,3.6]:
		casing("holz",Vector3(x,1.02,-6.65),Vector3(3.55,0.14,0.99),0.019)
		for dx in [-1.52,1.52]:
			for dz in [-0.35,0.35]:
				box("stahl",x+dx,0.48,-6.64+dz,0.085,0.96,0.085)
				box("gummi",x+dx,0.045,-6.64+dz,0.14,0.09,0.14)
		drawers(x-0.82)
		box("stahl",x+0.75,0.26,-6.65,1.53,0.06,0.81)
		casing("loch",Vector3(x,1.90,-7.22),Vector3(3.32,1.22,0.11),0.021)
		box("zink",x,2.54,-7.09,3.38,0.055,0.35)
		box("lampe",x,2.50,-6.98,3.11,0.014,0.06)
		for j in 7:
			var tx = x-1.37+j*0.155
			var h = 0.17+0.025*j
			box("chrom",tx,2.17-h/2,-7.13,0.029,h,0.032)
			for side in [-1,1]:
				part("box","zink",Vector3(tx+side*0.025,2.185,-7.13),Vector3(0.022,0.069,0.03),Vector3(0,0,-side*0.41))
			ring("zink",Vector3(tx,2.16-h,-7.13),0.030,0.050,Vector3(PI/2,0,0))
		for j in 4:
			var tx = x+0.27+j*0.17
			cylinder("zink",Vector3(tx,1.95,-7.12),0.008,0.22)
			casing("signal",Vector3(tx,2.13,-7.12),Vector3(0.053,0.17,0.052),0.021)
		# Offene Sichtlagerkästen mit erhöhten Rückwänden.
		for j in 4:
			var bx = x+0.22+j*0.32
			box("blau",bx,1.45,-7.02,0.28,0.13,0.28)
			box("blau",bx,1.53,-7.14,0.28,0.13,0.032)
			box("elfenbein",bx,1.46,-6.868,0.13,0.038,0.012)
	vise(-2.70)
	vise(4.56)
	# Reserveräder mit offenen Felgen, Radnaben und profilierten Laufflächen.
	for x in [5.66,8.03]:
		for z in [-6.4,-5.45]: box("stahl",x,0.94,z,0.065,1.88,0.065)
	for y in [0.27,1.14]:
		for z in [-6.20,-5.65]: box("signal",6.84,y,z,2.43,0.08,0.07)
		for i in 5:
			var c = Vector3(5.96+i*0.425,y+0.26,-5.93)
			for dx in [-0.076,0.0,0.076]:
				ring("gummi",c+Vector3.RIGHT*dx,0.365,0.42,Vector3(0,0,PI/2))
			ring("zink",c,0.219,0.64,Vector3(0,0,PI/2))
			cylinder("stahl",c,0.067,0.245,Vector3(0,0,PI/2))
			for j in 6:
				var a = j*PI/6
				part("box","zink",c,Vector3(0.08,0.36,0.029),Vector3(a,0,0))

func services():
	# Wandinstallation mit Anschlussdosen, Kabeltrommel und abgehängtem Luftschlauch.
	for z in [-7.17,7.17]:
		for y in [2.59,2.68]:
			shaft("zink",Vector3(-8.57,y,z),Vector3(8.57,y,z),0.022)
		for x in [-6.5,-1.9,1.9,6.5]:
			shaft("zink",Vector3(x,1.16,z),Vector3(x,2.69,z),0.018)
			casing("elfenbein",Vector3(x,1.22,z),Vector3(0.18,0.22,0.12),0.027)
	var reel = Vector3(-8.46,1.73,-3.35)
	cylinder("stahl",reel,0.22,0.16,Vector3(0,0,PI/2))
	for dx in [-0.08,0.08]:
		cylinder("lack",reel+Vector3.RIGHT*dx,0.26,0.035,Vector3(0,0,PI/2))
	for j in 4:
		ring("gummi",Vector3(-8.38+0.036*j,1.17,-3.35),0.36,0.10,Vector3(0,0,PI/2))
	# Personaltür und Feuerlöscher an der gegenüberliegenden Stirnwand.
	casing("stahl",Vector3(8.83,1.12,2.38),Vector3(0.14,2.24,1.20),0.025)
	casing("blau",Vector3(8.74,1.09,2.38),Vector3(0.08,2.15,1.08),0.019)
	box("glas",8.68,1.65,2.38,0.024,0.52,0.61)
	box("zink",8.66,1.02,2.70,0.072,0.03,0.17)
	for pos in [Vector3(-8.47,0.76,3.20),Vector3(8.48,0.76,1.20)]:
		var side = -signf(pos.x)
		cylinder("lack",pos,0.118,0.49)
		ring("lack",pos+Vector3.UP*0.235,0.118,0.19,Vector3.ZERO)
		cylinder("gummi",pos-Vector3.UP*0.24,0.12,0.056)
		cylinder("zink",pos+Vector3.UP*0.28,0.035,0.098)
		box("lack",pos.x,pos.y+0.35,pos.z,0.034,0.032,0.18)
		box("elfenbein",pos.x+side*0.116,pos.y+0.04,pos.z,0.013,0.16,0.10)

func lettering(caption, pos, angle, pixel, color):
	var plaque = Label3D.new()
	plaque.text = caption
	plaque.position = pos
	plaque.rotation.y = angle
	plaque.font_size = 60
	plaque.pixel_size = pixel
	plaque.modulate = color
	plaque.outline_size = 0
	plaque.shaded = true
	plaque.double_sided = false
	plaque.layers = ROOM_LAYER
	add_child(plaque)

func compressor(p):
	var z_axis = Vector3(PI/2,0,0)
	for dz in [-0.46,0.46]:
		casing("stahl",p+Vector3(0,0.12,dz),Vector3(0.61,0.19,0.15),0.025)
	cylinder("lack",p+Vector3.UP*0.42,0.28,1.02,z_axis)
	for side in [-1,1]:
		part("cap","lack",p+Vector3(0,0.42,side*0.51),Vector3(0.56,0.56,0.27))
		ring("stahl",p+Vector3(0,0.42,side*0.45),0.284,0.074,z_axis)
	casing("stahl",p+Vector3(0,0.72,0),Vector3(0.44,0.08,0.85),0.022)
	cylinder("blau",p+Vector3(0,0.88,0.2),0.13,0.34,z_axis)
	for i in 6:
		cylinder("stahl",p+Vector3(0,0.88,0.075+i*0.049),0.15,0.012,z_axis)
	for side in [-1,1]:
		var start = p+Vector3(0,0.77,-0.23)
		var end = start+Vector3(side*0.11,0.25,0)
		shaft("zink",start,end,0.078)
		for i in 4:
			var c = start.lerp(end,(i+1)/5.0)
			shaft("stahl",c,c+(end-start)*0.073,0.091)
	shaft("zink",p+Vector3(0.17,0.54,0.32),p+Vector3(0.17,0.85,0.32),0.024)
	var gauge = p+Vector3(0.17,0.85,0.32)
	cylinder("stahl",gauge,0.083,0.063,Vector3(0,0,PI/2))
	cylinder("elfenbein",gauge+Vector3.RIGHT*0.033,0.069,0.008,Vector3(0,0,PI/2))
	beam("lack",gauge+Vector3(0.04,0,0),gauge+Vector3(0.04,0.035,-0.027),0.008,0.008)

func storage():
	# Stahlspinde, Lüftungsschlitze und eingelassene Griffe an der zweiten Hallenseite.
	for j in 4:
		var x = 1.65+j*0.55
		casing("stahl",Vector3(x,0.99,6.83),Vector3(0.54,1.98,0.63),0.021)
		casing("blau",Vector3(x,1.03,6.49),Vector3(0.50,1.84,0.046),0.015)
		for i in 5: box("stahl",x,1.70+i*0.039,6.46,0.33,0.013,0.014)
		box("zink",x-0.18,1.07,6.45,0.035,0.14,0.035)
		box("elfenbein",x,1.56,6.46,0.14,0.063,0.008)
	for j in 3:
		var x = -2.95 if j == 2 else -3.50+j*1.16
		var y = 0.28 if j < 2 else 0.77
		casing("gummi",Vector3(x,y,6.64),Vector3(1.09,0.49,0.67),0.05)
		for dx in [-0.52,0.52]: box("zink",x+dx,y,6.64,0.037,0.49,0.69)
		for dy in [-0.21,0.10,0.21]: box("zink",x,y+dy,6.29,1.08,0.025,0.026)
		for dx in [-0.34,0.34]: box("chrom",x+dx,y+0.07,6.275,0.071,0.11,0.035)
