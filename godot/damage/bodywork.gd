extends RefCounted
## Eigene Materialien für den Spielerwagen und den Menüwagen bei Niederschlag.
const SHELL = preload("res://damage/shell.gdshader")
# Einseitige Flächen (Lack mit Innenverkleidung dahinter) behalten ihre Rückseitenausblendung.
const SHELL_SINGLE = preload("res://damage/shell_single.gdshader")
const GLASS = preload("res://damage/glass.gdshader")
const ZONES = preload("res://damage/crash.gd").ZONES
var materials: Array[ShaderMaterial] = []
var anchors = PackedVector4Array()
var dents = PackedVector4Array()
var wheel_finishes = []
var grime = Vector4.ZERO
var revision = -1
var source

func _init(body, scale):
	anchors.resize(ZONES)
	dents.resize(ZONES)
	for node in body.find_children("*","MeshInstance3D",true,false):
		var to_body = Transform3D.IDENTITY.scaled(Vector3.ONE/scale)*body.global_transform.affine_inverse()*node.global_transform
		for i in node.mesh.get_surface_count():
			var original = node.get_active_material(i) as StandardMaterial3D
			if not original: continue
			var m = ShaderMaterial.new()
			if original.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA: m.shader = GLASS
			elif original.cull_mode == BaseMaterial3D.CULL_BACK: m.shader = SHELL_SINGLE
			else: m.shader = SHELL
			m.set_shader_parameter("mesh_to_body",to_body)
			m.set_shader_parameter("body_to_mesh",to_body.affine_inverse())
			m.set_shader_parameter("paint",original.albedo_color)
			m.set_shader_parameter("roughness",original.roughness)
			m.set_shader_parameter("specular",original.metallic_specular)
			if m.shader == GLASS:
				m.set_shader_parameter("windscreen",original.get_meta("windscreen",false))
			else:
				m.set_shader_parameter("silt",preload("res://landscape/schotter_relief.png"))
				m.set_shader_parameter("metal",original.metallic)
				if original.clearcoat_enabled:
					m.set_shader_parameter("coat",original.clearcoat)
					m.set_shader_parameter("coat_roughness",original.clearcoat_roughness)
				if original.emission_enabled:
					m.set_shader_parameter("glow",original.emission_energy_multiplier)
			if original.albedo_texture: m.set_shader_parameter("livery",original.albedo_texture)
			if original.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:
				m.set_shader_parameter("cutout",original.alpha_scissor_threshold)
				m.set_shader_parameter("single_decal",not original.texture_repeat)
			m.set_shader_parameter("dent_count",0)
			node.set_surface_override_material(i,m)
			materials.append(m)

# Drehende Teile behalten Textur und Profil. Ihre Tönung ist fahrzeugspezifisch.
func bind_wheels(wheels):
	if not wheel_finishes.is_empty(): return
	for i in wheels.size():
		for node in wheels[i].find_children("*","MeshInstance3D",true,false):
			for j in node.mesh.get_surface_count():
				var base = node.get_active_material(j) as StandardMaterial3D
				if not base: continue
				var finish = base.duplicate()
				node.set_surface_override_material(j,finish)
				wheel_finishes.append({"wheel":i,"mat":finish,"color":base.albedo_color})

# Ablagerungen je Rad. Bei langsamem Aufbau nur sichtbare Änderungen übertragen.
func soil(amount: Vector4):
	var delta = (amount-grime).abs()
	if amount==grime or (amount!=Vector4.ZERO and delta[delta.max_axis_index()]<.008): return
	grime = amount
	for rim in wheel_finishes:
		var color = rim.color
		var dirt = Color(.39,.28,.19,color.a)
		rim.mat.albedo_color = color.lerp(dirt,amount[rim.wheel]*(.86 if color.v>.32 else .39))
	for material in materials:
		if material.shader!=GLASS: material.set_shader_parameter("sediment",amount)

func update(damage):
	if source == damage and revision == damage.revision: return
	source = damage
	revision = damage.revision
	var count = 0
	if damage.worst > 0:
		for i in ZONES:
			if damage.dents[i].w <= 0: continue
			anchors[count] = damage.centers[i]
			dents[count] = damage.dents[i]
			count += 1
	for material in materials:
		material.set_shader_parameter("dent_count",count)
		if count > 0:
			material.set_shader_parameter("anchors",anchors)
			material.set_shader_parameter("dents",dents)
