extends SceneTree
## Annäherung mit vorgegebener Geschwindigkeit unabhängig von Reifen und Fahrhilfen.
const S = 10.5
const DT = 1.0/60
var failed = false

func _initialize():
	call_deferred("run")

func check(ok, description):
	print(("OK  " if ok else "FEHLER  ")+description)
	if not ok: failed = true

func approach(crowd,p,direction,speed):
	crowd.reset()
	var v = speed*S*direction
	var car = {"vx":v.x,"vy":v.y,"spec":{"width":2.0*S,"length":4.5*S}}
	var start = 0.0
	var height = 0.0
	var dived = false
	for i in range(-120,1):
		var center = p.start+v*DT*i
		car.x = center.x
		car.y = center.y
		crowd.update(DT,car)
		if p.state=="dive": dived = true
		if p.state=="flee":
			if start==0: start = center.distance_to(p.start)/S
			var lift = p.lift if DisplayServer.get_name()=="headless" else p.mesh.get_instance_transform(p.index).origin.y-p.ground
			height = maxf(height,lift/S)
	var clearance = absf(direction.cross(p.pos-p.start))/S
	var over_band = p.has("road") and p.target==p.retreat
	check(start>0 and not dived and (height>.6 if over_band else height<.05) and clearance>1.6,
		"%.0f km/h · Reaktion bei %.1f m · Sprunghöhe %.2f m · seitlicher Abstand %.2f m" % [speed*3.6,start,height,clearance])
	var pos = p.pos
	car.x += 400*S
	car.vx = 0
	car.vy = 0
	crowd.update(0,car)
	check(p.pos==pos,"Pause hält die Bewegung an")
	for i in 600: crowd.update(DT,car)
	check(p.pos.is_equal_approx(p.start) and p.state in ["road","watch"],"Rückkehr auf den Ausgangsplatz")
	return start

func check_dive(crowd,p,direction):
	crowd.reset()
	var v = direction*22*S
	var car = {"vx":v.x,"vy":v.y,"heading":direction.angle()+PI,"spec":{"width":2.0*S,"length":4.5*S}}
	var offset = direction.orthogonal()*.15*S
	var gap = 0.0
	for tick in 120:
		var center = p.start+offset-direction*2.25*S-v*(.68-tick*DT)
		car.x = center.x
		car.y = center.y
		crowd.update(DT,car)
		if tick==0:
			check(p.state=="dive","Späte Annäherung bei Rückwärtsfahrt löst einen Hechtsprung aus")
		if tick==24:
			var frozen = p.frame
			crowd.update(0,car)
			check(frozen==p.frame and p.state=="dive","Pause friert den Flug ein")
		if tick==41:
			gap = absf(direction.cross(p.pos-center))/S
		if tick==55:
			check(p.state=="dive" and p.pos.is_equal_approx(p.target),"Abfangen und Liegenbleiben am Ziel")
	check(gap>2.5 and p.state=="crowd","Aufstehen nach dem Hechtsprung · seitlicher Abstand bei Ankunft %.2f m" % gap)
	car.x += 400*S
	car.vx = 0.0
	car.vy = 0.0
	for i in 420: crowd.update(DT,car)
	check(p.pos.is_equal_approx(p.start),"Nach dem Aufstehen zur Gruppe zurückkehren")

func check_skin():
	var clips = preload("res://landscape/spectator_clips.gd")
	var poses = preload("res://assets/fan_poses.res")
	var data = preload("res://assets/fan4.res").surface_get_arrays(0)
	var pos = data[Mesh.ARRAY_VERTEX]
	var bone = data[Mesh.ARRAY_TEX_UV]
	var colors = data[Mesh.ARRAY_COLOR]
	var floor_y = INF
	var air = 0.0
	var palm = INF
	var rows = []
	rows.resize(15)
	# Die gleichen gewichteten Knochenmatrizen wie im Vertex-Shader auf ebenem Boden.
	for k in clips.INTERVALS+1:
		var frame = int(clips.frame(clips.DIVE,float(k)/clips.INTERVALS))
		for j in rows.size():
			var c = poses.get_pixel(j*3+1,frame)
			rows[j] = Vector4(c.r,c.g,c.b,c.a)
		var minimum = INF
		for j in pos.size():
			var i = int(bone[j].x)
			var r = rows[int(bone[j].y)].lerp(rows[i],colors[j].a)
			var y = r.dot(Vector4(pos[j].x,pos[j].y,pos[j].z,1))
			minimum = minf(minimum,y)
			if i==5 or i==11: palm = minf(palm,y)
		air = maxf(air,minimum)
		floor_y = minf(floor_y,minimum)
	check(floor_y>-.025 and air>.4 and palm<.02,
		"Hechtsprung · Bodenfreiheit im Flug %.2f m · tiefster Punkt %.3f m · Handkontakt %.3f m" % [air,floor_y,palm])

func run():
	check_skin()
	var game = load("res://main.tscn").instantiate()
	game.save_path = OS.get_temp_dir().path_join("rallye-publikum-%d.cfg" % OS.get_process_id())
	root.add_child(game)
	var crowd = game.scenery.crowd
	var runners = crowd.people.filter(func(p): return p.has("road"))
	var models = {}
	var separation = INF
	for p in crowd.people:
		models[p.mesh.mesh] = true
		for other in runners:
			if p.start!=other.start: separation = minf(separation,p.retreat.distance_to(other.retreat)/S)
	check(models.size()==5 and runners.size()==25 and crowd.people.size()==457,
		"Fünf Modelle und alle Zuschauer des Rundkurses")
	check(separation>0.6,"Freie Landeplätze am Band · Mindestabstand %.2f m" % separation)
	var obstacles = {}
	var circuit = preload("res://scripts/course.gd").new()
	for cell in circuit.obstacles.values():
		for c in cell: obstacles[Vector2(c.x,c.y)] = true
	check(obstacles.size()==circuit.data.colliders.size()-(crowd.people.size()-runners.size())
		and not circuit.data.people.any(func(p): return obstacles.has(Vector2(p.x,p.y))),
		"Keine unsichtbaren Zuschauerhindernisse · %d feste Hindernisse" % obstacles.size())
	var runner = runners[0]
	var direction = runner.start.direction_to(runner.retreat).orthogonal()
	check_dive(crowd,runner,direction)
	var slow = approach(crowd,runner,direction,9.0)
	var fast = approach(crowd,runner,-direction,40.0)
	check(fast>slow*2,"Frühere Reaktion bei schneller Anfahrt aus der Gegenrichtung")
	approach(crowd,runner,runner.start.direction_to(runner.retreat),22.0)
	var watcher = crowd.people.filter(func(p): return not p.has("road"))[0]
	approach(crowd,watcher,-Vector2.from_angle(watcher.view),18.0)
	crowd.reset()
	check(crowd.people.all(func(p): return p.pos==p.start and p.cheer==0.0),"Neustart setzt alle Zuschauer zurück")
	var film = game.menu_film
	var menu = film.crowd
	var time = menu.elapsed
	var jumpers = {}
	for i in 100:
		film.advance(0.1)
		for p in menu.people:
			if p.state=="flee": jumpers[p.start] = true
	check(menu.people.size()>=40 and not jumpers.is_empty() and is_equal_approx(menu.elapsed-time,10*film.SLOW_MOTION),
		"Menüfilm · %d Zuschauer · %d weichen in zehn Sekunden Zeitlupe aus" % [menu.people.size(),jumpers.size()])
	DirAccess.remove_absolute(game.save_path)
	game.free()
	quit(1 if failed else 0)
