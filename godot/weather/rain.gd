extends MultiMeshInstance3D
## Das Volumen zieht mit der Kamera mit. Jeder Tropfen bleibt in Weltkoordinaten.
const COUNT = 11520
var seconds = 0.0

func _init():
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = QuadMesh.new()
	mm.instance_count = COUNT
	mm.custom_aabb = AABB(-Vector3.ONE*300,Vector3.ONE*600)
	var rng = RandomNumberGenerator.new()
	rng.seed = 90018
	for i in COUNT:
		mm.set_instance_transform(i,Transform3D.IDENTITY)
		mm.set_instance_custom_data(i,Color(rng.randf(),rng.randf(),rng.randf(),rng.randf()))
	multimesh = mm
	var mat = ShaderMaterial.new()
	mat.shader = preload("res://weather/rain.gdshader")
	mat.render_priority = 45
	material_override = mat

func follow(lens,dt,lightweight,night):
	seconds += dt
	global_position = lens.global_position
	var amount = 4608 if lightweight else COUNT
	if multimesh.visible_instance_count!=amount: multimesh.visible_instance_count = amount
	material_override.set_shader_parameter("seconds",seconds)
	material_override.set_shader_parameter("light",.48 if night else 1.0)
