extends SceneTree
## Kontakte mit echten Baumstandorten und Prüfung beider Detailstufen.
var game
var failed = false
# Der Dummy-Renderer speichert keine benutzerdefinierten MultiMesh-Daten.
var gpu = DisplayServer.get_name()!="headless"

func _initialize():
	call_deferred("run")

func check(ok, label):
	print(("OK  " if ok else "FEHLER  ")+label)
	if not ok: failed = true

func strike(obstacle, speed):
	var car = game.car
	car.damage.repair()
	car.reset(Vector2(obstacle.x-car.spec.length*.5-obstacle.z+.5,obstacle.y),0)
	car.sample_road(game.course,0)
	car.vx = speed*car.SCALE
	game.course.circle_contact(car,obstacle)

func find_tree(habitat):
	for cell in game.course.obstacles.values():
		for o in cell:
			if habitat.tree_slots.has(Vector2(o.x,o.y)): return o
	return null

func coverage(pair, index):
	return Vector2(pair[0].multimesh.get_instance_custom_data(index).r,
		pair[1].multimesh.get_instance_custom_data(index).r)

func run():
	game = load("res://main.tscn").instantiate()
	game.save_path = OS.get_temp_dir().path_join("rallye-kronen-%d.cfg" % OS.get_process_id())
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	var shower = game.tree_shower
	var forest = game.forest_cover
	var tree = find_tree(forest)
	var slot = forest.tree_slots[Vector2(tree.x,tree.y)]
	var pair = forest.tree_batches[slot.x]
	strike(tree,17)
	check(shower.changed.is_empty(),"Trockener Baum ohne Niederschlag")
	game.set_weather(game.Weather.SNOW)
	strike(Vector4(510,600,3,7),17)
	strike(tree,-8)
	strike(tree,.1)
	check(shower.changed.is_empty(),"Kein Schauer an Fremdkörpern, beim Wegfahren oder im Stand")
	game.car.damage.enabled = false
	strike(tree,4)
	strike(tree,18)
	check(shower.multimesh.visible_instance_count==1 and shower.changed.size()==1,"Nur ein Ausstoß pro Erschütterung, auch ohne Schäden")
	shower.advance(.15)
	var start = coverage(pair,slot.y) if gpu else Vector2.ZERO
	shower.advance(.8)
	var first = shower.changed[slot]
	check(first>0 and first<1,"Leichter Treffer löst einen Teil der Schneedecke")
	if gpu:
		var state = coverage(pair,slot.y)
		check(is_equal_approx(state.x,first) and state.x>start.x and start.x>0 and state.x==state.y,"Die Schneeschicht nimmt in beiden Detailstufen gemeinsam ab")
	game.place_car(3)
	check(shower.changed[slot]==first,"Checkpoint erhält den Zustand der Krone")
	strike(tree,18)
	shower.advance(1.)
	var second = shower.changed[slot]
	check(second-first>first and second<=1,"Stärkerer Treffer löst mehr Schnee")
	strike(tree,18)
	shower.advance(4.)
	strike(tree,18)
	check(shower.multimesh.visible_instance_count==0 and shower.changed[slot]==1.0,"Erschöpfter Vorrat bleibt leer")
	game.reset_race()
	check(shower.changed.is_empty() and shower.moving.is_empty() and (not gpu or coverage(pair,slot.y)==Vector2.ZERO),"Neustart füllt den Schnee wieder auf")
	game.car.damage.enabled = true
	game.start_race()
	game.state = "racing"
	var car = game.car
	car.reset(Vector2(tree.x-car.spec.length*.5-tree.z-1.,tree.y),0)
	car.sample_road(game.course,0)
	car.vx = 16*car.SCALE
	car.wheel_omega.fill(16/car.spec.tireRadius)
	game._physics_process(1./60)
	check(shower.changed.has(slot) and car.damage.worst>0,"Rennphysik löst Schaden und Schauer gemeinsam aus")
	game.pause_menu()
	var frozen = shower.seconds
	game._physics_process(.3)
	check(shower.seconds==frozen,"Pause hält den Schauer an")
	game.state = "tracks"
	game.set_weather(game.Weather.RAIN)
	strike(tree,12)
	shower.advance(.25)
	check(shower.multimesh.visible_instance_count==1 and shower.changed[slot]==0.0 and (not gpu or shower.multimesh.get_instance_custom_data(0).a==0.0),"Tropfenschauer ohne Änderung der Schneedecke")
	game.set_weather(game.Weather.SNOW)
	check(shower.multimesh.visible_instance_count==0,"Wetterwechsel entfernt laufende Schauer")
	for id in ["maryhill","pikes_peak"]:
		await game.select_course(id)
		var stage_tree = find_tree(game.landscape)
		if stage_tree!=null: strike(stage_tree,15)
		check(stage_tree!=null and shower.changed.size()==1 and shower.multimesh.visible_instance_count==1,"Baumkontakt auf "+id)
	await game.select_course("circuit")
	check(shower.habitat==forest and shower.changed.is_empty(),"Streckenwechsel löst die Bindung an die Bergprüfung")
	DirAccess.remove_absolute(game.save_path)
	game.free()
	quit(1 if failed else 0)
