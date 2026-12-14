extends RefCounted
## Schilder in Metern, Vorderseite +Z. Farbflächen und Piktogramme bestehen aus Polygonen.
const YELLOW = "ffc32c"
const INK = "131716"
const WHITE = "f1f0e9"
const RED = "ca2225"
const METAL = "868e89"
var tool: SurfaceTool
var finish = ShaderMaterial.new()

func _init():
	finish.shader = preload("res://stages/eifel/signs.gdshader")
	finish.set_shader_parameter("patina",preload("res://stages/eifel/patina.png"))

func disc(radius,center = Vector2.ZERO):
	var points = PackedVector2Array()
	for i in 48: points.append(center+Vector2.from_angle(i*TAU/48)*radius)
	return points

func rounded(w,h,r):
	var points = PackedVector2Array()
	for i in 4:
		var corner = Vector2(1 if i in [0,3] else -1,1 if i<2 else -1)
		var center = corner*Vector2(w*.5-r,h*.5-r)
		for j in 6: points.append(center+Vector2.from_angle((i+j*.2)*PI*.5)*r)
	return points

func layer(points: PackedVector2Array,tint,z):
	tool.set_color(Color(tint).srgb_to_linear())
	var normal = Vector3.BACK if z>=0 else Vector3.FORWARD
	tool.set_normal(normal)
	var triangles = Geometry2D.triangulate_polygon(points)
	if z>=0: triangles.reverse()
	for i in triangles: tool.add_vertex(Vector3(points[i].x,points[i].y,z))

func plate(points,tint):
	layer(points,METAL,-.04)
	layer(points,tint,0.)
	tool.set_color(Color(METAL).srgb_to_linear())
	for i in points.size():
		var a = Vector3(points[i].x,points[i].y,0.)
		var b = Vector3(points[i-1].x,points[i-1].y,0.)
		var rim = Vector3.FORWARD*.04
		tool.set_normal((a-b).cross(Vector3.BACK).normalized())
		for p in [a,b+rim,b,a,a+rim,b+rim]: tool.add_vertex(p)

func stripe(a: Vector2,b: Vector2,w,tint,z):
	var side = a.direction_to(b).orthogonal()*w*.5
	layer([a+side,b+side,b-side,a-side],tint,z)

func mesh(kind):
	tool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_material(finish)
	# Halbe Abmessungen für den Randabstand aller Farbschichten.
	# Bei Kreisen und Dreiecken bleibt die zweite Komponente null.
	if kind in ["town","exit"]:
		tool.set_uv2(Vector2(1.18,.595))
		plate(rounded(2.36,1.19,.095),YELLOW)
		layer(rounded(2.29,1.12,.071),INK,.005)
		layer(rounded(2.21,1.04,.045),YELLOW,.010)
		if kind=="exit":
			stripe(Vector2(-1.1,.035),Vector2(1.1,.035),.025,INK,.015)
			stripe(Vector2(-.87,-.47),Vector2(.87,-.01),.075,RED,.052)
	elif kind in ["30","70","end"]:
		tool.set_uv2(Vector2(.46,0.))
		plate(disc(.46),WHITE)
		layer(disc(.446),RED if kind!="end" else INK,.005)
		layer(disc(.354 if kind!="end" else .426),WHITE,.01)
		if kind=="end":
			for i in range(-2,3):
				var center = Vector2(1,-1)*i*.042
				var offset = Vector2(.275,.275)
				stripe(center-offset,center+offset,.028,INK,.05)
	elif kind.begins_with("bend"):
		tool.set_uv2(Vector2(.385,.425))
		plate(rounded(.77,.85,.042),WHITE)
		var sign_x = 1 if kind=="bend_right" else -1
		var arrow = PackedVector2Array()
		for p in [Vector2(-.33,.4),Vector2(.04,.4),Vector2(.36,0),Vector2(.04,-.4),Vector2(-.33,-.4),Vector2(-.01,0)]:
			arrow.append(Vector2(p.x*sign_x,p.y))
		layer(arrow,RED,.007)
	else:
		tool.set_uv2(Vector2.ZERO)
		var triangle = PackedVector2Array([Vector2(0,.69),Vector2(-.61,-.37),Vector2(.61,-.37)])
		plate(triangle,WHITE)
		layer(Transform2D.IDENTITY.scaled(Vector2.ONE*.959)*triangle,RED,.005)
		layer(Transform2D.IDENTITY.scaled(Vector2.ONE*.704)*triangle,WHITE,.01)
		if kind=="pedestrian":
			layer(disc(.06,Vector2(.03,.208)),INK,.014)
			for seg in [[.01,.14,-.035,-.026,.092],[-.04,-.01,.11,-.19,.06],
					[-.04,-.01,-.16,-.19,.057],[.01,.1,.17,-.014,.042],[0.,.11,-.16,.035,.042]]:
				stripe(Vector2(seg[0],seg[1]),Vector2(seg[2],seg[3]),seg[4],INK,.016)
		else:
			var s = 1 if kind=="right" else -1
			stripe(Vector2(-.102*s,-.18),Vector2(-.102*s,.018),.089,INK,.014)
			stripe(Vector2(-.11*s,-.01),Vector2(.028*s,.133),.087,INK,.016)
			layer([Vector2(-.022*s,.20),Vector2(.161*s,.12),Vector2(.048*s,.00)],INK,.018)
	tool.index()
	return tool.commit()

func lettering(board,world,pose,words,width,y):
	var label = Label3D.new()
	label.name = "Beschriftung"
	label.text = words
	label.font_size = 256
	label.outline_size = 0
	label.shaded = true
	label.modulate = Color("33312b")
	label.pixel_size = width*world.S/ThemeDB.fallback_font.get_string_size(words,HORIZONTAL_ALIGNMENT_LEFT,-1,label.font_size).x
	label.transform = pose.translated_local(Vector3(0,y,.031)*world.S)
	label.visibility_range_end = 200*world.S
	world.add_child(label)
	board.attach_node(label)

func place(stage,m,kind,side = 1):
	var world = stage.world
	var key = "sign_"+kind
	if not world.meshes.has(key): world.meshes[key] = mesh(kind)
	var town = kind in ["town","exit"]
	var bend = kind.begins_with("bend")
	var height = 2.19 if town else (1.13 if bend else 2.02)
	var offset = 4.12 if town else (3.66 if m>830 and m<1150 else 3.92)
	var pos = stage.foot(m,side*offset)
	# Die Tafeln im Bogen zeigen in Richtung der Anfahrt.
	var ahead = stage.foot(m,0.)-stage.foot(m-18,0.)
	var rot = Basis(Vector3.UP,-atan2(ahead.z,ahead.x)-PI*.5)
	var pose = Transform3D(rot,pos+Vector3.UP*height*world.S)
	var board = world.course.sign_board(pos,rot.x,height+(.6 if town else .46),38. if town else 14.)
	world.sign_parts[pose.origin] = board
	world.part(key,pose.origin,Vector3.ONE,rot)
	for x in ([-.79,.79] if town else [0.]):
		var base = pos+(rot.x*x-rot.z*.086)*world.S
		world.part("signpost",base,Vector3(1.,height,1.),rot)
		world.sign_parts[base] = board
		board.post(world.course,base)
	match kind:
		"town":
			lettering(board,world,pose,"Mühlenbach",1.98,.12)
			lettering(board,world,pose,"Vulkaneifel",1.06,-.265)
		"exit":
			lettering(board,world,pose,"Höhenhof  2 km  ↑",1.83,.278)
			lettering(board,world,pose,"Mühlenbach",1.72,-.237)
		"30","70","end":
			lettering(board,world,pose,"30" if kind=="end" else kind,.50,0.)

func install(stage):
	for entry in [[171,"right"],[418,"left"],[595,"left"],[735,"70"],[830,"town"],
			[859,"30"],[902,"pedestrian"],[1101,"end"],[1150,"exit"],
			[1285,"right"],[1402,"right"],[1588,"left"],[1708,"right"],
			[1885,"left"],[2150,"right"],[2400,"right"],[2895,"left"],[3130,"right"],
			[3440,"left"],[3720,"right"],[3970,"left"],[4100,"right"],[4340,"left"],[4895,"right"]]:
		place(stage,entry[0],entry[1])
	for entry in [[515,1],[945,-1],[1052,1],[1205,1],[1475,-1],[1660,1],[1780,-1],[1970,1],[4050,1],[4210,-1],[4420,1],[4980,-1]]:
		for j in 3:
			place(stage,entry[0]+j*9,"bend_left" if entry[1]==1 else "bend_right",entry[1])
