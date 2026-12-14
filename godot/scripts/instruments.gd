extends Control
## Analoge Instrumente der Außenkameras. Das Zifferblatt bleibt zwischen den Bildern erhalten.
const SPEED = Vector2(93,100)
const REV = Vector2(276,100)
const START = PI*.79
const SWEEP = PI*1.42
const SCALE_KMH = 240.
const WHITE = Color("edf2ed")
const GREY = Color("b0c2c5")
const RED = Color("ff513d")
const AMBER = Color("ffc549")
const DARK = Color("080f13")
var needles = Control.new()
var kmh = 0.
var rpm = 0.
var redline = 0.
var shift = 0.
var limit = 10000.
var gear = ""
var condition = ""

func _ready():
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(needles)
	needles.mouse_filter = Control.MOUSE_FILTER_IGNORE
	needles.draw.connect(draw_readings)
	hide()

func update(car, status):
	if redline!=car.spec.maxRpm or shift!=car.spec.shiftUpRpm:
		redline = car.spec.maxRpm
		shift = car.spec.shiftUpRpm
		limit = ceilf((redline+500.)/1000.)*1000.
		queue_redraw()
	kmh = car.speed/car.SCALE*3.6
	rpm = car.rpm
	gear = "R" if car.gear<0 else str(car.gear)
	if car.manual: gear += " M"
	condition = status
	needles.queue_redraw()

func centered(layer,p,text,sz,color):
	var font = ThemeDB.fallback_font
	var width = font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,sz).x
	layer.draw_string(font,(p+Vector2(-width*.5,sz*.34)).round(),text,HORIZONTAL_ALIGNMENT_LEFT,-1,sz,color)

func dial(p,rev):
	draw_circle(p+Vector2(0,3),92,Color(0,0,0,.42),true,-1,true)
	draw_circle(p,91,Color("141c20"),true,-1,true)
	draw_circle(p,89,Color("607077"),false,1.8,true)
	draw_arc(p,89,PI*1.09,PI*1.89,60,GREY,1.8,true)
	draw_circle(p,85,Color("091216"),true,-1,true)
	draw_arc(p,79,START,START+SWEEP,96,Color("47555b"),1.5,true)
	if rev:
		draw_arc(p,78,START+SWEEP*redline/limit,START+SWEEP,32,RED,6,true)
	var count = roundi(limit/200.) if rev else int(SCALE_KMH/5)
	var step = 5 if rev else 4
	for i in count+1:
		var ratio = float(i)/count
		var d = Vector2.from_angle(START+ratio*SWEEP)
		var major = i%step==0
		var ink = RED if rev and ratio*limit>=redline else WHITE
		draw_line(p+d*(68 if major else 74),p+d*81,ink if major else GREY,2.4 if major else 1.,true)
		if major:
			centered(self,p+d*57,str(i/5 if rev else i*5),15 if rev else 11,ink)
	centered(self,p+Vector2(0,24),"×1000" if rev else "km/h",12,GREY)
	draw_rect(Rect2(p+Vector2(-27,37),Vector2(54,30)),DARK)
	draw_rect(Rect2(p+Vector2(-27,37),Vector2(54,30)),Color("344448"),false,1.)

func _draw():
	if redline==0: return
	dial(SPEED,false)
	dial(REV,true)
	centered(self,REV+Vector2(0,-29),"U/min",11,GREY)

func pointer(p,fraction):
	var d = Vector2.from_angle(START+SWEEP*clampf(fraction,0.,1.))
	needles.draw_line(p-d*15+Vector2.DOWN*2,p+d*74+Vector2.DOWN*2,Color(0,0,0,.64),5.,true)
	needles.draw_line(p-d*14,p+d*74,RED,3.3,true)
	needles.draw_line(p+d*54,p+d*74,Color("ffc6a5"),1.1,true)
	needles.draw_circle(p,9,Color("647078"),true,-1,true)
	needles.draw_circle(p,7,DARK,true,-1,true)

func draw_readings():
	if redline==0: return
	pointer(SPEED,kmh/SCALE_KMH)
	pointer(REV,rpm/limit)
	centered(needles,SPEED+Vector2(0,51),str(roundi(kmh)),21,WHITE)
	centered(needles,REV+Vector2(0,51),gear,21,AMBER)
	for i in 7:
		var lit = rpm>=shift*(.72+.28*i/6.)
		var color = RED if i>4 else (AMBER if i>2 else Color("57eead"))
		var p = Vector2(184+(i-3)*10,18)
		needles.draw_circle(p,5.7,DARK,true,-1,true)
		needles.draw_circle(p,3.7,color if lit else Color("394748"),true,-1,true)
	var lines = condition.split("\n")
	for i in lines.size():
		var p = Vector2(184,207+i*21)
		needles.draw_rect(Rect2(p-Vector2(180,11),Vector2(360,22)),Color("0a1419ef"))
		centered(needles,p,lines[i],14,WHITE if i==0 else AMBER)
