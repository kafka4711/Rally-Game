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
var ground_at: Callable
var slopes = PackedVector2Array()
var sample_clock = 0.0
var shadow_origins = PackedVector4Array()
var shadow_dimensions = PackedVector4Array()
var shadow_phase = PackedVector4Array()
var projector = MeshInstance3D.new()
var shadow_material = ShaderMaterial.new()
var world_shadows = true:
	set(value):
		world_shadows = value
		last_draw = -INF
		if not value: projector.hide()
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
	var quad = QuadMesh.new()
	quad.size = Vector2(2,2)
	projector.mesh = quad
	projector.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	projector.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	shadow_material.shader = preload("res://scripts/dust_world_shadow.gdshader")
	shadow_material.render_priority = -110
	shadow_material.set_shader_parameter("cells",CELLS)
	shadow_material.set_shader_parameter("sun_direction",sunlight)
	projector.material_override = shadow_material
	add_child(projector)
	RenderingServer.instance_set_ignore_culling(projector.get_instance(),true)
	add_to_group("dust_shadows")
	world_shadows = get_tree().get_meta("dust_shadows",true)
	slopes.resize(LIMIT)
	shadow_origins.resize(LIMIT)
	shadow_dimensions.resize(LIMIT)
	shadow_phase.resize(LIMIT)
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
	sample_clock = 0.0
	birth.fill(-INF)
	living.clear()
	projector.hide()
	for body in bodies: body.hide()
	last_draw = -INF

func set_sun(sun: DirectionalLight3D, dusk = false):
	sunlight = sun.global_basis.z.normalized()
	shadow_material.set_shader_parameter("sun_direction",sunlight)
	for body in bodies:
		var mat = body.material_override
		mat.set_shader_parameter("sun_direction",sunlight)
		mat.set_shader_parameter("sunlight",sun.light_color)
		mat.set_shader_parameter("sun_energy",sun.light_energy)
		mat.set_shader_parameter("sky_energy",0.24 if dusk else 1.0)
	last_draw = -INF

func feed(dt: float, now: float, origin: Vector3, velocity: Vector2, strength: float, pigment: Color):
	if strength<=0.0:
		carry = 0.0
		return
	# Bei zügiger Fahrt auch im Halbgas dicht benachbarte Wirbel säen. Die Radlast steuert ihre Dichte.
	carry += dt*smoothstep(0.0,0.35,strength)*minf(5.8,2.2+velocity.length()*0.26)
	while carry>=1.0:
		carry -= 1.0
		spawn(now,origin/S,velocity,strength,pigment)

func spawn(now: float, origin_m: Vector3, velocity: Vector2, strength: float, pigment: Color):
	var i = next
	next = (next+1)%LIMIT
	var side = velocity.normalized().orthogonal()*rng.randf_range(-0.88,0.88)
	source[i] = origin_m+Vector3(side.x,0,side.y)
	drift[i] = Vector3(velocity.x*0.19+side.x,0,velocity.y*0.19+side.y)
	slopes[i] = Vector2.INF
	birth[i] = now
	seeds[i] = rng.randf()
	energy[i] = strength
	bodies[i].material_override.set_shader_parameter("soil",pigment)
	last_draw = -INF

func _process(_dt):
	if not is_visible_in_tree() or clock==last_draw: return
	var slope_blend = 1.0-exp(-10.0*maxf(0.0,clock-sample_clock))
	sample_clock = clock
	last_draw = clock
	living.clear()
	for i in LIMIT:
		var age = clock-birth[i]
		var body = bodies[i]
		if age<0.0 or age>=LIFE:
			body.hide()
			continue
		var seed_value = seeds[i]
		var phase = Vector2(seed_value,age)
		var spread = (0.78+1.50*sqrt(age)+age*0.56)*(0.86+0.29*seed_value)
		radii[i] = Vector3(spread*1.18,spread*(0.89+0.20*seed_value),spread*1.05)
		var center = source[i]+drift[i]*(1.0-exp(-1.7*age))/1.7+Vector3(
			(0.65+0.42*seed_value)*age,0,0.19*age+0.36*sin(1.3*age+seed_value*TAU)*age)
		var slope = Vector2.ZERO
		if ground_at.is_valid():
			var ground: Vector3 = ground_at.call(center.x*S,center.z*S)
			center.y = ground.y/S
			slope = Vector2(ground.x,ground.z)
			if slopes[i].is_finite(): slope = slopes[i].lerp(slope,slope_blend)
		center.y += 0.14*radii[i].y
		centers[i] = center
		slopes[i] = slope
		concentration[i] = (0.22+1.15*energy[i])*smoothstep(0.0,0.44,age)*(1.0-smoothstep(2.0,LIFE,age))
		var r = radii[i]
		var basis = Basis(Vector3(1,slope.x,0)*r.x,Vector3.UP*r.y,Vector3(0,slope.y,1)*r.z)
		body.transform = Transform3D(basis.scaled(Vector3.ONE*S),center*S)
		var mat = body.material_override
		# Bei überlappenden transparenten Körpern bleibt die Zeichenreihenfolge während der Kamerafahrt stabil.
		mat.render_priority = 4+posmod(i-next,LIMIT)
		mat.set_shader_parameter("shape",Vector4(r.x,r.y,r.z,concentration[i]))
		mat.set_shader_parameter("evolution",phase)
		mat.set_shader_parameter("ground_slope",slope)
		body.show()
		living.append(i)
	for i in living: set_blockers(i)
	projector.visible = world_shadows and not living.is_empty()
	if projector.visible: update_world_shadow()

func update_world_shadow():
	var lower = Vector3.INF
	var upper = -Vector3.INF
	for slot in living.size():
		var i = living[slot]
		var c = centers[i]
		var r = radii[i]
		var g = slopes[i]
		var extent = Vector3(r.x,r.y+absf(g.x)*r.x+absf(g.y)*r.z,r.z)
		lower = lower.min(c-extent)
		upper = upper.max(c+extent)
		shadow_origins[slot] = Vector4(c.x,c.y,c.z,concentration[i])
		shadow_dimensions[slot] = Vector4(r.x,r.y,r.z,0)
		shadow_phase[slot] = Vector4(g.x,g.y,seeds[i],clock-birth[i])
	shadow_material.set_shader_parameter("count",living.size())
	shadow_material.set_shader_parameter("lower_bound",lower)
	shadow_material.set_shader_parameter("upper_bound",upper)
	shadow_material.set_shader_parameter("origins",shadow_origins)
	shadow_material.set_shader_parameter("dimensions",shadow_dimensions)
	shadow_material.set_shader_parameter("ground_phase",shadow_phase)

## Die drei stärksten überlappenden Sonnenstrahlkegel liefern den zusätzlichen Lichtverlust.
func set_blockers(i: int):
	var best = Vector3.ZERO
	var cutoff = 0.0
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
		cutoff = maxf(cutoff,minf(best.z,score))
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
			density[slot] = concentration[j]*smoothstep(0.0,0.20,(best[slot]-cutoff)/maxf(best[slot],0.0001))
		mat.set_shader_parameter(CASTER_PARAMS[slot],sphere)
	mat.set_shader_parameter("caster_density",density)
