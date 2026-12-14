extends SceneTree
## Vergleichbare Kontakte mit einem festen Stamm und allen Fahrzeugmodellen, Größen in SI.
const Course = preload("res://scripts/course.gd")
const Car = preload("res://scripts/car.gd")
const Setup = preload("res://workshop/setup.gd")
var failed = false
var course = Course.new(false)
var origin = Vector2(500,500)
var surface = Course.DATA.data.surfaces.road
var idle = {"steer":0,"gas":0,"brake":0,"handbrake":false}

func check(ok, label):
	print(("OK  " if ok else "FEHLER  ")+label)
	if not ok: failed = true

func strike(spec, speed, offset = 0.0, angle = 0.0):
	var car = Car.new(Setup.build(spec,{}))
	car.reset(origin,angle)
	var obstacle = origin+Vector2(spec.length*0.5+0.24*Car.SCALE,offset*Car.SCALE).rotated(angle)
	course.obstacles.clear()
	course.add_obstacle(Vector3(obstacle.x,obstacle.y,0.12*Car.SCALE))
	car.vx = cos(angle)*speed*Car.SCALE
	car.vy = sin(angle)*speed*Car.SCALE
	car.wheel_omega.fill(speed/spec.tireRadius)
	car.update(1.0/30,idle,surface,Vector2.ZERO,course.collide)
	return car

func _initialize():
	call_deferred("run")

func run():
	for spec in Car.VEHICLES.data.values():
		var tap = strike(spec,0.9)
		var slow = strike(spec,7.0)
		var fast = strike(spec,17.0)
		var offset = strike(spec,17.0,0.76,0.9)
		check(tap.damage.worst == 0 and slow.damage.worst>0 and fast.damage.worst>slow.damage.worst,
			spec.name+" · schnellere Treffer hinterlassen mehr bleibende Stauchung")
		check(fast.vx < 0 and absf(fast.yaw_rate)<0.02 and fast.speed < 17*Car.SCALE,
			"Zentraler Stoß baut Energie ab und prallt ohne Drehimpuls zurück")
		check(absf(offset.yaw_rate)>1 and offset.damage.wheel_wear[1]>offset.damage.wheel_wear[0]
			and offset.damage.engine_loss>0 and absf(offset.damage.alignment[1])>0.005,"Versetzter Stoß dreht den Wagen, verstellt die Spur und schädigt den Antrieb")
		var glancing = Car.new(spec)
		glancing.vx = 24*Car.SCALE
		glancing.vy = 0.7*Car.SCALE
		glancing.damage.contact(glancing,Vector2(0,0.8),Vector2.UP)
		check(glancing.damage.worst==0 and glancing.vx > 23*Car.SCALE,"Flaches Streifen erhält die Tangentialgeschwindigkeit")
		var side = Car.new(spec)
		side.vy = 13*Car.SCALE
		side.damage.contact(side,Vector2(side.wheel_x[3],spec.width/(2*Car.SCALE)),Vector2.UP)
		check(side.damage.dents[7].w>0 and side.damage.engine_loss==0 and side.damage.wheel_wear[3]>side.damage.wheel_wear[0],
			"Seitentreffer staucht die Türzone und belastet das rechte Hinterrad")
		var rear = Car.new(spec)
		rear.vx = -13*Car.SCALE
		rear.damage.contact(rear,Vector2(-spec.length/(2*Car.SCALE),-0.42),Vector2.RIGHT)
		check(rear.damage.dents[2].w>0 and rear.damage.engine_loss==0,"Hecktreffer bleibt von der vorderen Motorzone getrennt")
		var airborne = Car.new(spec)
		airborne.reset(origin,0)
		airborne.airborne = true
		var circuit = Course.new()
		airborne.z = circuit.height_at(origin.x,origin.y)+9*Car.SCALE
		airborne.vx = 17*Car.SCALE
		circuit.circle_contact(airborne,Vector4(origin.x+spec.length*0.5,origin.y,2,4))
		check(airborne.damage.worst==0 and airborne.x==origin.x,"Wagen überspringt ein niedriges Hindernis")
		var pole = Car.new(spec)
		pole.vx = 17*Car.SCALE
		pole.damage.contact(pole,Vector2(spec.length/(2*Car.SCALE),0),Vector2.LEFT,1.0/pole.damage.POST_MASS)
		check(pole.damage.worst < 0.001 and pole.vx > 16.8*Car.SCALE,"Leichter Leitpfosten gibt nach")
		check_bodywork(spec,fast.damage,side)
		var depth = fast.damage.worst
		fast.damage.contact(fast,Vector2(spec.length/(2*Car.SCALE),0),Vector2.LEFT)
		check(fast.damage.worst==depth,"Sich lösender Kontakt richtet keinen weiteren Schaden an")
		fast.reset(origin,0)
		var good = Car.new(spec)
		var gas = idle.duplicate()
		gas.gas = 1.0
		for i in 180:
			fast.update(1.0/60,gas,surface,Vector2.ZERO)
			good.update(1.0/60,gas,surface,Vector2.ZERO)
		check(fast.speed < good.speed*0.92 and fast.damage.worst==depth,"Schaden bleibt beim Zurücksetzen bestehen und mindert die Beschleunigung")
		good.damage.land_wheel(good,0,2)
		check(good.damage.wheel_wear[0]==0,"Normale Landung bleibt im Federweg")
		good.damage.land_wheel(good,0,9)
		check(good.damage.wheel_wear[0]>0 and good.damage.wheel_wear[1]==0,"Harte Landung beansprucht das aufsetzende Rad")
		var sturdy = Car.new(spec)
		sturdy.damage.enabled = false
		sturdy.vx = 17*Car.SCALE
		sturdy.damage.contact(sturdy,Vector2(spec.length/(2*Car.SCALE),0),Vector2.LEFT)
		sturdy.damage.land_wheel(sturdy,0,9)
		check(sturdy.vx < 0 and sturdy.damage.worst == 0 and sturdy.damage.engine_loss == 0 and sturdy.damage.wheel_wear[0] == 0
			and sturdy.damage.revision == 0,"Ohne Schadensmodell prallt der Wagen ab, bleibt aber unbeschädigt")
		fast.damage.repair()
		check(fast.damage.worst==0 and fast.damage.engine_loss==0 and fast.damage.wheel_wear[1]==0,
			"Reparatur stellt alle Schadensgrößen zurück")
	quit(1 if failed else 0)


func check_bodywork(spec, damage, side):
	var scene = load("res://assets/"+spec.id+".scn")
	var player = scene.instantiate()
	var ghost = scene.instantiate()
	root.add_child(player)
	var body = player.get_node("Body")
	var view = preload("res://damage/bodywork.gd").new(body,Car.SCALE)
	var panel = body.find_children("*","MeshInstance3D",true,false)[0]
	var other = ghost.get_node(player.get_path_to(panel))
	var prepared = panel.get_active_material(0)
	check(prepared is ShaderMaterial and prepared.get_shader_parameter("dent_count") == 0,"Karosserie vor dem ersten Treffer vorbereitet")
	view.update(damage)
	check(panel.get_active_material(0) == prepared and prepared.get_shader_parameter("dent_count") > 0
		and other.get_active_material(0) is StandardMaterial3D,
		"Verformung betrifft nur das getroffene Modell")
	if spec.id in ["wrc","wrc27"]:
		var details = body.find_child("Anbauteile")
		var ready = details!=null
		var decals = 0
		var coated = false
		var light = false
		for node in body.find_children("*","MeshInstance3D",true,false):
			for i in node.mesh.get_surface_count():
				var original = node.mesh.surface_get_material(i)
				var active = node.get_active_material(i)
				if original.resource_name=="carpaint":
					coated = active.get_shader_parameter("coat")>0
				if original.transparency==BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR and active.get_shader_parameter("single_decal"):
					decals += 1
				if node==details:
					ready = ready and active.get_shader_parameter("dent_count")>0
					if original.emission_enabled: light = active.get_shader_parameter("glow")>0
		check(ready and light and coated and decals==2,spec.name+" · verformbare Anbauteile, Lichtleiter, Klarlack und zwei begrenzte Startnummern")
		var hubs = player.find_children("Radnabe","MeshInstance3D",true,false)
		check(hubs.size()==4 and hubs.all(func(n): return n.mesh==hubs[0].mesh and n.get_parent().get_parent().name.begins_with("Wheel")),
			spec.name+" · alle vier Radnaben teilen sich ein Gitter und folgen den Rädern")
	side.vx = 17*Car.SCALE
	side.damage.contact(side,Vector2(spec.length/(2*Car.SCALE),-0.42),Vector2.LEFT)
	view.update(side.damage)
	var dents = prepared.get_shader_parameter("dents")
	var anchors = prepared.get_shader_parameter("anchors")
	check(prepared.get_shader_parameter("dent_count") == 2 and dents[0] == side.damage.dents[0]
		and dents[1] == side.damage.dents[7] and anchors[1] == side.damage.centers[7],
		"Front- und Seitenschaden erreichen die GPU ohne leere Zonen")
	side.damage.repair()
	view.update(side.damage)
	check(panel.get_active_material(0) == prepared and prepared.get_shader_parameter("dent_count") == 0,
		"Reparatur stellt die Form mit denselben vorbereiteten Materialien wieder her")
	player.free()
	ghost.free()
