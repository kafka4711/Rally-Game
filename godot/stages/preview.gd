extends Control
var laps = ""
var info
var photograph: Texture2D
const INK = Color("#132022")
const PAPER = Color("#ecf1df")
const GOLD = Color("#f5c542")
const SAGE = Color("#9fc5b2")

func _ready():
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_left = 0.36
	anchor_right = 0.97
	anchor_top = 0.055
	anchor_bottom = 0.88

func show_entry(entry, lap_label):
	laps = lap_label
	info = entry
	photograph = load("res://stages/%s.jpg" % entry.id) if entry.has("photo_credit") else null
	show()
	queue_redraw()

func caption(pos, words, font_size, color):
	draw_string(ThemeDB.fallback_font,pos,words,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,color)

func _draw():
	if not info: return
	draw_rect(Rect2(Vector2.ZERO,size),INK)
	var w = size.x
	var h = size.y
	caption(Vector2(23,39),info.region.to_upper(),17,SAGE)
	caption(Vector2(23,85),info.title,34,PAPER)
	var surface = {"asphalt":"Asphalt","gravel":"Schotter","mixed":"Schotter und Asphalt"}[info.surface]
	var length = ("%.2f" % (info.length_m/1000.0)).replace(".",",")
	var diff = laps if info.get("circuit",false) else "%+d Höhenmeter" % (info.finish_m-info.start_m)
	caption(Vector2(24,118),"%s km   ·   %s   ·   %s" % [length,surface,diff],20,GOLD)
	draw_multiline_string(ThemeDB.fallback_font,Vector2(24,153),info.description,HORIZONTAL_ALIGNMENT_LEFT,w-48,16,3,PAPER)
	var rect = Rect2(24,207,w-48,h-367)
	var line = info.preview
	var bounds = Rect2(Vector2(line[0][0],line[0][2]),Vector2.ZERO)
	var low = float(line[0][1])
	var high = low
	var distance = PackedFloat32Array([0])
	for i in line.size():
		var v = line[i]
		bounds = bounds.expand(Vector2(v[0],v[2]))
		low = minf(low,v[1])
		high = maxf(high,v[1])
		if i > 0: distance.append(distance[-1]+Vector2(v[0]-line[i-1][0],v[2]-line[i-1][2]).length())
	draw_rect(rect,Color("#1c3032"))
	if photograph:
		var photo_rect = Rect2(rect.position+Vector2(rect.size.x*0.49,0),Vector2(rect.size.x*0.51,rect.size.y))
		var source = photograph.get_size()
		var crop = photo_rect.size*minf(source.x/photo_rect.size.x,source.y/photo_rect.size.y)
		draw_texture_rect_region(photograph,photo_rect,Rect2((source-crop)*0.5,crop))
		draw_rect(Rect2(photo_rect.position.x,photo_rect.end.y-25,photo_rect.size.x,25),Color(0,0,0,0.66))
		caption(Vector2(photo_rect.position.x+9,photo_rect.end.y-7),info.photo_credit,13,PAPER)
		rect.size.x = photo_rect.position.x-rect.position.x
	var scale_map = minf((rect.size.x-32)/maxf(1,bounds.size.x),(rect.size.y-32)/maxf(1,bounds.size.y))
	var profile = PackedVector2Array()
	var map = PackedVector2Array()
	for i in line.size():
		var v = line[i]
		map.append(rect.get_center()+(Vector2(v[0],v[2])-bounds.get_center())*scale_map)
		profile.append(Vector2(24+(w-48)*distance[i]/distance[-1],h-35-70*(v[1]-low)/maxf(high-low,1)))
	draw_polyline(map,PAPER,2.5,true)
	draw_circle(map[0],6,SAGE)
	draw_circle(map[-1],3.7,GOLD)
	caption(Vector2(32,rect.end.y-10),"Start / Ziel" if info.get("circuit",false) else "Start    Ziel",14,SAGE)
	caption(Vector2(rect.end.x-40,rect.position.y+23),"N ↑",13,SAGE)
	var unit = "m ü. M." if info.id != "circuit" else "m Spielhöhe"
	caption(Vector2(24,h-118),"HÖHENPROFIL    %d – %d %s" % [roundi(low),roundi(high),unit],16,SAGE)
	var fill = profile.duplicate()
	fill.append(Vector2(w-24,h-28))
	fill.append(Vector2(24,h-28))
	draw_colored_polygon(fill,Color("#314c46"))
	draw_polyline(profile,GOLD,2,true)
