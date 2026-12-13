extends RefCounted
## Lokale Koordinaten der Strecke bzw. Schieferkehre. Nur die Figuren selbst sind in Metern modelliert.
const S = 10.5
const Clips = preload("res://landscape/spectator_clips.gd")
const POSES = preload("res://assets/fan_poses.res")
const MODELS = [preload("res://assets/fan0.res"), preload("res://assets/fan1.res"),
	preload("res://assets/fan2.res"), preload("res://assets/fan3.res"), preload("res://assets/fan4.res")]
const CLOTHES = preload("res://landscape/spectator.gdshader")
const CHEER_RANGE = 43.0*S
const DIVE_WINDOW = .77
const DIVE_RANGE = 3.35*S
const GESTURES = [Clips.LEFT,Clips.RIGHT,Clips.BOTH,Clips.APPLAUSE]
var people: Array
var elapsed = 0.0
var height_at: Callable
var film: bool
var cells = []
var root
var umbrellas

static func palette(values):
	var result = PackedVector3Array()
	for value in values:
		var color = Color(value)
		result.append(Vector3(color.r,color.g,color.b))
	return result

func _init(parent, positions: Array, ground: Callable, menu = false):
	root = parent
	film = menu
	height_at = ground
	people = positions.duplicate(true)
	if not film: reserve_landings()
	var material = ShaderMaterial.new()
	material.shader = CLOTHES
	material.set_shader_parameter("poses",ImageTexture.create_from_image(POSES))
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

func set_rain(on):
	if on and not umbrellas:
		umbrellas = preload("res://weather/umbrellas.gd").new(people)
		root.add_child(umbrellas)
	if umbrellas: umbrellas.visible = on
	reset()

func reset():
	elapsed = 0.0
	for p in people:
		p.state = "road" if p.has("road") else "watch"
		p.idle = 0.0
		p.cheer = 0.0
		p.rot = p.view
		p.pos = p.start
		set_ground(p)
		standing(p)

func set_ground(p):
	p.x = p.pos.x
	p.y = p.pos.y
	p.ground = height_at.call(p.x,p.y)

func pose(p, lift, frame, second = 0.0, blend = 0.0, slope = 0.0):
	var basis = Basis(Vector3.UP,-p.rot)*Basis(Vector3.BACK,slope)
	basis = basis.scaled_local(Vector3(p.build,1,p.build)*p.height*S)
	p.lift = lift
	p.frame = second if blend>.5 else frame
	var position = Vector3(p.x,p.ground+lift,p.y)
	var transform = Transform3D(basis,position)
	p.mesh.set_instance_transform(p.index,transform)
	var holding = false
	if umbrellas and umbrellas.visible and p.has("umbrella"):
		holding = p.state=="watch" or p.state=="crowd"
		if not holding: transform.basis = Basis().scaled(Vector3.ZERO)
		umbrellas.multimesh.set_instance_transform(p.umbrella,transform)
	p.mesh.set_instance_custom_data(p.index,Color(frame,second,blend,p.outfit+(360 if holding else 0)))

func standing(p):
	var phase = (elapsed*p.rate+p.phase)/TAU
	var idle = Clips.frame(Clips.IDLE,fposmod(.43*phase,1.0))
	var clip = GESTURES[p.outfit%GESTURES.size()]
	if umbrellas and umbrellas.visible and p.has("umbrella"): clip = Clips.LEFT
	var intensity = p.cheer*.5*(1+smoothstep(-.8,.15,sin(phase*1.8+p.phase)))
	if p.outfit%7==0: intensity *= .25
	pose(p,0.0,idle,Clips.frame(clip,fposmod(phase,1.0)),intensity)

func move(p, target, fleeing, dive = false):
	p.origin = p.pos
	p.target = target
	p.t = 0.0
	p.idle = 0.0
	p.state = "dive" if dive else ("flee" if fleeing else "return")
	p.distance = p.pos.distance_to(target)/S
	p.crossing = not film and p.has("road") and (target if fleeing else p.pos)==p.retreat
	p.cheer = 0.0
	p.start_rot = p.rot
	p.start_frame = p.frame
	if dive:
		p.duration = Clips.DIVE_SECONDS
		return
	p.span = minf(p.distance,2.0) if p.crossing else 0.0
	p.air = .61 if p.crossing else 0.0
	p.gait = Clips.RUN if fleeing else Clips.WALK
	p.cycle = (Clips.RUN_CYCLE if fleeing else Clips.WALK_CYCLE)*p.height*p.build
	# Beim Abdrücken und Abbremsen nur die halbe Geschwindigkeit im Mittel.
	p.run_time = (p.distance-p.span)/(5.4 if fleeing else 1.62)
	p.ramp = minf(.16,p.run_time*.5)
	p.duration = p.run_time+p.ramp+p.air

func dive_pose(p):
	var t = p.t
	# Erst Gewicht verlagern, dann gleichmäßig fliegen und beim Bodenkontakt ausgleiten.
	var d = .07*pow(t/.14,2) if t<.14 else .07+minf(t-.14,.47)*1.59
	if t>.61: d += .1827*(1.0-pow(1.0-minf(1,(t-.61)/.25),2))
	p.pos = p.origin.lerp(p.target,d)
	p.rot = lerp_angle(p.start_rot,(p.target-p.origin).angle(),smoothstep(0,.19,t))
	set_ground(p)
	# Beim Abfangen liegen Hände und Knie auch an Böschungen auf derselben Schräge.
	var reach = Vector2.from_angle(p.rot)*S*.78
	var rise = height_at.call(p.x+reach.x,p.y+reach.y)-height_at.call(p.x-reach.x,p.y-reach.y)
	var tilt = clampf(atan2(rise,2*reach.length()),-.48,.48)
	tilt *= smoothstep(.34,.60,t)*(1-smoothstep(1.15,1.68,t))
	pose(p,0,Clips.frame(Clips.DIVE,t/p.duration),p.start_frame,1-smoothstep(0,.10,t),tilt)

func steps(p):
	var fleeing = p.state=="flee"
	var t = p.t if fleeing else p.duration-p.t
	var on_band = p.air>0 and t>=p.duration-p.air
	var distance = 0.0
	var lift = 0.0
	var frame = 0.0
	var blend = 0.0
	if on_band:
		var u = (t-p.duration+p.air)/p.air
		distance = p.distance-p.span*(1-u)
		lift = 4*u*(1-u)*.74*S
		frame = Clips.frame(Clips.VAULT,u if fleeing else 1-u)
	else:
		var travel = t-p.ramp*.5
		if t<p.ramp: travel = .5*t*t/p.ramp
		elif t>p.run_time: travel = p.run_time-.5*pow(p.duration-p.air-t,2)/p.ramp
		distance = (p.distance-p.span)*travel/maxf(p.run_time,.001)
		var path = distance if fleeing else p.distance-distance
		frame = Clips.frame(p.gait,fposmod(path/p.cycle,1.0))
		blend = 1-smoothstep(0,.12,minf(t,p.duration-p.air-t))
	var f = clampf(distance/maxf(.001,p.distance),0,1)
	p.pos = p.origin.lerp(p.target,f if fleeing else 1-f)
	p.rot = lerp_angle(p.start_rot,(p.target-p.origin).angle(),smoothstep(0,.24,p.t))
	set_ground(p)
	pose(p,lift,frame,p.start_frame if p.t<.12 else 0,blend)

func advance(p,dt):
	p.t = minf(p.duration,p.t+dt)
	if p.t>=p.duration:
		p.pos = p.target
		p.state = ("road" if p.has("road") else "watch") if p.state=="return" else "crowd"
		set_ground(p)
		standing(p)
	elif p.state=="dive":
		dive_pose(p)
	else:
		steps(p)

# Auf der Schieferkehre ist der Fluchtweg zum freien Rand vorgegeben.
# Wer seitlich genug Platz hat, kann näher am vorbeidriftenden Wagen stehen bleiben.
func clear_gravel(p, distance, forward, lateral, speed, front, flank):
	var in_path = absf(lateral)<flank+.65*S
	var lead = (.48 if in_path else .08)+p.delay*.2
	var reach = front+speed*lead
	var approaching = speed>S and forward>0 and forward<reach and distance<reach+3*S
	if distance>3.2*S and not approaching: return
	var dive = in_path and approaching and speed>3*S and p.pos.distance_to(p.retreat)>2.6*S
	move(p,p.retreat,true,dive)

func update(dt, car):
	if dt<=0: return
	elapsed += dt
	var center = Vector2(car.x,car.y)
	var velocity = Vector2(car.vx,car.vy)
	var speed = velocity.length()
	var direction = velocity.normalized()
	# Bei einem Drift zählt auch die seitlich ausschwenkende Karosserie.
	var facing_car = Vector2.from_angle(car.heading) if "heading" in car else direction
	var along = absf(facing_car.dot(direction))
	var across = absf(facing_car.cross(direction))
	var front = .5*(along*car.spec.length+across*car.spec.width)
	var flank = .5*(along*car.spec.width+across*car.spec.length)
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
			var approaching = speed>S and forward>0 and forward<speed*lead+front
			# In der engen Menükehre schneidet die Tangente durch das Geländer.
			# Dort räumt nur die vorderste Reihe den Seitenstreifen.
			var danger = not film and approaching and absf(lateral)<flank+1.6*S
			var clearance = speed*lead+3*S if film else speed*1.65+6*S
			var clearing = p.has("road") and (distance<5.4*S or (approaching and distance<clearance))
			var pursued = p.state=="crowd" and danger and forward<speed*DIVE_WINDOW+front
			# Bis die Front den Standort erreicht, muss auch das hintere Bein frei sein.
			var time_left = (forward-front)/maxf(speed,1.0)
			var urgent = danger and speed>3*S and absf(lateral)<flank+.65*S and time_left<DIVE_WINDOW
			var away = Vector2(-direction.y,direction.x)*(1 if lateral>=0 else -1)
			if speed<S: away = delta.normalized() if distance>0.01 else -Vector2.from_angle(p.view)
			var escaping = p.state=="flee" and (p.target-p.pos).dot(away)<.45*S
			if film and p.has("road") and p.road.has("on_gravel"):
				if p.state=="road" or p.state=="return":
					clear_gravel(p,distance,forward,lateral,speed,front,flank)
			elif urgent and (watching or pursued or p.state=="return" or escaping):
				move(p,p.pos+away*DIVE_RANGE,true,true)
			elif pursued or ((watching or p.state=="return") and (clearing or danger or distance<3.2*S)):
				# Bei einem Quersteher kann der übliche Rückzugsort selbst in der Fahrlinie liegen.
				var escape_side = (p.retreat-center).dot(away)
				var blocked = danger and (absf(escape_side)<flank+1.6*S or (absf(lateral)>.5*S and escape_side<0))
				if p.has("road") and not pursued and not blocked and p.pos.distance_to(p.retreat)>0.5*S:
					move(p,p.retreat,true)
				else:
					move(p,p.pos+away*S*2.85,true)
			if p.state=="flee" or p.state=="return" or p.state=="dive":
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
			standing(p)
			if p.cheer>0.0: cell.moving = true
