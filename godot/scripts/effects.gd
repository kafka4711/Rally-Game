extends Node3D
## Feste MultiMesh-Puffer. Nur Geburt und Ablauf eines Partikels benötigen CPU-Arbeit.
const CAPACITY = 4000
const DUST_LIMIT = 400
const MAX_LIFE = 3.4
var skids: MultiMesh
var clouds: MultiMesh
var dust = ShaderMaterial.new()
var cursor = 0
var prior = PackedVector3Array()
var prior_surface = ["","","",""]
var carry = PackedFloat64Array([0,0,0,0])
var heat = PackedFloat64Array([0,0,0,0])
var clock = 0.0
var births = PackedFloat64Array()
var next = 0
var active = 0
var rng = RandomNumberGenerator.new()
var linear_color: bool

func batch(geometry, material, count, custom = false):
	var node = MultiMeshInstance3D.new()
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	var multi = MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.use_custom_data = custom
	multi.mesh = geometry
	multi.instance_count = count
	multi.visible_instance_count = 0
	node.multimesh = multi
	if custom: node.extra_cull_margin = 18*10.5
	return multi

func _ready():
	linear_color = RenderingServer.get_current_rendering_method() != "gl_compatibility"
	var mat = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	var plane = PlaneMesh.new()
	plane.size = Vector2.ONE
	skids = batch(plane,mat,CAPACITY)
	dust.shader = preload("res://scripts/dust.gdshader")
	dust.set_shader_parameter("volume_atlas",preload("res://landscape/staubvolumen.png"))
	# Ein Achteck spart transparente Eckpixel bei dicht überlappenden Wolken.
	var sprite = SurfaceTool.new()
	sprite.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 8:
		for v in [Vector2.ZERO,Vector2.from_angle((i+0.5)*TAU/8)*0.54,Vector2.from_angle((i+1.5)*TAU/8)*0.54]:
			sprite.set_uv(Vector2(0.5+v.x,0.5-v.y))
			sprite.add_vertex(Vector3(v.x,v.y,0))
	clouds = batch(sprite.commit(),dust,DUST_LIMIT,true)
	births.resize(DUST_LIMIT)

func set_sun(sun: DirectionalLight3D):
	dust.set_shader_parameter("sun_direction",sun.global_basis.z.normalized())
	dust.set_shader_parameter("sunlight",sun.light_color)
	dust.set_shader_parameter("sun_energy",sun.light_energy)

func clear():
	cursor = 0
	active = 0
	next = 0
	clock = 0.0
	prior.clear()
	prior_surface.fill("")
	carry.fill(0.0)
	heat.fill(0.0)
	skids.visible_instance_count = 0
	clouds.visible_instance_count = 0

func update(dt, car):
	clock += dt
	while active > 0:
		var oldest = posmod(next-active,DUST_LIMIT)
		if clock-births[oldest] < MAX_LIFE: break
		clouds.set_instance_color(oldest,Color.TRANSPARENT)
		active -= 1
	if active == 0:
		next = 0
		clouds.visible_instance_count = 0
	if prior.size() != 4:
		prior.resize(4)
		prior.fill(Vector3.INF)
	var front = Vector2.from_angle(car.heading)
	var right = Vector2(-front.y,front.x)
	for i in 4:
		var surface = car.wheel_surface[i]
		if car.airborne or car.wheel_load[i] <= 0 or surface == null:
			prior[i] = Vector3.INF
			carry[i] = 0
			heat[i] = 0
			continue
		var point = Vector2(car.x,car.y)+(front*car.wheel_x[i]+right*car.wheel_y[i])*car.SCALE
		var pos = Vector3(point.x,car.road_height[i]*car.SCALE,point.y)
		var slide = car.wheel_slide_speed[i]
		var scrub = smoothstep(0.75,7.8,slide)
		var loose = surface.dust != null
		var loaded = clampf(car.wheel_load[i]/(car.spec.mass*car.G*0.25),0.0,1.3)
		var rolling = smoothstep(1.0,23.0,car.speed/car.SCALE)
		var strength = minf(1.0,(0.28*rolling+scrub*0.92)*sqrt(loaded))
		var heating = smoothstep(2.4,9.5,slide)*sqrt(loaded) if not loose else 0.0
		heat[i] = lerpf(heat[i],heating,1.0-exp(-dt*(6.0 if heating>heat[i] else 3.0)))
		if not loose: strength = heat[i]*smoothstep(1.0,4.0,slide)
		if surface.name == "Wiese": strength *= 0.32
		var connected = prior[i].is_finite() and prior_surface[i] == surface.name and prior[i].distance_to(pos)<6.0*car.SCALE
		if not connected: carry[i] = 0.0
		if connected and scrub > 0.12 and surface.skid:
			var tone = Color(surface.skid).lightened((1.0-scrub)*0.23)
			add_mark(prior[i],pos,tone)
		var emitted = carry[i]+dt*strength*(21.0 if loose else 17.0)
		for j in floori(emitted):
			var t = (1.0-carry[i]+j)/maxf(0.00001,emitted-carry[i])
			var origin = prior[i].lerp(pos,clampf(t,0,1)) if connected else pos
			var coarse = loose and rng.randf()<0.29
			var tint = Color(surface.dust).lerp(Color("#b1acaa"),0.66) if loose else Color("#b2b4b8")
			if surface.name == "Wiese": tint = Color("#998365")
			var out = right*signf(car.wheel_y[i])*(0.6+rng.randf()*1.3)
			var kick = Vector2.from_angle(car.heading+car.steer_wheel[i])*(1.1+minf(slide,24.0)*0.24)*signf(car.wheel_omega[i])
			var launch = Vector2(car.vx,car.vy)/car.SCALE*0.19+out-kick
			emit_puff(origin,launch,tint,strength,0 if coarse else (1 if loose else 2))
		carry[i] = fposmod(emitted,1.0)
		prior[i] = pos
		prior_surface[i] = surface.name
	update_clock(clock)

func update_clock(seconds: float):
	dust.set_shader_parameter("plume_clock",fposmod(seconds,16.0))

func emit_puff(pos: Vector3, launch: Vector2, tint: Color, strength: float, layer: int):
	var life = rng.randf_range(0.52,0.90) if layer == 0 else rng.randf_range(1.75,MAX_LIFE)
	var slot = next
	next = (next+1)%DUST_LIMIT
	active = mini(active+1,DUST_LIMIT)
	births[slot] = clock
	clouds.set_instance_transform(slot,Transform3D(Basis(Vector3.UP,-launch.angle()),pos))
	var pigment = tint.srgb_to_linear() if linear_color else tint
	pigment.a = (0.20+0.46*strength)*(0.62 if layer == 2 else 1.0)
	clouds.set_instance_color(slot,pigment)
	clouds.set_instance_custom_data(slot,Color(fposmod(clock,16.0),layer+rng.randf_range(0.001,0.999),life,launch.length()))
	clouds.visible_instance_count = maxi(clouds.visible_instance_count,slot+1)

func add_mark(a, b, color):
	var delta = b-a
	var length = delta.length()
	if length < 0.22 or length > 60: return
	var front = delta.normalized()
	var right = front.cross(Vector3.UP).normalized()
	var basis = Basis(front*(length+0.2),right.cross(front),right*4.5)
	skids.set_instance_transform(cursor,Transform3D(basis,(a+b)*0.5+Vector3.UP*0.43))
	skids.set_instance_color(cursor,color)
	cursor = (cursor+1)%CAPACITY
	skids.visible_instance_count = mini(CAPACITY,skids.visible_instance_count+1)
