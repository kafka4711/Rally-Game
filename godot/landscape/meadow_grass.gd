extends RefCounted
## Ein gemeinsames Halmgitter. UV beschreibt Blattseite und Bogenlänge,
## UV2 die Wuchsrichtung und Länge. Alle Biegungen entstehen im Vertexshader.
const SHADER = preload("res://landscape/blades.gdshader")
const FADE_END = 66.0
const DISTANT_END = 198.0
const CELL = 14.0
static var patches = {}

static func mesh(sparse = false, density = 100):
	# Alle Zellen teilen sich je Stufe ein Gitter. Nur bei der ersten Wahl einer Dichte erzeugen.
	var key = Vector2i(int(sparse),density)
	if not patches.has(key): patches[key] = build_patch(sparse,density)
	return patches[key]

static func build_patch(sparse, density):
	var rng = RandomNumberGenerator.new()
	rng.seed = 93214
	var roots = PackedVector3Array()
	var shape = PackedVector2Array()
	var traits = PackedVector2Array()
	var indices = PackedInt32Array()
	var far_indices = PackedInt32Array()
	var full_leaf = [Vector2(-1,0),Vector2(1,0),Vector2(-1,0.46),Vector2(1,0.46),Vector2(0,1)]
	var short_leaf = [Vector2(-1,0),Vector2(1,0),Vector2(0,1)]
	for tuft in 81:
		# Versetzte Horste statt gleichmäßig verteilter Einzelhalme.
		var center = (Vector2(tuft%9, floori(tuft/9.0))+Vector2(rng.randf(),rng.randf())-Vector2(4.5,4.5))*0.35
		var length = rng.randf_range(0.22,0.58)
		var count = 2 if sparse else rng.randi_range(13,18)
		for blade in count:
			var azimuth = (blade+rng.randf())/count
			var foot = center+Vector2.from_angle(azimuth*TAU)*rng.randf_range(0.012,0.16)
			var base = roots.size()
			var growth = Vector2(azimuth,length*rng.randf_range(0.48,1.16))
			if sparse: growth.y = length*rng.randf_range(0.82,1.20)
			# Erst nach allen Zufallswerten ausdünnen. Verbleibende Halme behalten ihren Ort.
			if (tuft*37+blade*61)%100 >= density: continue
			var flowering = not sparse and blade == 0 and tuft%4 == 1
			if flowering: growth.y = length*1.50
			var profile = short_leaf if sparse or growth.y < 0.24 else full_leaf
			for point in profile:
				roots.append(Vector3(foot.x,-0.025,foot.y))
				shape.append(point)
				traits.append(growth)
			if profile.size() == 5:
				for offset in [0,2,1,1,2,3,2,4,3]: indices.append(base+offset)
			else:
				for offset in [0,2,1]: indices.append(base+offset)
			for offset in [0,profile.size()-1,1]: far_indices.append(base+offset)
			if flowering:
				# Versetzte Ährchen an den längsten Halmen. Aus der Ferne bleibt die Silhouette.
				for tier in 5:
					var direction = 1.0 if tier%2 == 0 else -1.0
					var t = 0.72+tier*0.052
					var ear = roots.size()
					for point in [Vector2(4.0,t),Vector2(4.0+direction*0.8,t+0.035),Vector2(4.0+direction*1.6,t+0.105)]:
						roots.append(roots[base])
						shape.append(point)
						traits.append(growth)
					indices.append_array(PackedInt32Array([ear,ear+1,ear+2]))
	var arrays = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = roots
	arrays[Mesh.ARRAY_TEX_UV] = shape
	arrays[Mesh.ARRAY_TEX_UV2] = traits
	arrays[Mesh.ARRAY_INDEX] = indices
	var patch = ArrayMesh.new()
	patch.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {} if sparse else {0.016:far_indices})
	# Der Renderer kennt zunächst nur die Wurzeln, die GPU erzeugt Höhe und Überhang.
	patch.custom_aabb = AABB(Vector3(-2.4,-0.1,-2.4),Vector3(4.8,1.2,4.8))
	return patch

static func material(dry: bool, sparse = false):
	var mat = ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("dryness",0.76 if dry else 0.18)
	mat.set_shader_parameter("fade_end",FADE_END)
	mat.set_shader_parameter("sparse",sparse)
	mat.set_shader_parameter("distant_end",DISTANT_END)
	return mat

static func slope_basis(ground: Vector3, yaw: float):
	var up = Vector3(-ground.x,1,-ground.z).normalized()
	var along = Vector3(cos(yaw),0,sin(yaw)).slide(up).normalized()
	return Basis(along,up,along.cross(up))
