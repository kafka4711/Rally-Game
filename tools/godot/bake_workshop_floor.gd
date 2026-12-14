extends SceneTree
## Backt die diffuse Umgebungsverdeckung des Hallenbodens aus den echten Werkstattmeshes.
## Aufruf aus dem Repository mit Godot und Grafiktreiber:
## godot --path godot --script ../tools/godot/bake_workshop_floor.gd
const W = 288
const H = 240
const RAYS = 64
const REACH = 2.4
const SIZE = Vector2(18,15)
const TARGET = "res://workshop/floor_visibility.png"

func _initialize():
	call_deferred("bake")

func bake():
	var room = load("res://workshop/garage.tscn").instantiate()
	root.add_child(room)
	var triangles = PackedVector3Array()
	for node in room.get_children():
		if node is MeshInstance3D and node.mesh:
			triangles.append_array(node.transform * node.mesh.get_faces())
		if not node is MultiMeshInstance3D: continue
		var m = node.multimesh
		var faces = m.mesh.get_faces()
		for i in m.instance_count:
			triangles.append_array(m.get_instance_transform(i)*faces)
	var hull = ConcavePolygonShape3D.new()
	hull.backface_collision = true
	hull.set_faces(triangles)
	var collision = CollisionShape3D.new()
	collision.shape = hull
	var body = StaticBody3D.new()
	body.add_child(collision)
	root.add_child(body)
	await physics_frame
	await physics_frame
	var space = body.get_world_3d().direct_space_state
	var ray = PhysicsRayQueryParameters3D.new()
	var result = Image.create_empty(W,H,false,Image.FORMAT_L8)
	var directions = PackedVector3Array()
	for i in RAYS:
		var r = sqrt((i+0.5)/RAYS)
		var phi = i*PI*(3.0-sqrt(5.0))
		directions.append(Vector3(r*cos(phi),sqrt(1.0-r*r),r*sin(phi)))
	for row in H:
		for col in W:
			var uv = Vector2((col+0.5)/W,(row+0.5)/H)-Vector2(0.5,0.5)
			ray.from = Vector3(uv.x*SIZE.x,0.026,uv.y*SIZE.y)
			var rotation = Basis(Vector3.UP,fmod(col*2.39996+row*4.14159,TAU))
			var blocked = 0.0
			for dir in directions:
				ray.to = ray.from+rotation*dir*REACH
				var hit = space.intersect_ray(ray)
				if not hit.is_empty():
					blocked += 1.0-smoothstep(0.0,REACH,ray.from.distance_to(hit.position))
			var visibility = 1.0-blocked/RAYS
			result.set_pixel(col,row,Color(visibility,visibility,visibility))
	var err = result.save_png(TARGET)
	print("Bodenverdeckung · ",W," × ",H," · ",RAYS," Strahlen pro Texel · ",error_string(err))
	quit(0 if err == OK else 1)
