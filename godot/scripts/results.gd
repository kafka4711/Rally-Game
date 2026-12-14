extends Control
## Die Zwischenzeiten beziehen sich auf den jeweiligen Rundenstart.
const ROWS = 10
const GOLD = Color("f5c542")
const LIGHT = Color("cdd5d3")
var format_time: Callable
var laps: Array
var splits: Array
var gates: int
var page = 0
var pages = 1
var per_lap = 1
var circuit = false

func _ready():
	anchor_left = .38
	anchor_right = .97
	offset_top = 28
	offset_bottom = 600
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	hide()

func present(game):
	format_time = game.ui.time_text
	laps = game.laps.duplicate()
	splits = game.splits.duplicate()
	gates = game.course.data.checkpoints.size()
	circuit = not game.course.open_stage
	page = 0
	per_lap = ceili(float(gates+1)/ROWS)
	pages = per_lap*laps.size()
	show()
	queue_redraw()

func turn(step):
	page = posmod(page+step,pages)
	queue_redraw()

func text_at(x,y,value,sz,color = Color.WHITE):
	draw_string(ThemeDB.fallback_font,Vector2(x,y),value,HORIZONTAL_ALIGNMENT_LEFT,-1,sz,color)

func _draw():
	if laps.is_empty(): return
	var lap = page/per_lap
	var first = page%per_lap*ROWS
	draw_rect(Rect2(Vector2.ZERO,size),Color("101c20f5"))
	var heading = "Runde %d von %d" % [lap+1,laps.size()] if circuit else "Wertungsprüfung"
	text_at(24,44,heading,26,GOLD)
	text_at(size.x-185,44,format_time.call(laps[lap]),26)
	draw_line(Vector2(24,68),Vector2(size.x-24,68),Color("425154"))
	text_at(24,102,"MESSPUNKT",15,LIGHT)
	text_at(size.x*.40,102,"ABSCHNITT",15,LIGHT)
	text_at(size.x-184,102,"RUNDENZEIT" if circuit else "AB START",15,LIGHT)
	for i in range(first,mini(first+ROWS,gates+1)):
		var y = 142+(i-first)*39
		var final = i==gates
		var color = GOLD if final else Color.WHITE
		var k = lap*gates+i
		var t = laps[lap] if final else splits[k]
		var previous = 0. if i==0 else splits[k-1]
		if i%2==0: draw_rect(Rect2(15,y-26,size.x-30,37),Color("1c3032"))
		text_at(24,y,"Ziel" if final else "Checkpoint %02d" % (i+1),18,color)
		text_at(size.x*.40,y,format_time.call(t-previous),18,color)
		text_at(size.x-184,y,format_time.call(t),18,color)
	if pages>1: text_at(24,544,"←   Seite %d / %d   →" % [page+1,pages],17,GOLD)
