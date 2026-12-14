extends SceneTree
## Langsamer und schneller Treffer mit der Fahrzeugfront, Neustart und Zweitkontakt.
var failed = false

func _initialize():
	call_deferred("run")

func check(ok,title):
	if not ok: failed = true
	print(("OK  " if ok else "FEHLER  ")+title)

func run():
	var game = load("res://main.tscn").instantiate()
	game.save_path = OS.get_temp_dir().path_join("schilder-%d.cfg"%OS.get_process_id())
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	for id in ["circuit","eifel"]:
		await game.select_course(id)
		var c = game.course
		var board = c.boards[4] if id=="eifel" else c.boards[0]
		var pole = c.signs.find_key(board)
		var front = Vector2(board.axis.z,-board.axis.x)
		var car = game.car
		var label = board.nodes[0][0]
		var original = label.transform
		for speed in [3.,25.]:
			game.start_race()
			check(label.transform.is_equal_approx(original) and not board.fallen,"Aufstellung nach Neustart · "+id)
			car.reset(pole-front*(car.collision_half.x+.03)*car.SCALE,front.angle())
			car.vx = front.x*speed*car.SCALE
			car.vy = front.y*speed*car.SCALE
			c.collide(car)
			var residual = car.speed
			check(board.fallen and residual>speed*.85*car.SCALE and residual<speed*car.SCALE,"Nachgiebiger Treffer · "+id)
			c.collide(car)
			check(is_equal_approx(residual,car.speed),"Kein unsichtbares Hindernis")
			var flew = false
			for i in 720:
				board.advance(c,1./120.)
				if board.center.y>board.foot.y+(board.pivot_height+1.)*car.SCALE: flew = true
			check(flew==(speed>7.) and board.resting and not label.transform.is_equal_approx(original),"Fall oder Flug mit Landung bei %.1f m/s"%speed)
			if id=="eifel":
				check(board.meshes.size()==3 and board.nodes.size()==2,"Ortstafel mit beiden Stützen und Schriftzügen")
				for part in board.meshes:
					check(not part[0].get_instance_transform(part[1]).is_equal_approx(part[2]),"Bewegte MultiMesh-Instanz")
	game.free()
	quit(1 if failed else 0)
