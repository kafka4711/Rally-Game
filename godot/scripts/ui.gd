extends CanvasLayer

signal action(id)
const Map = preload("res://scripts/minimap.gd")
const GOLD = Color("#f5c542")
const INK = Color("#172125")
const LIGHT = Color("#cdd5d3")
var root = Control.new()
var panel = PanelContainer.new()
var stack = VBoxContainer.new()
var buttons: Array[Button] = []
var selected = 0
var map = Map.new()
var timing = Label.new()
var speed = Label.new()
var surface = Label.new()
var rpm = ProgressBar.new()
var notice = Label.new()
var times_panel: PanelContainer
var dash_panel: PanelContainer

func box(color, margin):
	var style = StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(7)
	for side in [SIDE_LEFT,SIDE_RIGHT,SIDE_TOP,SIDE_BOTTOM]: style.set_content_margin(side,margin)
	return style

func anchor(control, x, y, dx, dy):
	control.anchor_left = x
	control.anchor_right = x
	control.anchor_top = y
	control.anchor_bottom = y
	control.offset_left = dx
	control.offset_top = dy

func label(parent, text, font_size, color = Color.WHITE):
	var item = Label.new()
	item.text = text
	item.add_theme_font_size_override("font_size",font_size)
	item.add_theme_color_override("font_color",color)
	parent.add_child(item)
	return item

func hud_panel(content):
	var card = PanelContainer.new()
	card.add_theme_stylebox_override("panel",box(Color(0.04,0.07,0.08,0.85),14))
	root.add_child(card)
	card.add_child(content)
	return card

func _ready():
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(panel)
	panel.add_theme_stylebox_override("panel",box(Color(0.05,0.08,0.09,0.94),24))
	panel.add_child(stack)
	stack.add_theme_constant_override("separation",8)
	times_panel = hud_panel(timing)
	timing.add_theme_font_size_override("font_size",17)
	anchor(times_panel,0,0,18,18)
	var dash = VBoxContainer.new()
	dash_panel = hud_panel(dash)
	anchor(dash_panel,0,1,18,-132)
	dash_panel.custom_minimum_size.x = 230
	dash.add_child(speed)
	speed.add_theme_font_size_override("font_size",30)
	dash.add_child(rpm)
	rpm.show_percentage = false
	rpm.custom_minimum_size.y = 7
	rpm.add_theme_stylebox_override("fill",box(GOLD,0))
	dash.add_child(surface)
	root.add_child(map)
	map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(notice)
	notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	notice.add_theme_font_size_override("font_size",34)
	notice.add_theme_constant_override("outline_size",7)
	notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	notice.anchor_right = 1
	notice.anchor_top = 0.23
	notice.anchor_bottom = 0.23
	set_hud(false)

func setup(course):
	map.setup(course)
	anchor(map,1,1,-map.size.x-18,-map.size.y-18)
	map.size = Vector2(16,16)+Vector2(course.data.width,course.data.height)*map.factor

func set_hud(on):
	for item in [times_panel,dash_panel,map]: item.visible = on

func menu(title, subtitle, entries, detail = "", preferred = 0, garage = false):
	for child in stack.get_children():
		stack.remove_child(child)
		child.queue_free()
	buttons.clear()
	selected = preferred
	panel.show()
	panel.custom_minimum_size = Vector2(370,0)
	anchor(panel,0,1 if garage else 0,28,-255 if garage else 28)
	label(stack,title,34,GOLD)
	if subtitle: label(stack,subtitle,19)
	if detail: label(stack,detail,15,LIGHT)
	for entry in entries:
		var b = Button.new()
		b.text = entry[1]
		b.set_meta("action",entry[0])
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size.y = 37
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size",17)
		b.add_theme_stylebox_override("hover",box(GOLD,7))
		b.add_theme_color_override("font_hover_color",INK)
		var number = buttons.size()
		b.mouse_entered.connect(select.bind(number))
		b.pressed.connect(func(): action.emit(b.get_meta("action")))
		stack.add_child(b)
		buttons.append(b)
	if not garage: label(stack,"↑ ↓ wählen   ·   Enter bestätigen",13,LIGHT)
	select(preferred)
	panel.reset_size()
	if garage: panel.offset_top = -panel.get_combined_minimum_size().y-22
	panel.reset_size()

func select(index):
	if buttons.is_empty(): return
	selected = posmod(index,buttons.size())
	for i in buttons.size():
		var active = i == selected
		buttons[i].add_theme_stylebox_override("normal",box(GOLD if active else Color("#344044"),7))
		buttons[i].add_theme_color_override("font_color",INK if active else Color.WHITE)

func confirm():
	if not buttons.is_empty(): action.emit(buttons[selected].get_meta("action"))

func race_hud(game):
	var car = game.car
	var best = game.record("best_lap")
	for t in game.laps:
		if best <= 0 or t < best: best = t
	timing.text = "Runde   %d / %d\nZeit   %s\nRundenzeit   %s\nBeste Runde   %s" % [
		game.laps.size()+1, game.TOTAL_LAPS, time_text(game.elapsed), time_text(game.elapsed-game.lap_start), record_text(best)]
	speed.text = "%s     %d km/h" % ["R" if car.gear < 0 else str(car.gear), roundi(car.speed/car.SCALE*3.6)]
	rpm.value = 100*car.rpm/car.spec.maxRpm
	rpm.modulate = Color.TOMATO if car.rpm > car.spec.shiftUpRpm-400 else Color.WHITE
	surface.text = game.surface.name
	map.car = car
	map.checkpoint = game.next_checkpoint
	map.queue_redraw()

static func time_text(seconds):
	var ms = floori(seconds*1000)
	return "%d:%02d.%03d" % [ms/60000,(ms/1000)%60,ms%1000]

static func record_text(seconds):
	return time_text(seconds) if seconds > 0 else "--:--.---"
