extends Control

var course
var car
var checkpoint = 0
var path = PackedVector2Array()
var asphalt: Array
var factor: float

func setup(track):
	course = track
	factor = 200.0/maxf(course.data.width,course.data.height)
	for p in course.points: path.append(Vector2(8,8)+p*factor)
	path.append(path[0])
	var strip = PackedVector2Array()
	for i in course.points.size():
		if course.data.asphalt[i]:
			strip.append(path[i])
		elif not strip.is_empty():
			strip.append(path[i])
			asphalt.append(strip)
			strip = PackedVector2Array()
	size = Vector2(16,16)+Vector2(course.data.width,course.data.height)*factor

func _draw():
	if car == null: return
	draw_rect(Rect2(Vector2.ZERO,size),Color(0,0,0,0.62))
	draw_polyline(path,Color.WHITE,4,true)
	for strip in asphalt: draw_polyline(strip,Color("79828c"),4,true)
	draw_rect(Rect2(path[0]-Vector2(3,3),Vector2(6,6)),Color.GOLD)
	if checkpoint < course.data.checkpoints.size():
		draw_arc(path[int(course.data.checkpoints[checkpoint])],6,0,TAU,24,Color.GOLD,2,true)
	draw_set_transform(Vector2(8,8)+Vector2(car.x,car.y)*factor,car.heading)
	draw_colored_polygon(PackedVector2Array([Vector2(8,0),Vector2(-5,-5),Vector2(-2,0),Vector2(-5,5)]),Color("ff4937"))
