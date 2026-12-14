extends Node3D
## Staub und Spuren teilen die vier Bodenkontakte. Die Wolken bewegen sich auf der GPU.
const DUST_LIMIT = 640
const MAX_LIFE = 5.4
var spray
var snow = false
var sediment = Vector4.ZERO
var wake = preload("res://scripts/dust_wake.gd").new()
var tracks = preload("res://scripts/tire_trail.gd").new()
var project_ground: Callable
var clouds: MultiMesh
var dust = ShaderMaterial.new()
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

func make_clouds(geometry):
	var node = MultiMeshInstance3D.new()
	node.material_override = dust
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	var multi = MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.use_custom_data = true
	multi.mesh = geometry
	multi.instance_count = DUST_LIMIT
	multi.visible_instance_count = 0
	node.multimesh = multi
	node.extra_cull_margin = 28*10.5
	return multi

func _ready():
	linear_color = RenderingServer.get_current_rendering_method() != "gl_compatibility"
	add_child(tracks)
	add_child(wake)
	dust.render_priority = 38
	dust.shader = preload("res://scripts/dust.gdshader")
	dust.set_shader_parameter("volume_atlas",preload("res://landscape/staubvolumen.png"))
	# Ein Achteck spart transparente Eckpixel bei dicht überlappenden Wolken.
	var sprite = SurfaceTool.new()
	sprite.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 8:
		for v in [Vector2.ZERO,Vector2.from_angle((i+0.5)*TAU/8)*0.54,Vector2.from_angle((i+1.5)*TAU/8)*0.54]:
			sprite.set_uv(Vector2(0.5+v.x,0.5-v.y))
			sprite.add_vertex(Vector3(v.x,v.y,0))
	clouds = make_clouds(sprite.commit())
	births.resize(DUST_LIMIT)

func bind_ground(original):
	tracks.material.set_shader_parameter("aggregate",original.get_node("Teil8").mesh.surface_get_material(0).albedo_texture)

func set_sun(sun: DirectionalLight3D, dusk = false):
	wake.set_sun(sun,dusk)
	dust.set_shader_parameter("sky_energy",0.24 if dusk else 1.0)
	dust.set_shader_parameter("sun_direction",sun.global_basis.z.normalized())
	dust.set_shader_parameter("sunlight",sun.light_color)
	dust.set_shader_parameter("sun_energy",sun.light_energy)

func set_precipitation(water):
	var on = water!=null
	snow = on and water.snow
	if on and not spray:
		spray = preload("res://weather/spray.gd").new()
		add_child(spray)
	if spray:
		spray.visible = on
		spray.material_override.set_shader_parameter("snow",snow)
	clear()

func clear():
	sediment = Vector4.ZERO
	if spray: spray.clear()
	tracks.clear()
	wake.clear()
	active = 0
	next = 0
	clock = 0.0
	prior.clear()
	prior_surface.fill("")
	carry.fill(0.0)
	heat.fill(0.0)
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
	var source = Vector3.ZERO
	var source_color = Color(0,0,0,0)
	var loose_weight = 0.0
	for i in 4:
		var surface = car.wheel_surface[i]
		if car.airborne or car.wheel_load[i] <= 0 or surface == null:
			tracks.interrupt(i)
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
		var strength = minf(1.0,(0.49*rolling+scrub*0.92)*sqrt(loaded))
		var heating = smoothstep(2.4,9.5,slide)*sqrt(loaded) if not loose else 0.0
		heat[i] = lerpf(heat[i],heating,1.0-exp(-dt*(6.0 if heating>heat[i] else 3.0)))
		if not loose: strength = heat[i]*smoothstep(1.0,4.0,slide)
		if surface.name == "Wiese": strength *= 0.32
		var connected = prior[i].is_finite() and prior_surface[i] == surface.name and prior[i].distance_to(pos)<6.0*car.SCALE
		if not connected:
			carry[i] = 0.0
			tracks.interrupt(i)
		if snow or (surface.skid and (loose or scrub>0.12)):
			var slope = car.road_slope[i]
			if project_ground.is_valid():
				var ground = project_ground.call(point.x,point.y)
				pos.y = ground.y
				slope = Vector2(ground.x,ground.z)
			var tire_side = Vector2.from_angle(car.heading+car.steer_wheel[i]).orthogonal()
			var half_width = clampf((car.spec.width/car.SCALE-car.spec.trackFront)*0.47,0.104,0.142)
			var lateral = tire_side
			if connected:
				var traveled = point-Vector2(prior[i].x,prior[i].z)
				if traveled.length_squared()>0.0001: lateral = traveled.normalized().orthogonal()
			# Die quer gleitende Aufstandsfläche besitzt in Fahrtrichtung ebenfalls eine Ausdehnung.
			var footprint = Vector2(half_width*tire_side.dot(lateral),0.082*tire_side.cross(lateral)).length()
			var side = Vector3(lateral.x,slope.dot(lateral),lateral.y)*footprint*car.SCALE*1.30
			var pressure = clampf(sqrt(loaded)*(0.18+0.82*scrub),0.0,1.0)
			var mark = 2 if surface.name=="Wiese" else (1 if loose else 0)
			tracks.stamp(i,pos,side,pressure,3 if snow else mark)
		else: tracks.interrupt(i)
		if spray and spray.visible:
			var pool = car.wheel_pool[i]
			var flow = .78*smoothstep(.6,12.0 if loose else 16.0,car.speed/car.SCALE)
			var wet_force = minf(1.0,(flow+.60*scrub)*sqrt(loaded))
			# Feiner Straßenschmutz baut sich langsamer auf als Matsch.
			var rate = (.22 if loose else .038)*wet_force*(1.0+.85*pool)
			if not snow: sediment[i] += (1.0-sediment[i])*(1.0-exp(-rate*dt))
			var amount = dt*wet_force*(42+24*pool)
			var velocity = Vector2(car.vx,car.vy)
			if velocity.length()<car.SCALE*.1: velocity = front
			for j in floori(carry[i]+amount):
				var t = (1.0-carry[i]+j)/maxf(.00001,amount)
				var origin = prior[i].lerp(pos,t) if connected else pos
				spray.burst(origin,velocity,right*signf(car.wheel_y[i]),car.road_slope[i],wet_force,pool,loose,clock)
			carry[i] = fposmod(carry[i]+amount,1.0)
			prior[i] = pos
			prior_surface[i] = surface.name
			continue
		if loose and strength>0.0:
			loose_weight += strength
			source += pos*strength
			source_color += Color(surface.dust)*strength
		var emitted = carry[i]+dt*strength*(21.0 if loose else 17.0)
		for j in floori(emitted):
			var t = (1.0-carry[i]+j)/maxf(0.00001,emitted-carry[i])
			var origin = prior[i].lerp(pos,clampf(t,0,1)) if connected else pos
			var coarse = loose and rng.randf()<0.24
			var tint = Color(surface.dust).lerp(Color("#b1acaa"),0.66) if loose else Color("#b2b4b8")
			if surface.name == "Wiese": tint = Color("#998365")
			if coarse: tint = tint.darkened(0.15)
			var out = right*signf(car.wheel_y[i])*(0.6+rng.randf()*1.3)
			var kick = Vector2.from_angle(car.heading+car.steer_wheel[i])*(1.1+minf(slide,24.0)*0.24)*signf(car.wheel_omega[i])
			var launch = Vector2(car.vx,car.vy)/car.SCALE*0.19+out-kick
			emit_puff(origin,launch,tint,strength,0 if coarse else (1 if loose else 2),car.road_slope[i])
		carry[i] = fposmod(emitted,1.0)
		prior[i] = pos
		prior_surface[i] = surface.name
	var pigment = (source_color/maxf(loose_weight,0.001)).lerp(Color("#aca9a7"),0.71)
	wake.feed(dt,clock,source/maxf(loose_weight,0.001),Vector2(car.vx,car.vy)/car.SCALE,loose_weight*0.25,pigment)
	update_clock(clock)

func update_clock(seconds: float):
	if spray and spray.visible: spray.tick(seconds)
	wake.clock = seconds
	dust.set_shader_parameter("plume_clock",fposmod(seconds,16.0))

func emit_puff(pos: Vector3, launch: Vector2, tint: Color, strength: float, layer: int, slope: Vector2 = Vector2.ZERO):
	var life = rng.randf_range(0.52,0.90) if layer == 0 else rng.randf_range(3.4,MAX_LIFE)
	if layer == 2: life = rng.randf_range(1.75,3.4)
	var slot = next
	next = (next+1)%DUST_LIMIT
	active = mini(active+1,DUST_LIMIT)
	births[slot] = clock
	var basis = Basis(Vector3.UP,-launch.angle())
	basis.x.y = slope.dot(Vector2(basis.x.x,basis.x.z))
	basis.z.y = slope.dot(Vector2(basis.z.x,basis.z.z))
	clouds.set_instance_transform(slot,Transform3D(basis,pos))
	var pigment = tint.srgb_to_linear() if linear_color else tint
	pigment.a = (0.20+0.46*strength)*0.62 if layer == 2 else (0.24+0.48*strength)*(1.0 if layer==0 else 0.69)
	clouds.set_instance_color(slot,pigment)
	clouds.set_instance_custom_data(slot,Color(fposmod(clock,16.0),layer+rng.randf_range(0.001,0.999),life,launch.length()))
	clouds.visible_instance_count = maxi(clouds.visible_instance_count,slot+1)
