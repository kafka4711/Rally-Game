extends Control

var course
var car
var ghost
var checkpoint = 0
var path = PackedVector2Array()
var asphalt: Array
var factor: float
var origin = Vector2.ZERO

func setup(track):
	path.clear()
	asphalt.clear()
	course = track
	var bounds = Rect2(Vector2.ZERO,Vector2(course.data.width,course.data.height))
	if course.id!="circuit":
		bounds = Rect2(course.points[0],Vector2.ZERO)
		for p in course.points: bounds = bounds.expand(p)
	origin = bounds.position
	factor = 200.0/maxf(bounds.size.x,bounds.size.y)
	for p in course.points: path.append(Vector2(8,8)+(p-origin)*factor)
	if not course.open_stage: path.append(path[0])
	var strip = PackedVector2Array()
	for i in course.points.size():
		if course.data.asphalt[i]:
			strip.append(path[i])
		elif not strip.is_empty():
			strip.append(path[i])
			asphalt.append(strip)
			strip = PackedVector2Array()
	if strip.size() > 1: asphalt.append(strip)
	size = Vector2(16,16)+bounds.size*factor

func _draw():
	if car == null: return
	draw_rect(Rect2(Vector2.ZERO,size),Color(0,0,0,0.62))
	draw_polyline(path,Color.WHITE,4,true)
	for strip in asphalt: draw_polyline(strip,Color("79828c"),4,true)
	draw_rect(Rect2(path[0]-Vector2(3,3),Vector2(6,6)),Color.GOLD)
	if course.open_stage: draw_circle(path[-1],3,Color.WHITE)
	if checkpoint < course.data.checkpoints.size():
		draw_arc(path[int(course.data.checkpoints[checkpoint])],6,0,TAU,24,Color.GOLD,2,true)
	if ghost and ghost.model and ghost.model.visible:
		draw_circle(Vector2(8,8)+(Vector2(ghost.state.x,ghost.state.y)-origin)*factor,3.5,Color(1,1,1,0.85))
	draw_set_transform(Vector2(8,8)+(Vector2(car.x,car.y)-origin)*factor,car.heading)
	draw_colored_polygon(PackedVector2Array([Vector2(8,0),Vector2(-5,-5),Vector2(-2,0),Vector2(-5,5)]),Color("ff4937"))
