extends Control
const POWER = Color("#f5c542")
const TORQUE = Color("#6bd6c7")
const MUTED = Color("#bfcacb")
var bench
var previous = PackedVector3Array()
var max_rpm = 8000

func _ready():
	custom_minimum_size = Vector2(365,158)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func caption(x,y,s,color):
	draw_string(ThemeDB.fallback_font,Vector2(x,y),s,HORIZONTAL_ALIGNMENT_LEFT,-1,12,color)

func _draw():
	var rect = Rect2(33,22,size.x-72,size.y-52)
	var peaks = Vector2(50,100)
	var sets = [previous]
	if bench: sets.append(bench.samples)
	for points in sets:
		for v in points:
			peaks.x = maxf(peaks.x,ceilf(v.y/50)*50)
			peaks.y = maxf(peaks.y,ceilf(v.z/100)*100)
	caption(0,12,"kW",POWER)
	caption(size.x-32,12,"Nm",TORQUE)
	for i in 3:
		var y = rect.end.y-rect.size.y*i/2
		draw_line(Vector2(rect.position.x,y),Vector2(rect.end.x,y),Color("#495453"))
		caption(0,y+3,str(roundi(peaks.x*i/2)),POWER)
		caption(rect.end.x+4,y+3,str(roundi(peaks.y*i/2)),TORQUE)
	var right = ceili(max_rpm/1000.0)*1000
	for rev in range(0,right+1,2000):
		var x = rect.position.x+rect.size.x*rev/right
		caption(x-5,rect.end.y+15,str(rev),MUTED)
	caption(rect.get_center().x-58,size.y-1,"Motordrehzahl (1/min)",MUTED)
	for k in sets.size():
		var points = sets[k]
		if points.size() < 2: continue
		for axis in [1,2]:
			var line = PackedVector2Array()
			for v in points:
				line.append(Vector2(rect.position.x+rect.size.x*v.x/right,rect.end.y-rect.size.y*v[axis]/peaks[axis-1]))
			var color = POWER if axis == 1 else TORQUE
			if k == 0: color.a = 0.38
			draw_polyline(line,color,1 if k == 0 else 2,true)
