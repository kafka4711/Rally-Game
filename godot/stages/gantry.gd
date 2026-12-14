extends RefCounted
## Lokale Maße in Metern, X quer zur Fahrbahn und +Z zur Anfahrt.
const S = 10.5
const X = Vector3.RIGHT
const Y = Vector3.UP
const Z = Vector3.BACK
const ALLOY = Color(.53,.58,.61)
const RUBBER = Color(.033,.039,.043)
const GOLD = Color(.97,.51,.035)
var tubes = SurfaceTool.new()
var fabric = SurfaceTool.new()

func tube(a,b,r,color = ALLOY):
	var dir = a.direction_to(b)
	var u = dir.cross(X if absf(dir.x)<.8 else Y).normalized()
	var v = dir.cross(u)
	tubes.set_color(color)
	for i in 8:
		var t = i*PI*.25
		var n = u*cos(t)+v*sin(t)
		var m = u*cos(t+PI*.25)+v*sin(t+PI*.25)
		for j in [0,2,1,1,2,3]:
			var normal = n if j%2==0 else m
			tubes.set_normal(normal)
			tubes.add_vertex((a if j<2 else b)+r*normal)

func truss(a,b,side,depth):
	var steps = ceili(a.distance_to(b)/.53)
	for k in [-1,1]:
		for j in [-1,1]:
			var corner = side*k+Z*j*depth
			tube(a+corner,b+corner,.038)
		for i in steps:
			var p = a.lerp(b,float(i)/steps)
			var q = a.lerp(b,float(i+1)/steps)
			var d = 1 if i%2==0 else -1
			tube(p+side*d+Z*k*depth,q-side*d+Z*k*depth,.019)
			tube(p+side*k+Z*d*depth,q+side*k-Z*d*depth,.016)
		tube(a+side*k-Z*depth,a+side*k+Z*depth,.035)
		tube(b+side*k-Z*depth,b+side*k+Z*depth,.035)

func panel(a,b,h,style):
	var steps = ceili(a.distance_to(b)/.085)
	var height = Y*h
	for i in steps:
		for j in [0,2,1,1,2,3]:
			var t = float(i+j%2)/steps
			var y = float(j/2)
			var p = a.lerp(b,t)+height*y
			var slack = sin(t*PI)
			p.y -= .035*slack
			p.z += .012*sin(p.x*19.)+.027*slack
			fabric.set_normal((Z-X*(.23*cos(p.x*19.))).normalized())
			fabric.set_uv(Vector2(t,y))
			fabric.set_uv2(Vector2(style,a.distance_to(b)/h))
			fabric.add_vertex(p)

func lettering(root,caption,center,width):
	for side in [1,-1]:
		var label = Label3D.new()
		label.text = caption
		label.font_size = 192
		label.pixel_size = minf(.0047,width/ThemeDB.fallback_font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,192).x)
		label.outline_size = 0
		label.double_sided = false
		label.modulate = Color("fff7de")
		label.position = center+Z*(.085 if side>0 else -.72)
		label.rotation.y = PI if side<0 else 0.
		label.visibility_range_end = 330*S
		root.add_child(label)

func build(parent,course,index,caption,original = false):
	var root = Node3D.new()
	root.name = "Tor%d"%index
	parent.add_child(root)
	var pos = course.points[index]
	var h = course.direction(index)
	var half = 117./S if original else course.data.roadWidth/(2*S)+1.55
	var upright = 6.85 if original else 5.15
	var check = caption.begins_with("CP")
	var banner_height = 1.55 if original else 1.18
	var top = Y*upright
	root.transform = Transform3D(Basis(Y,-h-PI*.5).scaled(Vector3.ONE*S),Vector3(pos.x,course.height_at(pos.x,pos.y),pos.y))
	tubes.begin(Mesh.PRIMITIVE_TRIANGLES)
	fabric.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in [-1,1]:
		var x = X*k*half
		var base = root.transform*x
		var floor_y = course.height_at(base.x,base.z)
		var foot = x+Y*(floor_y-root.position.y)/S
		if not original: course.add_obstacle(Vector3(base.x,base.z,.36*S),upright*S)
		truss(foot,x+top,X*.235,.225)
		truss(x+top-Y*1.41,x+top-X*k*1.41,(X*k+Y)*.10,.19)
		# Ballast, Schutzmanschetten und reflektierende Gurte am Fuß.
		for j in range(6):
			tube(foot-X*.39+Y*(.06+j*.105),foot+X*.39+Y*(.06+j*.105),.106,RUBBER)
		for j in [-1,1]:
			var p = foot+X*j*.235+Z*.225
			tube(p,p+Y*.98,.066,RUBBER)
			for y in [.27,.72,.84]: tube(p+Y*y,p+Y*(y+.057),.069,GOLD)
		panel(foot-X*.32+Z*.34+Y*.99,foot+X*.32+Z*.34+Y*.99,upright-1.68-foot.y,1.)
		for y in [foot.y+.97,upright-.685]:
			tube(x-X*.32+Y*y+Z*.285,x+X*.32+Y*y+Z*.285,.035)
	truss(top-X*(half+.26),top+X*(half+.26),Y*.30,.23)
	var center = top+Z*.32
	for y in [-1,1]:
		var edge = center+Y*y*(banner_height*.5+.03)
		tube(edge-X*(half+.34),edge+X*(half+.34),.043,RUBBER)
	var lower = center-Y*banner_height*.5
	panel(lower-X*(half+.32),lower+X*(half+.32),banner_height,2. if check else 0.)
	panel(lower-X*(half+.32)-Z*.64,lower+X*(half+.32)-Z*.64,banner_height,2. if check else 0.)
	lettering(root,caption,center,half*1.22)
	var metal = StandardMaterial3D.new()
	metal.vertex_color_use_as_albedo = true
	metal.metallic = .53
	metal.roughness = .38
	tubes.set_material(metal)
	tubes.index()
	var cloth = ShaderMaterial.new()
	cloth.shader = preload("res://stages/gantry.gdshader")
	cloth.set_shader_parameter("grain",preload("res://landscape/bodenrelief.png"))
	fabric.set_material(cloth)
	fabric.index()
	for surface in [tubes,fabric]:
		var node = MeshInstance3D.new()
		node.mesh = surface.commit()
		node.visibility_range_end = 365*S
		root.add_child(node)
