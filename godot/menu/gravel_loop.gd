extends Node3D
## Geschlossene Schieferkehre in Metern: Anfahrt, enge Rechtskehre und wellige Rückschleife.
const S = 10.5
const ROAD_EDGE = 3.9
const VERGE_EDGE = 5.3
const MARKS = [Vector2(-27,-21),Vector2(-4,-24),Vector2(18,-21),Vector2(30,-11),
	Vector2(29,2),Vector2(15,12),Vector2(4,16),Vector2(-5,28),Vector2(-21,31),
	Vector2(-35,20),Vector2(-39,2)]
const RAILS = [Vector3(26,0,-15),Vector3(-19,0,31)]
const Habitat = preload("res://stages/landscape.gd")
const TerrainMaterial = preload("res://landscape/terrain_material.gd")
var route = Curve3D.new()
var length: float

func build(original):
	route.bake_interval = 0.35
	for i in MARKS.size()+1:
		var j = i % MARKS.size()
		var p = MARKS[j]
		var tangent = (MARKS[(j+1)%MARKS.size()]-MARKS[(j-1+MARKS.size())%MARKS.size()])/6.0
		var handle = Vector3(tangent.x,0,tangent.y)
		route.add_point(Vector3(p.x,0,p.y),-handle,handle)
	length = route.get_baked_length()
	build_ground(original)
	plant_verges(original)

func center(s):
	return route.sample_baked(fposmod(s,length),true)

func direction(s):
	return (center(s+0.4)-center(s-0.4)).normalized()

func elevation(x,z):
	var r = Vector2(x,z).length()
	var hills = smoothstep(55,145,r)*(14+8*sin(x*0.039)+6*cos(z*0.046))
	var ridge = smoothstep(140,365,r)*(47+22*sin(x*0.023+z*0.017)+15*cos(z*0.031))
	return 0.025*x-0.018*z+0.50*sin(x*0.093)+0.33*cos(z*0.12)+hills+ridge

func vertex_at(x,z,lift = 0.0):
	return Vector3(x,elevation(x,z)+lift,z)*S

func ground_mesh(vertices,uv,indices,mat,bed):
	var normals = PackedVector3Array()
	for v in vertices:
		var x = v.x/S
		var z = v.z/S
		normals.append(Vector3(elevation(x-0.25,z)-elevation(x+0.25,z),0.50,
			elevation(x,z-0.25)-elevation(x,z+0.25)).normalized())
	var arrays = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh = bed.dress(arrays,mat)
	var node = MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	bed.scree.flush(self)
	add_child(node)

func build_ground(original):
	var coords = PackedFloat32Array()
	for x in range(-540,-60,12): coords.append(x)
	for x in range(-60,61,1): coords.append(x)
	for x in range(72,541,12): coords.append(x)
	var vertices = PackedVector3Array()
	var uv = PackedVector2Array()
	var indices = PackedInt32Array()
	var n = coords.size()
	for z in coords:
		for x in coords:
			var i = vertices.size()
			vertices.append(vertex_at(x,z))
			uv.append(Vector2(x,z))
			if i >= n and i%n != 0:
				indices.append_array(PackedInt32Array([i-n-1,i-n,i,i-n-1,i,i-1]))
	var line = PackedVector2Array()
	for i in ceili(length/0.8):
		var p = center(i*0.8)
		line.append(Vector2(p.x,p.z))
	var bed = preload("res://landscape/roadbed.gd").new(line,[],ROAD_EDGE,VERGE_EDGE-ROAD_EDGE)
	ground_mesh(vertices,uv,indices,TerrainMaterial.integrated(original,ROAD_EDGE,false),bed)

func plant_verges(original):
	var plants = Habitat.new()
	add_child(plants)
	plants.make_habitat_meshes(original)
	var rng = RandomNumberGenerator.new()
	rng.seed = 713
	for i in 1300:
		var c = center(rng.randf()*length)
		var spread = Vector2.from_angle(rng.randf()*TAU)*rng.randf_range(12,115)
		var p = c+Vector3(spread.x,0,spread.y)
		if route.get_closest_point(p).distance_to(p) < 17: continue
		var foot = vertex_at(p.x,p.z)
		var h = rng.randf_range(5.5,15)
		var kind = "birke" if i%7 == 0 else ("fichte" if sin(p.x*0.05+p.z*0.08)>-0.3 else "kiefer")
		var rot = Basis(Vector3.UP,rng.randf()*TAU)
		plants.part(kind,foot,Vector3.ONE*h,rot)
	for i in 1250:
		var s = rng.randf()*length
		var c = center(s)
		var side = direction(s).cross(Vector3.UP)
		var p = c+side*rng.randf_range(6.2,15)*(-1 if i%2 else 1)
		var foot = vertex_at(p.x,p.z)
		var kind = "rock%d" % (i%3) if i%8 == 0 else ("herbs" if i%3 else "grass")
		plants.part(kind,foot,Vector3.ONE*rng.randf_range(0.35,1.4),Basis(Vector3.UP,rng.randf()*TAU))
	# Die Halme der Filmkehre folgen dem gleichen analytischen Höhenfeld wie die Straße.
	var grass_rng = RandomNumberGenerator.new()
	grass_rng.seed = 919
	for i in ceili(length/2.0):
		var s = i*2.0
		var c = center(s)
		var side = direction(s).cross(Vector3.UP)
		for edge in [-1,1]:
			for band in 6:
				var p = c+side*edge*(VERGE_EDGE+1.15+band*2.05+grass_rng.randf_range(-0.2,0.2))
				if route.get_closest_point(p).distance_to(p) < VERGE_EDGE+0.9: continue
				var slope = Vector3(elevation(p.x+0.5,p.z)-elevation(p.x-0.5,p.z),0,elevation(p.x,p.z+0.5)-elevation(p.x,p.z-0.5))
				plants.part("blades",vertex_at(p.x,p.z),Vector3.ONE,Habitat.Woods.Grass.slope_basis(slope,grass_rng.randf()*TAU))
	# Versetzt auslaufender Bewuchs zwischen der Kehre und den Baumgruppen.
	for i in 740:
		var s = grass_rng.randf()*length
		var p = center(s)+direction(s).cross(Vector3.UP)*grass_rng.randf_range(15.0,42.0)*(-1 if i%2 else 1)
		if route.get_closest_point(p).distance_to(p)<14.0: continue
		var slope = Vector3(elevation(p.x+0.5,p.z)-elevation(p.x-0.5,p.z),0,elevation(p.x,p.z+0.5)-elevation(p.x,p.z-0.5))
		plants.part("meadow",vertex_at(p.x,p.z),Vector3(1.65,0.97,1.65),Habitat.Woods.Grass.slope_basis(slope,grass_rng.randf()*TAU))
	# Bewaldete Rücken stehen in Gruppen hinter der helleren Schotterlichtung.
	for grove in 88:
		var az = rng.randf()*TAU
		var distance = rng.randf_range(126,360)
		var base = Vector2(cos(az),sin(az))*distance
		for tree in 11:
			var p = base+Vector2.from_angle(rng.randf()*TAU)*rng.randf_range(1,28)
			var h = rng.randf_range(8,21)
			plants.part("fichte_fern",vertex_at(p.x,p.y),Vector3.ONE*h,Basis(Vector3.UP,rng.randf()*TAU))
	build_fences(plants)
	plants.flush()

func near_rail(s):
	return RAILS.any(func(mark): return absf(route.get_closest_offset(mark)-s)<7.0)

func build_fences(plants):
	# Niedrige Holzgeländer fassen die Innenseiten der beiden Kehren ein.
	for item in [["timber","80705c"],["paint","d6cbb1"],["ochre","af512e"]]:
		var mesh = BoxMesh.new()
		mesh.material = plants.material(item[1])
		plants.meshes[item[0]] = mesh
	for landmark in RAILS:
		var start = route.get_closest_offset(landmark)-6.0
		var last = Vector3.ZERO
		for j in 6:
			var s = start+j*2.35
			var foot = center(s)+direction(s).cross(Vector3.UP)*5.35
			foot = vertex_at(foot.x,foot.z)
			plants.part("timber",foot+Vector3.UP*0.52*S,Vector3(0.13,1.04,0.14))
			plants.part("paint",foot+Vector3.UP*0.98*S,Vector3(0.135,0.13,0.145))
			if j > 0:
				var span = foot-last
				for y in [0.41,0.78]:
					plants.part("timber",(foot+last)*0.5+Vector3.UP*y*S,
						Vector3(0.065,0.13,span.length()/S+0.1),Basis.looking_at(span,Vector3.UP))
			last = foot
	# Schlanke Distanzpfähle lassen die Kamerafahrt und die Krümmung der Straße ablesen.
	for i in 17:
		var s = length*i/17.0
		var p = center(s)+direction(s).cross(Vector3.UP)*(-4.75 if i%2 else 4.75)
		var foot = vertex_at(p.x,p.z)
		plants.part("paint",foot+Vector3.UP*0.34*S,Vector3(0.095,0.68,0.095))
		plants.part("ochre",foot+Vector3.UP*0.62*S,Vector3(0.10,0.13,0.10))

func spectator_ground(x,z):
	return elevation(x/S,z/S)*S

func place_spectators():
	# Die Kamera fährt außen. Die Gruppen stehen auf der gegenüberliegenden Seite.
	var fans = []
	var occupied = []
	var rng = RandomNumberGenerator.new()
	rng.seed = 5281
	for group in [[12,7],[49,8],[62,11],[79,7],[100,8],[133,9],[161,6],[186,8]]:
		for i in group[1]:
			var s = group[0]+(i-group[1]*0.5)*1.12+rng.randf_range(-0.15,0.15)
			var side = direction(s).cross(Vector3.UP)
			var back = 6.25+rng.randf_range(0.0,1.65)
			var step = (i==group[1]-1 or i==0) and not near_rail(s)
			var target = center(s)+side*back
			if occupied.any(func(spot): return spot.distance_to(target)<0.80): continue
			occupied.append(target)
			var pos = center(s)+side*(4.34 if step else back)
			var facing = atan2(-side.z,-side.x)
			var p = {"x":pos.x*S,"y":pos.z*S,"facing":facing,"phase":rng.randf()*TAU,"height":rng.randf_range(0.91,1.06)}
			if step:
				p.road = {"x":p.x,"y":p.y}
				p.home = {"x":target.x*S,"y":target.z*S,"facing":facing}
			fans.append(p)
	# Weg entlang der Schleife und seitlicher Abstand zur Mittellinie in Metern.
	# Die Rückzugsorte bleiben vor den Geländern und zwischen den Distanzpfählen.
	for spot in [Vector2(18,1.8),Vector2(46.95,-2.5),Vector2(61.4,-2.55),Vector2(64.5,2.1),
			Vector2(73,.95),Vector2(78,1.85),Vector2(98,1.65),Vector2(114,2.3),
			Vector2(151,2.05),Vector2(178,1.95),Vector2(45.65,2.9),Vector2(60.3,2.95)]:
		var forward = direction(spot.x)
		var side = forward.cross(Vector3.UP)*signf(spot.y)
		var pos = center(spot.x)+side*absf(spot.y)
		var rail = spot.y>0 and near_rail(spot.x)
		var target = center(spot.x)+side*(4.55 if rail else 5.5)
		var facing = atan2(-forward.z,-forward.x)
		fans.append({"x":pos.x*S,"y":pos.z*S,"facing":facing,"phase":rng.randf()*TAU,
			"height":rng.randf_range(.92,1.04),"road":{"x":pos.x*S,"y":pos.z*S,"on_gravel":true},
			"home":{"x":target.x*S,"y":target.z*S,"facing":atan2(-side.z,-side.x)}})
	return preload("res://landscape/spectators.gd").new(self,fans,spectator_ground,true)
