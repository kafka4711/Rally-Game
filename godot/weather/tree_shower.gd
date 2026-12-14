extends MultiMeshInstance3D
## Fester Vorrat für gleichzeitige Treffer. Nur erschütterte Bäume werden aktualisiert.
const SHADER = preload("res://weather/tree_shower.gdshader")
const LIMIT = 4
const S = 10.5
const LIFE = 3.2
var habitat
var changed = {}
var moving = {}
var seconds = 0.0
var last = -INF
var cursor = 0

func _init():
	name = "Kronenschauer"
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var rng = RandomNumberGenerator.new()
	rng.seed = 1923
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 560:
		# Eigene Streuung für jede Flocke, in allen vier Ecken identisch.
		st.set_color(Color(rng.randf(),rng.randf(),rng.randf(),rng.randf()))
		st.set_uv2(Vector2(float(i)/560,rng.randf()))
		for uv in [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.ZERO,Vector2.ONE,Vector2.DOWN]:
			st.set_uv(uv)
			st.add_vertex(Vector3(uv.x-.5,uv.y-.5,0))
	st.index()
	var mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.use_colors = RenderingServer.get_current_rendering_method()=="gl_compatibility"
	mm.mesh = st.commit()
	mm.instance_count = LIMIT
	if mm.use_colors:
		for i in LIMIT: mm.set_instance_color(i,Color.WHITE)
	mm.visible_instance_count = 0
	multimesh = mm
	var mat = ShaderMaterial.new()
	mat.shader = SHADER
	mat.render_priority = 40
	material_override = mat
	extra_cull_margin = 8*S

func bind(next):
	clear()
	if habitat: habitat.course.obstacle_hit.disconnect(hit)
	habitat = next
	if habitat: habitat.course.obstacle_hit.connect(hit)

func write(slot: Vector2i, lost: float, shake: float):
	var pair = habitat.tree_batches[slot.x]
	var state = Color(lost,shake,0,0)
	for i in 2: pair[i].multimesh.set_instance_custom_data(slot.y,state)

func clear():
	for slot in changed: write(slot,0,0)
	moving.clear()
	changed.clear()
	multimesh.visible_instance_count = 0
	cursor = 0
	seconds = 0.0
	last = -INF

func hit(foot: Vector2, height: float, speed: float, snow: bool):
	var slot = habitat.tree_slots.get(foot)
	if slot==null or moving.has(slot): return
	var old = changed.get(slot,0.0)
	var force = smoothstep(.35,14.0,speed)
	var loss = minf(1.0-old,.16+.58*force) if snow else 0.0
	changed[slot] = old+loss
	moving[slot] = [seconds,old,loss,.22+.78*force]
	if snow and loss<.01: return
	var ground = habitat.course.ground_at(foot.x,foot.y)
	var origin = Vector3(foot.x,ground.y,foot.y)
	var shape = habitat.tree_batches[slot.x][3]
	var intensity = loss if snow else .25+.75*force
	# X und Z enthalten die lokale Hangneigung für die Ausblendung am Boden.
	var basis = Basis(Vector3(1,ground.x,0),Vector3.UP*height,Vector3(0,ground.z,1))
	multimesh.set_instance_transform(cursor,Transform3D(basis,origin))
	multimesh.set_instance_custom_data(cursor,Color(seconds,intensity,shape,float(snow)))
	cursor = (cursor+1)%LIMIT
	multimesh.visible_instance_count = mini(LIMIT,multimesh.visible_instance_count+1)
	last = seconds
	material_override.set_shader_parameter("clock",seconds)

func advance(dt):
	if moving.is_empty() and not multimesh.visible_instance_count: return
	seconds += dt
	for slot in moving.keys():
		var event = moving[slot]
		var age = seconds-event[0]
		if age>=.85:
			write(slot,changed[slot],0)
			moving.erase(slot)
		else:
			write(slot,event[1]+event[2]*smoothstep(.02,.46,age),event[3]*sin(21*age)*exp(-5*age))
	if seconds-last>LIFE:
		multimesh.visible_instance_count = 0
		cursor = 0
	else: material_override.set_shader_parameter("clock",seconds)
