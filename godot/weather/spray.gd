extends MultiMeshInstance3D
## Ein Eintrag im Ringpuffer ist ein Fächer aus Tropfen, Erdklumpen und Wassernebel.
## Die GPU integriert Flugbahn und Schwerkraft ab dem Radkontakt.
const LIMIT = 208
const S = 10.5
var cursor = 0
var count = 0
var last = -10.0
var random = RandomNumberGenerator.new()

func _init():
	random.seed = 7341
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Dieselben 46 Tropfen und Klumpen, aber nur zwei große Nebelflächen.
	# Ihre optische Dichte entspricht je sieben der früheren Schichten.
	for i in 60:
		var seed = Vector2(random.randf(),(i+.5)/60.0)
		if i<14:
			if i not in [2,10]: continue
			for corner in 8:
				for v in [Vector2.ZERO,Vector2.from_angle((corner+.5)*TAU/8)*.54,Vector2.from_angle((corner+1.5)*TAU/8)*.54]:
					st.set_uv2(seed)
					st.set_uv(Vector2(.5+v.x,.5-v.y))
					st.add_vertex(Vector3(v.x,v.y,0))
			continue
		for uv in [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.ZERO,Vector2.ONE,Vector2.DOWN]:
			st.set_uv2(seed)
			st.set_uv(uv)
			st.add_vertex(Vector3(uv.x-.5,uv.y-.5,0))
	st.index()
	var mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = st.commit()
	mm.instance_count = LIMIT
	multimesh = mm
	extra_cull_margin = S*12
	var mat = ShaderMaterial.new()
	mat.shader = preload("res://weather/spray.gdshader")
	mat.render_priority = 39
	material_override = mat
	clear()

func clear():
	cursor = 0
	count = 0
	last = -10.0
	multimesh.visible_instance_count = 0

func burst(pos,velocity,side,slope,force,pool,mud,seconds):
	var forward = velocity.normalized()
	var across = forward.orthogonal()
	if across.dot(side)<0: across = -across
	var basis = Basis(Vector3(across.x,slope.dot(across),across.y),Vector3.UP,
		Vector3(forward.x,slope.dot(forward),forward.y))
	multimesh.set_instance_transform(cursor,Transform3D(basis,pos))
	multimesh.set_instance_custom_data(cursor,Color(seconds,force,pool,
		(-1 if mud else 1)*random.randf_range(.1,.99)))
	cursor = (cursor+1)%LIMIT
	count = mini(count+1,LIMIT)
	multimesh.visible_instance_count = count
	last = seconds

func tick(seconds):
	if seconds-last>1.3 and count: clear()
	material_override.set_shader_parameter("clock",seconds)
