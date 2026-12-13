extends Node3D
## Grobe Wirbel im Nachlauf. Die Körper sind in Metern definiert, der Shader integriert ihre Dichte.
const S = 10.5
const LIMIT = 32
const LIFE = 5.25
const CASTER_PARAMS = [&"caster_a",&"caster_b",&"caster_c"]
const SHADER = preload("res://scripts/dust_wake.gdshader")
const CELLS = preload("res://landscape/staubzellen.res")
var bodies: Array[MeshInstance3D] = []
var birth = PackedFloat64Array()
var source = PackedVector3Array()
var drift = PackedVector3Array()
var centers = PackedVector3Array()
var radii = PackedVector3Array()
var concentration = PackedFloat32Array()
var energy = PackedFloat32Array()
var seeds = PackedFloat32Array()
var living = PackedInt32Array()
var next = 0
var carry = 0.0
var clock = 0.0
var last_draw = -INF
var sunlight = Vector3.UP
var rng = RandomNumberGenerator.new()

func _ready():
	process_priority = 5
	var box = BoxMesh.new()
	box.size = Vector3.ONE*2.0
	for i in LIMIT:
		var body = MeshInstance3D.new()
		body.mesh = box
		body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		var mat = ShaderMaterial.new()
		mat.shader = SHADER
		mat.set_shader_parameter("cells",CELLS)
		body.material_override = mat
		body.hide()
		add_child(body)
		bodies.append(body)
	birth.resize(LIMIT)
	source.resize(LIMIT)
	drift.resize(LIMIT)
	centers.resize(LIMIT)
	radii.resize(LIMIT)
	energy.resize(LIMIT)
	concentration.resize(LIMIT)
	seeds.resize(LIMIT)
	clear()

func clear():
	next = 0
	carry = 0.0
	clock = 0.0
	birth.fill(-INF)
	living.clear()
	for body in bodies: body.hide()
	last_draw = -INF

func set_sun(sun: DirectionalLight3D):
	sunlight = sun.global_basis.z.normalized()
	for body in bodies:
		var mat = body.material_override
		mat.set_shader_parameter("sun_direction",sunlight)
		mat.set_shader_parameter("sunlight",sun.light_color)
		mat.set_shader_parameter("sun_energy",sun.light_energy)
	last_draw = -INF

func feed(dt: float, now: float, origin: Vector3, velocity: Vector2, strength: float, pigment: Color):
	if strength<=0.0:
		carry = 0.0
		return
	carry += dt*strength*minf(5.8,3.8+velocity.length()*0.13)
	while carry>=1.0:
		carry -= 1.0
		spawn(now,origin/S,velocity,strength,pigment)

func spawn(now: float, origin_m: Vector3, velocity: Vector2, strength: float, pigment: Color):
	var i = next
	next = (next+1)%LIMIT
	var side = velocity.normalized().orthogonal()*rng.randf_range(-0.88,0.88)
	source[i] = origin_m+Vector3(side.x,0.23,side.y)
	drift[i] = Vector3(velocity.x*0.19+side.x,0,velocity.y*0.19+side.y)
	birth[i] = now
	seeds[i] = rng.randf()
	energy[i] = strength
	bodies[i].material_override.set_shader_parameter("soil",pigment)
	last_draw = -INF

func _process(_dt):
	if not is_visible_in_tree() or clock==last_draw: return
	last_draw = clock
	living.clear()
	for i in LIMIT:
		var age = clock-birth[i]
		var body = bodies[i]
		if age<0.0 or age>=LIFE:
			body.hide()
			continue
		var seed_value = seeds[i]
		var rise = 0.88+seed_value*0.62
		var spread = (0.78+1.50*sqrt(age)+age*0.56)*(0.86+0.29*seed_value)
		radii[i] = Vector3(spread*1.14,spread*(0.66+0.17*seed_value),spread)
		centers[i] = source[i]+drift[i]*(1.0-exp(-1.7*age))/1.7+Vector3(
			(0.65+0.42*seed_value)*age,age*rise,0.19*age+0.36*sin(1.3*age+seed_value*TAU)*age)
		concentration[i] = (0.77+0.60*energy[i])*smoothstep(0.0,0.44,age)*(1.0-smoothstep(2.4,LIFE,age))
		body.position = centers[i]*S
		body.scale = radii[i]*S
		body.material_override.set_shader_parameter("shape",Vector4(radii[i].x,radii[i].y,radii[i].z,concentration[i]))
		body.material_override.set_shader_parameter("evolution",Vector2(seed_value,age))
		body.show()
		living.append(i)
	for i in living: set_blockers(i)

## Die drei stärksten überlappenden Sonnenstrahlkegel liefern den zusätzlichen Lichtverlust.
func set_blockers(i: int):
	var best = Vector3.ZERO
	var ids = Vector3i(-1,-1,-1)
	for j in living:
		if i==j: continue
		var delta = centers[j]-centers[i]
		var along = delta.dot(sunlight)
		var radius = radii[j].y
		var reach = radius+radii[i].y
		if along < -reach: continue
		var side2 = maxf(0.0,delta.length_squared()-along*along)
		var score = concentration[j]*radius*maxf(0,1.0-side2/(reach*reach))*clampf(1.0+along/reach,0.0,1.0)
		if score<=best.z: continue
		if score>best.x:
			best = Vector3(score,best.x,best.y)
			ids = Vector3i(j,ids.x,ids.y)
		elif score>best.y:
			best = Vector3(best.x,score,best.y)
			ids = Vector3i(ids.x,j,ids.y)
		else:
			best.z = score
			ids.z = j
	var mat = bodies[i].material_override
	var density = Vector3.ZERO
	for slot in 3:
		var j = ids[slot]
		var sphere = Vector4.ZERO
		if j>=0:
			var delta = centers[j]-centers[i]
			sphere = Vector4(delta.x,delta.y,delta.z,(radii[j].x+radii[j].y+radii[j].z)/3.0)
			density[slot] = concentration[j]
		mat.set_shader_parameter(CASTER_PARAMS[slot],sphere)
	mat.set_shader_parameter("caster_density",density)
