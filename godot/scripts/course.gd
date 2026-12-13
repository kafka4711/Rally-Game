extends RefCounted

const DATA = preload("res://assets/course.json")
var data: Dictionary = DATA.data
var points = PackedVector2Array()
var heights: PackedFloat32Array
var obstacles = {}
const BUCKET = 128.0

func _init():
	for p in data.points: points.append(Vector2(p[0], p[1]))
	heights = Marshalls.base64_to_raw(data.heights).to_float32_array()
	# Nur Hindernisse aus den benachbarten Rasterzellen auf Kollision prüfen.
	for c in data.colliders:
		var cell = Vector2i(floori(c[0]/BUCKET), floori(c[1]/BUCKET))
		if not obstacles.has(cell): obstacles[cell] = []
		obstacles[cell].append(Vector3(c[0], c[1], c[2]))

func height_at(x, y):
	var g = data.grid
	var fx = clampf((x-g[0])/g[4], 0, g[2]-0.000001)
	var fy = clampf((y-g[1])/g[4], 0, g[3]-0.000001)
	var row = int(g[2]) + 1
	var i = floori(fy)*row + floori(fx)
	var tx = fx - floor(fx)
	return lerpf(lerpf(heights[i], heights[i+1], tx), lerpf(heights[i+row], heights[i+row+1], tx), fy-floor(fy))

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

func collide(car):
	var center = Vector2i(floori(car.x/BUCKET), floori(car.y/BUCKET))
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			var key = center + Vector2i(dx, dy)
			if not obstacles.has(key): continue
			for c in obstacles[key]:
				var normal = Vector2(car.x-c.x, car.y-c.y)
				var reach = c.z + car.spec.radius
				if normal.length_squared() >= reach * reach: continue
				normal = normal.normalized() if not normal.is_zero_approx() else Vector2.RIGHT
				car.x = c.x + normal.x * reach
				car.y = c.y + normal.y * reach
				var vn = car.vx * normal.x + car.vy * normal.y
				if vn < 0:
					car.vx = (car.vx - 1.4*vn*normal.x)*0.6
					car.vy = (car.vy - 1.4*vn*normal.y)*0.6
					car.on_collision()
	if car.x < 20 or car.x > data.width-20:
		car.x = clampf(car.x, 20, data.width-20)
		car.vx *= -0.3
	if car.y < 20 or car.y > data.height-20:
		car.y = clampf(car.y, 20, data.height-20)
		car.vy *= -0.3

func align_car(car):
	var slope = gradient(car.x, car.y)
	var front = Vector2.from_angle(car.heading)
	car.ground_pitch = atan(slope.dot(front))
	car.ground_roll = -atan(slope.dot(front.orthogonal()))

func vertical(car, dt):
	var ground = height_at(car.x, car.y)
	var gravity = car.G * car.SCALE
	var impact = 0.0
	if car.airborne:
		car.vz -= gravity*dt
		car.z += car.vz*dt
		if car.z <= ground:
			impact = maxf(0, -car.vz)
			car.z = ground
			car.vz = 0
			car.airborne = false
			var loss = clampf(impact/2000, 0, 0.15)
			car.vx *= 1-loss
			car.vy *= 1-loss
	else:
		var span = data.grid[4] * 2
		if car.speed > 1:
			var offset = Vector2(car.vx, car.vy) * (span/car.speed)
			var ahead = height_at(car.x+offset.x, car.y+offset.y)
			var behind = height_at(car.x-offset.x, car.y-offset.y)
			var curvature = (ahead - 2*ground + behind)/(span*span)
			if -curvature*car.speed*car.speed > gravity:
				car.airborne = true
				car.vz = (ahead-behind)*car.speed/(2*span)
		if not car.airborne: car.vz = (ground-car.z)/dt
		car.z = ground
	if not car.airborne: align_car(car)
	return impact
