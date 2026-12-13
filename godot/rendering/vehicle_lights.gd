extends RefCounted
## Lokale Montagepunkte an der Vorderkante der Streuscheiben in Streckeneinheiten.
const MOUNTS = {
	"groupB":Vector3(21.54,7.44,6.53), "compact":Vector3(16.55,7.43,6.53),
	"wrc":Vector3(21.84,7.37,6.13), "wrc27":Vector3(20.20,7.25,6.28)
}
const PATTERN = preload("res://rendering/abblendlicht.png")
const GLASS = preload("res://damage/glass.gdshader")
const SCALE = preload("res://scripts/car.gd").SCALE
var beams: Array[SpotLight3D] = []
var lenses = []
var enabled = false
var braking = false
var model: Node3D
var vehicle_id: String
var in_film: bool

func _init(car_model, id, film = false):
	in_film = film
	model = car_model
	vehicle_id = id

func build():
	var legacy = vehicle_id in ["groupB","compact"]
	var simple = RenderingServer.get_current_rendering_method() == "gl_compatibility"
	var mount = MOUNTS[vehicle_id]
	for side in [-1,1]:
		var light = SpotLight3D.new()
		light.name = "AbblendlichtLinks" if side < 0 else "AbblendlichtRechts"
		light.position = Vector3(mount.x,mount.y,side*mount.z)
		# Lokales +X ist vorne, +Z rechts. Mit der Karosserie nicken und rollen.
		light.basis = Basis.looking_at(Vector3(1,-0.092 if simple else 0,side*0.018))
		light.light_color = Color("#ffe4b9" if legacy else "#fff6e5")
		light.spot_range = 85.0*SCALE
		light.spot_angle = 20 if simple else 32
		light.spot_angle_attenuation = 1.4
		light.spot_attenuation = 0.62
		light.light_energy = 46.0 if simple else 355.0
		light.light_specular = 0.18
		light.light_volumetric_fog_energy = 0.68 if in_film else 0.17
		light.shadow_enabled = true
		light.shadow_bias = 0.065 if simple else 0.017
		light.shadow_normal_bias = 1.5 if simple else 0.46
		light.shadow_blur = 1.15
		if not simple:
			light.light_projector = PATTERN
			light.light_size = 0.045*SCALE
		model.add_child(light)
		beams.append(light)
	var body = model.find_child("Body")
	for node in body.find_children("*","MeshInstance3D",true,false):
		for i in node.mesh.get_surface_count():
			var base = node.mesh.surface_get_material(i) as StandardMaterial3D
			if not base: continue
			var key = base.albedo_color.to_html(false) if legacy else base.resource_name
			var front = key in ["dfe8ee","wrc_white_led","wrc_projector","led"]
			if not front and key not in ["b00d14","wrc_red_led"]: continue
			# Beim Menüwagen ist das Originalmaterial geteilt. Nur die eigene Instanz ändern.
			var active = node.get_active_material(i)
			var original = node.get_surface_override_material(i)
			if active is StandardMaterial3D:
				if legacy:
					active = ShaderMaterial.new()
					active.shader = GLASS
					active.set_shader_parameter("mesh_to_body",Transform3D.IDENTITY.scaled(Vector3.ONE/SCALE)*body.global_transform.affine_inverse()*node.global_transform)
					active.set_shader_parameter("paint",base.albedo_color)
					active.set_shader_parameter("roughness",base.roughness)
				else:
					active = base.duplicate()
					active.emission_enabled = true
			if legacy:
				active.set_shader_parameter("front_lens",front)
			lenses.append({"node":node,"surface":i,"original":original,"material":active,"front":front})

func set_active(on: bool):
	if on == enabled: return
	if beams.is_empty(): build()
	enabled = on
	for light in beams: light.visible = on
	braking = false
	for lens in lenses:
		# Die getönte Heckverkleidung der Gruppe B liegt über den Leuchten.
		if vehicle_id == "groupB" and not lens.front:
			lens.material.render_priority = 1 if on else 0
		lens.node.set_surface_override_material(lens.surface,lens.material if on else lens.original)
		illuminate(lens)

func brake(pressed: bool):
	if not enabled or pressed == braking: return
	braking = pressed
	for lens in lenses:
		if not lens.front: illuminate(lens)

func illuminate(lens):
	var mat = lens.material
	var color = beams[0].light_color.srgb_to_linear() if lens.front else Color(1.0,0.014,0.006)
	var strength = 5.0 if braking else 1.2
	if lens.front: strength = 2.8 if vehicle_id in ["groupB","compact"] else 7.0
	if mat is ShaderMaterial:
		mat.set_shader_parameter("lamp",Vector3(color.r,color.g,color.b)*(strength if enabled else 0.0))
	else:
		mat.emission = color.linear_to_srgb()
		mat.emission_energy_multiplier = strength
