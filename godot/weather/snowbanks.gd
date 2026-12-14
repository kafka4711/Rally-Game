extends RefCounted
## Seitlich verdrängter Lockerschnee. Die Wälle liegen auf dem weichen Bankett.
const S = 10.5
const PROFILE = [Vector2(-.73,-.14),Vector2(-.39,.31),Vector2(-.17,.82),
	Vector2(.02,1.),Vector2(.33,.74),Vector2(.64,.32),Vector2(1.05,-.18)]

static func dress(parent, course, enabled):
	var banks = parent.get_node_or_null("Schneewaelle")
	if banks:
		banks.visible = enabled
		return
	if not enabled: return
	var line = PackedVector2Array()
	var half: float
	if course:
		line = course.points
		half = course.data.roadWidth*.5
	else:
		# Die Schieferkehre beschreibt ihre Mittellinie in Metern.
		for i in ceili(parent.length):
			var p = parent.center(i)
			line.append(Vector2(p.x,p.z)*S)
		half = parent.ROAD_EDGE*S
	var open = course and course.open_stage
	var mesh = SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var index = 0
	var n = line.size()
	for side in [-1,1]:
		var start = index
		for i in n:
			var prev = line[maxi(0,i-1) if open else (i+n-1)%n]
			var next = line[mini(n-1,i+1) if open else (i+1)%n]
			var outward = prev.direction_to(next).orthogonal()*side
			var center = line[i]+outward*(half+.62*S)
			var ground: Vector3
			if not course:
				ground = Vector3(0,parent.spectator_ground(center.x,center.y),0)
			elif course.id!="circuit":
				ground = course.ground_at(center.x,center.y)
			else:
				ground = course.rendered_ground(center.x,center.y)
			var phase = center.dot(Vector2(.83,.57))/S+2.7*sin(center.dot(Vector2(-.57,.83))*.22/S)
			var height = clampf(.20+.21*sin(phase*.31)+.12*cos(phase*.81)+.075*sin(phase*3.1),-.055,.48)
			var slope = Vector2(ground.x,ground.z).dot(outward)
			for j in PROFILE.size():
				var q = PROFILE[j]
				var offset = q.x+.11*sin(phase*.71)+.038*sin(phase*2.7+j)
				var p = center+outward*offset*S
				var lift = q.y*height if q.y>0 else q.y
				var shade = .77+.20*q.y+.03*cos(phase*2.3+j)
				mesh.set_color(Color(.89*shade,.935*shade,shade))
				mesh.add_vertex(Vector3(p.x,ground.y+S*(offset*slope+lift),p.y))
				if j and (i or not open):
					var k = index-PROFILE.size() if i else index+(n-1)*PROFILE.size()
					var a = k if side>0 else index-1
					var b = index-1 if side>0 else k
					for v in [k-1,a,index,k-1,index,b]: mesh.add_index(v)
				index += 1
	mesh.generate_normals()
	var snow = ShaderMaterial.new()
	snow.shader = preload("res://weather/snowbank.gdshader")
	snow.set_shader_parameter("crust",preload("res://landscape/bankett_relief.png"))
	banks = MeshInstance3D.new()
	banks.name = "Schneewaelle"
	banks.mesh = mesh.commit()
	banks.material_override = snow
	parent.add_child(banks)
