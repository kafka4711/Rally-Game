extends SceneTree
## Erzeugt eine temporäre Editorszene aus denselben Flächen und Lampen wie im Spiel.
## Danach in der Backszene „Raumlicht“ auswählen und „Lightmaps backen“ anklicken.
const SCENE = "res://workshop/gi_backszene.tscn"
const TARGET = "res://workshop/raumlicht.lmbake"

func _initialize():
	call_deferred("run")

func run():
	var room = preload("res://workshop/interior.gd").new()
	room.environment = Environment.new()
	room.scale = Vector3.ONE * room.SCALE
	root.add_child(room)
	var scene = Node3D.new()
	scene.name = "Werkstatt"
	scene.scale = room.scale
	root.add_child(scene)
	for child in room.get_children():
		if child is MeshInstance3D or child is Light3D or child is LightmapGI:
			child.reparent(scene, false)
			child.owner = scene
	# Zusätzliche Messstellen im freien Raum versorgen das Fahrzeug auf der Bühne.
	for x in [-2.5, 0.0, 2.5]:
		for z in [-1.4, 1.4]:
			for y in [0.85, 2.35]:
				var probe = LightmapProbe.new()
				probe.position = Vector3(x,y,z)
				scene.add_child(probe)
				probe.owner = scene
	var gi = scene.get_node("Raumlicht")
	if not ResourceLoader.exists(TARGET):
		gi.light_data = LightmapGIData.new()
		if ResourceSaver.save(gi.light_data,TARGET,ResourceSaver.FLAG_CHANGE_PATH) != OK:
			quit(1)
			return
	gi.light_data = load(TARGET)
	var packed = PackedScene.new()
	var err = packed.pack(scene)
	if err == OK: err = ResourceSaver.save(packed,SCENE)
	print("Backszene: ",error_string(err))
	quit(0 if err == OK else 1)
