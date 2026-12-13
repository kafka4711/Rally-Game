extends RefCounted
## Lokale Koordinaten der Strecke bzw. Schieferkehre. Nur die Figuren selbst sind in Metern modelliert.
const S = 10.5
const MODELS = [preload("res://assets/fan0.res"), preload("res://assets/fan1.res"),
	preload("res://assets/fan2.res"), preload("res://assets/fan3.res"), preload("res://assets/fan4.res")]
const CLOTHES = preload("res://landscape/spectator.gdshader")
const CHEER_RANGE = 43.0*S
var people: Array
var elapsed = 0.0
var height_at: Callable
var film: bool
var cells = []

static func palette(values):
	var result = PackedVector3Array()
	for value in values:
		var color = Color(value)
		result.append(Vector3(color.r,color.g,color.b))
	return result

func _init(parent, positions: Array, ground: Callable, menu = false):
	film = menu
	height_at = ground
	people = positions.duplicate(true)
	if not film: reserve_landings()
	var material = ShaderMaterial.new()
	material.shader = CLOTHES
	material.set_shader_parameter("jackets",palette(["c93e35","e2a537","2a6893","1b323e","c9d4df","30785b",
		"763a4a","528292","343d51","d25a34","d7b857","666486"]))
	material.set_shader_parameter("denim",palette(["2a303d","344662","4d5966","303532","625442"]))
	material.set_shader_parameter("faces",palette(["f1b08a","c28259","f1bb99","a5664b","794635","e6a478"]))
	var rng = RandomNumberGenerator.new()
	rng.seed = 7021 if menu else 8013
	var groups = {}
	for p in people:
		p.start = Vector2(p.x,p.y)
		p.view = p.facing
		p.outfit = rng.randi_range(0,359)
		p.build = rng.randf_range(0.90,1.14)
		p.rate = rng.randf_range(4.0,6.7)
		p.delay = rng.randf_range(0.0,0.27)
		p.retreat = Vector2(p.home.x,p.home.y) if p.has("road") else p.start
		var cell = Vector2i((p.start/(48.0*S)).floor())
		if not groups.has(cell): groups[cell] = []
		groups[cell].append(p)
	for key in groups:
		var members = groups[key]
		var center = (Vector2(key)+Vector2(0.5,0.5))*48.0*S
		cells.append({"center":center,"members":members,"moving":false})
		members.sort_custom(func(a,b): return a.outfit < b.outfit)
		for style in mini(members.size(),MODELS.size()):
			var mm = MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			# Compatibility multipliziert die Scheitelpunktfarbe mit der Instanzfarbe.
			mm.use_colors = true
			mm.mesh = MODELS[style]
			mm.instance_count = ceili(float(members.size()-style)/MODELS.size())
			var batch = MultiMeshInstance3D.new()
			batch.multimesh = mm
			batch.material_override = material
			batch.visibility_range_end = 145*S
			batch.extra_cull_margin = 1.0*S
			parent.add_child(batch)
			for i in mm.instance_count:
				var p = members[style+i*MODELS.size()]
				mm.set_instance_color(i,Color.WHITE)
				p.mesh = mm
				p.index = i
	reset()

# Im Streckenexport lagen die Rückzugsorte hinter der letzten Reihe.
# Die Springer brauchen freie Lücken direkt am Band, ohne durch die Menge zu laufen.
func reserve_landings():
	for p in people:
		if not p.has("road"): continue
		var back = Vector2(p.home.x,p.home.y)
		var landing = back+Vector2.from_angle(p.home.facing)*26
		var closest = null
		var distance = 7.5
		for other in people:
			if other.has("road"): continue
			var d = landing.distance_to(Vector2(other.x,other.y))
			if d<distance:
				distance = d
				closest = other
		if closest:
			landing = Vector2(closest.x,closest.y)
			closest.x = back.x
			closest.y = back.y
		p.home.x = landing.x
		p.home.y = landing.y

func reset():
	elapsed = 0.0
	for p in people:
		p.state = "road" if p.has("road") else "watch"
		p.idle = 0.0
		p.cheer = 0.0
		p.rot = p.view
		p.pos = p.start
		set_ground(p)
		pose(p,0.0,0.0)

func set_ground(p):
	p.x = p.pos.x
	p.y = p.pos.y
	p.ground = height_at.call(p.x,p.y)

func pose(p, lift, stride):
	var basis = Basis(Vector3.UP,-p.rot).scaled_local(Vector3(p.build,1,p.build)*p.height*S)
	p.lift = lift
	var position = Vector3(p.x,p.ground+p.lift,p.y)
	p.mesh.set_instance_transform(p.index,Transform3D(basis,position))
	p.mesh.set_instance_custom_data(p.index,Color(fposmod(elapsed*p.rate+p.phase,TAU*10),p.cheer,stride,p.outfit))

func move(p, target, fleeing):
	p.origin = p.pos
	p.target = target
	p.t = 0.0
	p.idle = 0.0
	p.state = "flee" if fleeing else "return"
	var distance = p.pos.distance_to(target)/S
	p.crossing = not film and p.has("road") and (target if fleeing else p.pos)==p.retreat
	p.duration = maxf(0.43,distance/6.2) if fleeing else maxf(0.4,distance/1.65)
	if p.crossing:
		# Auf den letzten zwei Metern abbremsen, beim Rückweg zuerst über das Band.
		p.air_span = 1.0 if distance<=2.0 else 2.0/distance
		p.duration = 0.61+maxf(0.0,distance-2.0)/(6.2 if fleeing else 1.65)
	p.cheer = 0.0

func advance(p,dt):
	p.t += dt
	var f = minf(1,p.t/p.duration)
	var fleeing = p.state=="flee"
	var travel = f
	if p.crossing:
		var from_band = maxf(0,p.duration-p.t) if fleeing else p.t
		var progress = minf(1,from_band/0.61)*p.air_span
		if p.duration>0.61:
			progress += clampf((from_band-0.61)/(p.duration-0.61),0,1)*(1-p.air_span)
		travel = 1-progress if fleeing else progress
	p.pos = p.target if f>=1 else p.origin.lerp(p.target,travel)
	set_ground(p)
	var dir = (p.target-p.origin).angle()
	p.rot = lerp_angle(p.rot,dir,1.0-exp(-dt*17.0))
	# Auf langen Wegen erst anlaufen und dann über das Band springen.
	var crossing = p.crossing
	var air = minf(p.duration,0.61 if crossing else 0.46)
	var takeoff = (1.0-air/p.duration) if fleeing else 0.0
	var jump = clampf((f-takeoff)*p.duration/air,0,1)
	var first = fleeing and p.duration-air>0.36 and p.t<0.36
	if first: jump = p.t/0.36
	var stride = -(p.t*(16.0 if fleeing else 8.0)+0.01)
	var lift = absf(sin(stride))*0.048*S
	if (fleeing or crossing) and jump>0 and jump<1:
		stride = jump
		var apex = 0.28 if first else (0.92 if crossing else 0.38)
		lift = 4.0*jump*(1.0-jump)*S*apex
	if f>=1:
		p.state = "crowd" if fleeing else ("road" if p.has("road") else "watch")
		stride = 0.0
		lift = 0.0
	pose(p,lift,stride)

func update(dt, car):
	if dt<=0: return
	elapsed += dt
	var center = Vector2(car.x,car.y)
	var velocity = Vector2(car.vx,car.vy)
	var speed = velocity.length()
	var direction = velocity.normalized()
	var range_limit = maxf(CHEER_RANGE,speed*1.65+6*S)
	var limit_squared = pow(range_limit+36*S,2)
	for cell in cells:
		if not cell.moving and center.distance_squared_to(cell.center)>limit_squared: continue
		cell.moving = false
		for p in cell.members:
			var delta = p.pos-center
			var distance = delta.length()
			var watching = p.state=="watch" or p.state=="road"
			if distance>range_limit and watching and p.cheer==0.0: continue
			var forward = delta.dot(direction)
			var lateral = direction.cross(delta)
			var lead = (0.74 if film else 1.35)+p.delay
			var approaching = speed>S and forward>0 and forward<speed*lead+car.spec.length*0.5
			# In der engen Menükehre schneidet die Tangente durch das Geländer.
			# Dort räumt nur die vorderste Reihe den Seitenstreifen.
			var danger = not film and approaching and absf(lateral)<car.spec.width*0.5+1.6*S
			var clearance = speed*lead+3*S if film else speed*1.65+6*S
			var clearing = p.has("road") and (distance<5.4*S or (approaching and distance<clearance))
			var pursued = p.state=="crowd" and danger and forward<speed*0.68+3*S
			if pursued or ((watching or p.state=="return") and (clearing or danger or distance<3.2*S)):
				# Bei einem Quersteher kann der übliche Rückzugsort selbst in der Fahrlinie liegen.
				var blocked = danger and absf(direction.cross(p.retreat-center))<car.spec.width*0.5+1.6*S
				if p.has("road") and not pursued and not blocked and p.pos.distance_to(p.retreat)>0.5*S:
					move(p,p.retreat,true)
				else:
					var away = Vector2(-direction.y,direction.x)*(1 if lateral>=0 else -1)
					if speed<S: away = delta.normalized() if distance>0.01 else -Vector2.from_angle(p.view)
					move(p,p.pos+away*S*2.85,true)
			if p.state=="flee" or p.state=="return":
				advance(p,dt)
				cell.moving = true
				continue
			if p.state=="crowd":
				cell.moving = true
				var clear = 31.0*S if film else 82.0*S
				p.idle = p.idle+dt if distance>clear and center.distance_to(p.start)>clear else 0.0
				if p.idle>1.6+p.delay:
					move(p,p.start,false)
					continue
			var near = distance<CHEER_RANGE
			p.cheer = lerpf(p.cheer,float(near),1-exp(-4.0*dt))
			var facing = p.home.facing if p.state=="crowd" and p.has("road") else p.view
			p.rot = lerp_angle(p.rot,(-delta).angle() if near else facing,1-exp(-5.0*dt))
			if not near and p.cheer<0.002:
				p.cheer = 0.0
				p.rot = facing
			var wave = maxf(0,sin(elapsed*p.rate+p.phase))
			pose(p,p.cheer*wave*wave*(1.37 if p.outfit%3==0 else 0.18),0.0)
			if p.cheer>0.0: cell.moving = true
