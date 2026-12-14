extends Control
## Hauptmenü über dem laufenden Film. Die Eingabe bleibt bei den normalen Menübuttons.
const LOGO = preload("res://menu/rallye.svg")
const GOLD = Color("#ffca30")
const INK = Color("#0c1015")
const WHITE = Color("#fffdf8")
const ROW_HEIGHT = 62.0
const EDGE = 54.0
const FONT_SIZE = 19

var items: Array[Button] = []
var active = -1
var vehicle = ""
var specs = ""
var stage = ""
var conditions = ""
var info = Label.new()
var help_button = Button.new()
var bold = FontVariation.new()
var display = FontVariation.new()
var fade = GradientTexture1D.new()
var fade_in: Tween
var indicator = ColorRect.new()
var motion: Tween
var pad = false

func _ready():
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	bold.base_font = get_theme_default_font()
	bold.variation_embolden = 0.6
	bold.variation_transform = Transform2D(Vector2(.91,0),Vector2(0,1),Vector2.ZERO)
	display.base_font = bold.base_font
	display.variation_embolden = 1.15
	display.variation_transform = Transform2D(Vector2(.98,0),Vector2(-.18,1),Vector2.ZERO)
	var gradient = Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0,.22,.52,.78,1.0])
	gradient.colors = PackedColorArray([Color("070b10fa"),Color("080c11e8"),Color("080c11a1"),Color("080c1135"),Color("080c1100")])
	fade.gradient = gradient
	add_child(indicator)
	indicator.color = GOLD
	indicator.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(help_button)
	help_button.flat = true
	help_button.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	help_button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	help_button.focus_mode = FOCUS_NONE
	help_button.add_theme_font_size_override("font_size",15)
	help_button.add_theme_color_override("font_color",WHITE)
	help_button.add_theme_color_override("font_hover_color",GOLD)
	help_button.pressed.connect(toggle_help)
	add_child(info)
	info.add_theme_stylebox_override("normal",panel_style())
	info.add_theme_constant_override("line_spacing",6)
	info.add_theme_font_size_override("font_size",17)
	info.mouse_filter = MOUSE_FILTER_IGNORE
	info.hide()
	resized.connect(layout)
	hide()

func panel_style():
	var style = StyleBoxFlat.new()
	style.bg_color = Color("080c11ef")
	style.border_color = GOLD
	style.border_width_left = 4
	style.set_content_margin_all(22)
	return style

func clear():
	hide()
	if fade_in: fade_in.kill()
	if motion: motion.kill()
	for item in items:
		remove_child(item)
		item.queue_free()
	items.clear()

func configure(buttons: Array[Button], car, track, weather, help):
	items = buttons.duplicate()
	vehicle = car.name.to_upper()
	specs = car.description
	stage = track
	conditions = weather
	info.text = help
	info.reset_size()
	info.hide()
	active = -1
	var empty = StyleBoxEmpty.new()
	empty.content_margin_left = 36
	for button in items:
		add_child(button)
		button.text = button.text.to_upper()
		button.focus_mode = FOCUS_NONE
		button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		button.add_theme_font_override("font",bold)
		button.add_theme_font_size_override("font_size",FONT_SIZE)
		for state in ["normal","pressed","hover","hover_pressed","focus"]:
			button.add_theme_stylebox_override(state,empty)
	show()
	layout()
	if fade_in: fade_in.kill()
	modulate.a = 0.0
	fade_in = create_tween()
	fade_in.tween_property(self,"modulate:a",1.0,.26).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

func set_pad(on):
	if pad==on: return
	pad = on
	update_help_caption()
	queue_redraw()

func update_help_caption():
	var key = "Y / △" if pad else "F1"
	help_button.text = key+"    "+("Hilfe schließen" if info.visible else "Steuerung")

func toggle_help():
	info.visible = not info.visible
	layout()

func layout():
	if items.is_empty(): return
	if motion: motion.kill()
	var width = minf(1530,size.x-2*EDGE)
	var left = (size.x-width)*.5
	var y = size.y-ROW_HEIGHT-62
	var total = 0.0
	for button in items: total += button.get_combined_minimum_size().x
	var space = (width-total)/items.size()
	for button in items:
		button.position = Vector2(roundf(left),y)
		button.size = Vector2(roundf(button.get_combined_minimum_size().x+space),ROW_HEIGHT)
		left += button.size.x
	update_help_caption()
	help_button.size = Vector2(175,40)
	help_button.position = Vector2(items[-1].get_rect().end.x-help_button.size.x+4,size.y-52)
	info.position = Vector2(items[-1].get_rect().end.x-info.size.x,y-info.size.y-18)
	if active>=0: position_indicator(false)
	queue_redraw()

func choose(index):
	if active==index: return
	var animate = active>=0
	active = index
	for i in items.size():
		for state in ["font_color","font_hover_color","font_pressed_color","font_hover_pressed_color"]:
			items[i].add_theme_color_override(state,INK if i==active else WHITE)
	position_indicator(animate)
	queue_redraw()

func position_indicator(animate):
	var button = items[active]
	var start = button.position+Vector2(0,ROW_HEIGHT+6)
	var extent = Vector2(button.size.x-12,3)
	if motion: motion.kill()
	if not animate:
		indicator.position = start
		indicator.size = extent
		return
	motion = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	motion.tween_property(indicator,"position",start,.19)
	motion.tween_property(indicator,"size",extent,.19)

func _draw():
	if items.is_empty(): return
	# Zwei Verläufe lassen die Bildmitte und die Staubfahne frei.
	draw_set_transform(Vector2(0,size.y),-PI*.5)
	draw_texture_rect(fade,Rect2(0,0,320,size.x),false)
	draw_set_transform(Vector2(size.x,0),PI*.5)
	draw_texture_rect(fade,Rect2(0,0,184,size.x),false,Color(1,1,1,.76))
	draw_set_transform(Vector2.ZERO)
	draw_texture_rect(LOGO,Rect2(EDGE,39,266,38),false)
	draw_string(bold,Vector2(EDGE,53),stage.to_upper(),HORIZONTAL_ALIGNMENT_RIGHT,size.x-EDGE*2,22,WHITE)
	draw_string(get_theme_default_font(),Vector2(EDGE,78),conditions,HORIZONTAL_ALIGNMENT_RIGHT,size.x-EDGE*2,16,WHITE)
	var first = items[0].position
	var y = first.y
	for i in 3:
		slash(first+Vector2(9+i*10,-72),6,29,GOLD)
	draw_string(display,first+Vector2(40,-43),vehicle,HORIZONTAL_ALIGNMENT_LEFT,-1,38,WHITE)
	draw_string(get_theme_default_font(),first+Vector2(1,-17),specs,HORIZONTAL_ALIGNMENT_LEFT,-1,16,WHITE)
	draw_line(first,Vector2(items[-1].get_rect().end.x,y),Color(1,1,1,.36),1)
	for i in items.size():
		var b = items[i]
		var rect = b.get_rect()
		if i==active: slash(rect.position+Vector2(6,0),rect.size.x,ROW_HEIGHT,GOLD)
		elif i>0 and i!=active+1:
			draw_line(rect.position+Vector2(3,16),rect.position+Vector2(-3,46),Color(1,1,1,.36),1.2,true)
		var inset = (rect.size.x-b.get_combined_minimum_size().x)*.5
		draw_set_transform(rect.position+Vector2(inset+11,ROW_HEIGHT*.5))
		symbol(b.get_meta("action"),INK if i==active else WHITE)
		draw_set_transform(Vector2.ZERO)
	var row = Vector2(first.x,size.y-32)
	key_hint(row,"← →","Auswahl",46)
	key_hint(row+Vector2(152,0),"A / ✕" if pad else "Enter","Bestätigen",56)

func key_hint(p, key, caption, width):
	draw_rect(Rect2(p-Vector2(0,12),Vector2(width,24)),Color(1,1,1,.48),false,1)
	draw_string(bold,p+Vector2(0,5),key,HORIZONTAL_ALIGNMENT_CENTER,width,14,WHITE)
	draw_string(get_theme_default_font(),p+Vector2(width+10,5),caption,HORIZONTAL_ALIGNMENT_LEFT,-1,15,Color("d4d8da"))

func slash(p: Vector2, width: float, height: float, color: Color):
	var x = Vector2(width,0)
	var y = Vector2(-height*.21,height)
	draw_colored_polygon(PackedVector2Array([p,p+x,p+x+y,p+y]),color)
	draw_line(p,p+y,color,1,true)
	draw_line(p+x,p+x+y,color,1,true)

## Eigene Liniensymbole, 24 × 24 Einheiten.
func symbol(id, color):
	match id:
		"drive":
			draw_line(Vector2(-9,-10),Vector2(-9,11),color,2,true)
			for i in 4:
				for j in 3:
					if (i+j)%2==0: draw_rect(Rect2(-8+i*5,-10+j*4,5,4),color)
			draw_rect(Rect2(-8,-10,20,12),color,false,1.5)
		"garage":
			draw_polyline(PackedVector2Array([Vector2(-10,10),Vector2(-10,-5),Vector2(0,-10),Vector2(10,-5),Vector2(10,10)]),color,2,true)
			for h in [-2,3,8]: draw_line(Vector2(-6,h),Vector2(6,h),color,2)
		"settings":
			for i in 3:
				var h = i*7-7
				var x = 4 if i==1 else -4
				draw_line(Vector2(-10,h),Vector2(x-3,h),color,2)
				draw_line(Vector2(x+3,h),Vector2(10,h),color,2)
				draw_circle(Vector2(x,h),2.6,color,false,2,true)
		"tracks":
			draw_circle(Vector2(-8,8),3,color,false,2,true)
			draw_circle(Vector2(8,-8),3,color,false,2,true)
			draw_line(Vector2(-5,8),Vector2(5,8),color,2)
			draw_arc(Vector2(5,4),4,-PI*.5,PI*.5,16,color,2,true)
			draw_line(Vector2(5,0),Vector2(-5,0),color,2)
			draw_arc(Vector2(-5,-4),4,PI*.5,PI*1.5,16,color,2,true)
			draw_line(Vector2(-5,-8),Vector2(5,-8),color,2)
		"update":
			draw_line(Vector2(0,-11),Vector2(0,4),color,2,true)
			draw_polyline(PackedVector2Array([Vector2(-6,-2),Vector2(0,4),Vector2(6,-2)]),color,2,true)
			draw_polyline(PackedVector2Array([Vector2(-10,4),Vector2(-10,10),Vector2(10,10),Vector2(10,4)]),color,2,true)
		"quit":
			draw_polyline(PackedVector2Array([Vector2(0,-4),Vector2(0,-10),Vector2(-10,-10),
				Vector2(-10,10),Vector2(0,10),Vector2(0,4)]),color,2,true)
			draw_line(Vector2(-5,0),Vector2(10,0),color,2,true)
			draw_polyline(PackedVector2Array([Vector2(5,-6),Vector2(11,0),Vector2(5,6)]),color,2,true)
