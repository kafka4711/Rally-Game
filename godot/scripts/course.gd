extends RefCounted

signal obstacle_hit(foot: Vector2, height: float, speed: float, snow: bool)

const DATA = preload("res://assets/course.json")
var data: Dictionary = DATA.data
var id = "circuit"
var open_stage = false
var record_id = "circuit"
var points = PackedVector2Array()
var heights: PackedFloat32Array
var obstacles = {}
var signs = {}
var boards = []
var surface_cells = {}
const BUCKET = 128.0

func sign_board(base,axis,height,mass):
	var board = preload("res://scripts/breakaway_sign.gd").new(base,axis,height,mass)
	boards.append(board)
	return board

func _init(load_circuit = true):
	if not load_circuit: return
	for p in data.points: points.append(Vector2(p[0], p[1]))
	# Nur Segmente in Reichweite eines Straßenrands in den räumlichen Index aufnehmen.
	var margin = Vector2.ONE*(data.roadWidth/2+data.vergeWidth)
	for i in points.size():
		var a = points[i]
		var b = points[(i+1)%points.size()]
		var lo = Vector2i(((a.min(b)-margin)/BUCKET).floor())
		var hi = Vector2i(((a.max(b)+margin)/BUCKET).floor())
		for col in range(lo.x,hi.x+1):
			for row in range(lo.y,hi.y+1):
				var key = Vector2i(col,row)
				if not surface_cells.has(key): surface_cells[key] = []
				surface_cells[key].append(i)
	heights = Marshalls.base64_to_raw(data.heights).to_float32_array()
	# Nur Hindernisse aus den benachbarten Rasterzellen auf Kollision prüfen.
	# Die früher festen Zuschauerplätze sind nach dem Ausweichen frei.
	var spectators = {}
	for person in data.people: spectators[Vector2(person.x,person.y)] = true
	for i in data.colliders.size():
		var c = data.colliders[i]
		if i >= data.treeCount and spectators.has(Vector2(c[0],c[1])): continue
		var height = c[2]/0.019 if i < data.treeCount else maxf(8,c[2]*2)
		add_obstacle(Vector3(c[0],c[1],c[2]),height)

func add_obstacle(c,height = INF):
	var cell = Vector2i(floori(c.x/BUCKET), floori(c.y/BUCKET))
	if not obstacles.has(cell): obstacles[cell] = []
	obstacles[cell].append(Vector4(c.x,c.y,c.z,height))

func height_at(x, y):
	return ground_at(x,y).y

## Steigung in Welt-X, Höhe in Streckeneinheiten, Steigung in Welt-Z.
func ground_at(x, y):
	var g = data.grid
	var fx = clampf((x-g[0])/g[4], 0, g[2]-0.000001)
	var fy = clampf((y-g[1])/g[4], 0, g[3]-0.000001)
	var row = int(g[2]) + 1
	var i = floori(fy)*row + floori(fx)
	var tx = fx - floor(fx)
	var ty = fy-floor(fy)
	var a = heights[i]
	var b = heights[i+1]
	var c = heights[i+row]
	var d = heights[i+row+1]
	return Vector3(lerpf(b-a,d-c,ty)/g[4],lerpf(lerpf(a,b,tx),lerpf(c,d,tx),ty),lerpf(c-a,d-b,tx)/g[4])

## Die sichtbaren Rasterzellen sind entlang der Diagonalen rechts oben – links unten geteilt.
## Spurrelief benötigt die Ebene des Dreiecks unter dem Rad auf Millimeter genau.
func rendered_ground(x: float, z: float) -> Vector3:
	var g = data.grid
	var fx = clampf((x-g[0])/g[4],0,g[2]-0.000001)
	var fz = clampf((z-g[1])/g[4],0,g[3]-0.000001)
	var row = int(g[2])+1
	var index = floori(fz)*row+floori(fx)
	var u = fx-floorf(fx)
	var v = fz-floorf(fz)
	var a = heights[index]
	var b = heights[index+1]
	var c = heights[index+row]
	var d = heights[index+row+1]
	if u+v<=1.0: return Vector3((b-a)/g[4],a+(b-a)*u+(c-a)*v,(c-a)/g[4])
	return Vector3((d-c)/g[4],d+(c-d)*(1.0-u)+(b-d)*(1.0-v),(d-b)/g[4])

func spectator_height(x,z):
	return rendered_ground(x,z).y

func gradient(x, y):
	var e = data.grid[4] * 0.5
	return Vector2(height_at(x+e,y)-height_at(x-e,y), height_at(x,y+e)-height_at(x,y-e)) / (2*e)

func nearest(x, y):
	var pos = Vector2(x, y)
	var best = INF
	var index = 0
	for i in points.size():
		var d = pos.distance_squared_to(points[i])
		if d < best:
			index = i
			best = d
	return Vector2(index, sqrt(best))

func direction(index):
	return (points[(index+1) % points.size()] - points[index]).angle()

func surface(near):
	var half = data.roadWidth / 2
	if near.y < half: return data.surfaces.asphalt if data.asphalt[int(near.x)] else data.surfaces.road
	return data.surfaces.verge if near.y < half + data.vergeWidth else data.surfaces.grass

func surface_at_wheel(pos):
	var cell = Vector2i((pos/BUCKET).floor())
	if not surface_cells.has(cell): return data.surfaces.grass
	var best = INF
	var index = 0
	for i in surface_cells[cell]:
		var a = points[i]
		var b = points[(i+1)%points.size()]
		var d = pos.distance_squared_to(Geometry2D.get_closest_point_to_segment(pos,a,b))
		if d < best:
			index = i
			best = d
	return surface(Vector2(index,sqrt(best)))

func collide(car):
	var center = Vector2i(floori(car.x/BUCKET), floori(car.y/BUCKET))
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			var key = center + Vector2i(dx, dy)
			if not obstacles.has(key): continue
			for c in obstacles[key]:
				circle_contact(car,c)
	# Auch an der Kartengrenze nur den schließenden Kontaktimpuls anwenden.
	var reach = car.spec.length*0.65+20
	if car.x < reach: edge_contact(car,Vector2.RIGHT,car.x-20)
	if car.x > data.width-reach: edge_contact(car,Vector2.LEFT,data.width-20-car.x)
	if car.y < reach: edge_contact(car,Vector2.DOWN,car.y-20)
	if car.y > data.height-reach: edge_contact(car,Vector2.UP,data.height-20-car.y)

func edge_contact(car, normal, clearance):
	var half = Vector2(car.spec.length,car.spec.width)*0.5/car.SCALE
	var local = normal.rotated(-car.heading)
	var point = -half*Vector2(signf(local.x) if absf(local.x)>0.001 else 0,signf(local.y) if absf(local.y)>0.001 else 0)
	var overlap = -point.dot(local)*car.SCALE-clearance
	if overlap <= 0: return
	car.x += normal.x*overlap
	car.y += normal.y*overlap
	car.damage.contact(car,point,local)

func circle_contact(car, obstacle):
	var delta = Vector2(obstacle.x-car.x,obstacle.y-car.y)
	var reach = car.collision_radius_world+obstacle.z
	if delta.length_squared() > reach*reach: return
	var half = car.collision_half
	var radius = obstacle.z/car.SCALE
	if car.airborne and car.z > height_at(obstacle.x,obstacle.y)+obstacle.w: return
	var local = delta.rotated(-car.heading)/car.SCALE
	var lo = -half
	var hi = half
	if car.damage.worst > 0:
		if local.x >= 0: hi.x -= car.damage.inset(Vector2(half.x,clampf(local.y,lo.y,hi.y)),true)
		else: lo.x += car.damage.inset(Vector2(-half.x,clampf(local.y,lo.y,hi.y)),true)
		if local.y >= 0: hi.y -= car.damage.inset(Vector2(clampf(local.x,lo.x,hi.x),half.y),false)
		else: lo.y += car.damage.inset(Vector2(clampf(local.x,lo.x,hi.x),-half.y),false)
	var point = local.clamp(lo,hi)
	var offset = point-local
	var distance = offset.length()
	if distance >= radius: return
	var normal
	if distance > 0.00001:
		normal = offset/distance
	else:
		# Bei Überdeckung entlang der nächsten freien Seite trennen.
		var gap = Vector2(minf(local.x-lo.x,hi.x-local.x),minf(local.y-lo.y,hi.y-local.y))
		if gap.x <= gap.y:
			normal = Vector2.LEFT if local.x-lo.x > hi.x-local.x else Vector2.RIGHT
			distance = -gap.x
		else:
			normal = Vector2.DOWN if local.y-lo.y <= hi.y-local.y else Vector2.UP
			distance = -gap.y
		point = local+normal*distance
	if not signs.is_empty():
		var board = signs.get(Vector2(obstacle.x,obstacle.y))
		if board:
			board.hit(car,point,normal)
			return
	var correction = normal.rotated(car.heading)*(radius-distance)*car.SCALE
	car.x += correction.x
	car.y += correction.y
	var impact = car.damage.contact(car,point,normal)
	if impact>.35 and car.water:
		obstacle_hit.emit(Vector2(obstacle.x,obstacle.y),obstacle.w,impact,car.snowy)

func crosses_gate(before, after, index):
	var forward = Vector2.from_angle(direction(index))
	if index > 0 or not open_stage:
		forward = (forward+Vector2.from_angle(direction(posmod(index-1,points.size())))).normalized()
	var a = (before-points[index]).dot(forward)
	var b = (after-points[index]).dot(forward)
	if a >= 0 or b < 0: return false
	var hit = before.lerp(after,-a/(b-a))
	return hit.distance_to(points[index]) <= data.roadWidth/2+data.vergeWidth
