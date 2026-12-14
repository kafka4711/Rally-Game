extends CanvasLayer

signal action(id)
signal selection_changed(id)
const Map = preload("res://scripts/minimap.gd")
const Touch = preload("res://scripts/touch.gd")
const GOLD = Color("#f5c542")
const INK = Color("#172125")
const LIGHT = Color("#cdd5d3")
var root = Control.new()
var home = preload("res://menu/main_navigation.gd").new()
var panel = PanelContainer.new()
var stack = VBoxContainer.new()
var buttons: Array[Button] = []
var hint_provider: Callable
var parameter_help: Label
var selected = 0
var map = Map.new()
var results = preload("res://scripts/results.gd").new()
var timing = Label.new()
var speed = Label.new()
var surface = Label.new()
var rpm = ProgressBar.new()
var notice = Label.new()
var codriver = Label.new()     # Beifahrer-Ansage
var codriver_panel: PanelContainer
var touch = Touch.new()         # Touch-Steuerung (Handy, Tablet)
var times_panel: PanelContainer
var dash_panel: PanelContainer
var instruments = preload("res://scripts/instruments.gd").new()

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
	root.add_child(home)
	root.add_child(panel)
	root.add_child(results)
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
	root.add_child(instruments)
	anchor(instruments,0,1,16,-253)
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
	codriver_panel = hud_panel(codriver)
	codriver.add_theme_font_size_override("font_size",26)
	codriver.add_theme_color_override("font_color",GOLD)
	codriver_panel.anchor_left = 0.5
	codriver_panel.anchor_right = 0.5
	codriver_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	codriver_panel.offset_top = 18
	codriver_panel.hide()
	root.add_child(touch)
	set_hud(false)

func setup(course):
	map.setup(course)
	var map_size = map.size
	anchor(map,1,1,-map_size.x-18,-map_size.y-18)
	map.size = map_size

## Touch-Steuerung ein- oder ausblenden; die Minikarte weicht dann nach rechts oben aus.
func set_touch(on):
	if touch.visible == on: return
	touch.visible = on
	anchor(map,1,0 if on else 1,-map.size.x-18,100 if on else -map.size.y-18)

func set_hud(on):
	for item in [times_panel,dash_panel,map]: item.visible = on
	if not on:
		codriver_panel.hide()
		instruments.hide()

## Beifahrer-Ansage oben in der Mitte anzeigen (blendet nach Pacenotes.SHOW_TIME aus).
func pacenote(text):
	codriver.text = text
	var width = codriver_panel.get_combined_minimum_size().x
	codriver_panel.offset_left = -width/2
	codriver_panel.offset_right = width/2
	codriver_panel.reset_size()
	codriver_panel.show()

func clear_menu():
	home.clear()
	panel.hide()
	parameter_help = null
	for child in stack.get_children():
		stack.remove_child(child)
		child.queue_free()
	buttons.clear()

func make_button(entry):
	var b = Button.new()
	b.text = entry[1]
	b.set_meta("action",entry[0])
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_entered.connect(select.bind(buttons.size()))
	b.pressed.connect(action.emit.bind(entry[0]))
	buttons.append(b)
	return b

func main_menu(entries, car, track, weather, help, preferred):
	clear_menu()
	for entry in entries: make_button(entry)
	home.configure(buttons,car,track,weather,help)
	select(preferred)

func menu(title, subtitle, entries, detail = "", preferred = 0, garage = false):
	clear_menu()
	selected = preferred
	panel.show()
	panel.custom_minimum_size = Vector2(370,0)
	anchor(panel,0,1 if garage else 0,28,-255 if garage else 28)
	label(stack,title,34,GOLD)
	var subtitle_label = label(stack,subtitle,19) if subtitle else null
	if detail: label(stack,detail,15,LIGHT)
	for entry in entries:
		var number = buttons.size()
		var b = make_button(entry)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size.y = 37
		b.add_theme_font_size_override("font_size",17)
		b.add_theme_stylebox_override("hover",box(GOLD,7))
		b.add_theme_color_override("font_hover_color",INK)
		if entry.size() > 2:
			var row = HBoxContainer.new()
			stack.add_child(row)
			row.add_child(b)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			for i in 2:
				var stepper = Button.new()
				stepper.text = "−" if i == 0 else "+"
				stepper.custom_minimum_size.x = 40
				stepper.disabled = not entry[4+i]
				stepper.focus_mode = Control.FOCUS_NONE
				stepper.mouse_entered.connect(select.bind(number))
				stepper.pressed.connect(action.emit.bind(entry[2+i]))
				row.add_child(stepper)
		else: stack.add_child(b)
	if not garage: label(stack,"↑ ↓ wählen   ·   Enter bestätigen",13,LIGHT)
	select(preferred)
	panel.reset_size()
	if garage: fit_garage()
	panel.reset_size()
	return subtitle_label

func fit_garage():
	if not is_node_ready() or panel.anchor_top != 1: return
	panel.offset_top = -panel.get_combined_minimum_size().y-22
	panel.reset_size()

func parameter_hint():
	panel.custom_minimum_size.x = 410
	parameter_help = label(stack,"",14,LIGHT)
	parameter_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parameter_help.custom_minimum_size = Vector2(335,66)
	parameter_help.size = parameter_help.custom_minimum_size
	select(selected)
	fit_garage()

func select(index):
	if buttons.is_empty(): return
	selected = posmod(index,buttons.size())
	selection_changed.emit(buttons[selected].get_meta("action"))
	if home.visible:
		home.choose(selected)
		return
	if parameter_help:
		parameter_help.text = hint_provider.call(buttons[selected].get_meta("action"))
		fit_garage.call_deferred()
	for i in buttons.size():
		var active = i == selected
		buttons[i].add_theme_stylebox_override("normal",box(GOLD if active else Color("#344044"),7))
		buttons[i].add_theme_color_override("font_color",INK if active else Color.WHITE)

func confirm():
	if not buttons.is_empty(): action.emit(buttons[selected].get_meta("action"))

func show_result(game, previous):
	results.present(game)
	var rows = PackedStringArray([game.catalog.entries[game.course.id].title,""])
	var average = 3.6*game.distance_m/maxf(game.elapsed,.001)
	rows.append("Durchschnitt     %.1f km/h" % average)
	rows.append("Maximum          %.1f km/h" % game.max_kmh)
	if not game.course.open_stage:
		var best = game.laps.min()
		if game.laps.size()<=3:
			for i in game.laps.size():
				rows.append("Runde %02d           %s%s" % [i+1,time_text(game.laps[i]),"   ★" if game.laps[i]==best else ""])
		else: rows.append("Beste Runde     "+time_text(best))
	rows.append("")
	if previous>0:
		var gap = (roundi(game.elapsed*1000)-roundi(previous*1000))*.001
		rows.append("Bisherige Bestzeit   "+time_text(previous))
		rows.append("Abstand    "+("−" if gap<0 else "+")+time_text(absf(gap)))
		if game.elapsed<previous: rows.append("Neue Bestzeit!")
	else: rows.append("Erste Bestzeit auf dieser Distanz")
	var entries = []
	if results.pages>1:
		entries.append(["next","Nächste Seite   →"])
		entries.append(["prev","←   Vorige Seite"])
	entries.append_array([["drive","Erneut starten"],["tracks","Streckenauswahl"],["main","Hauptmenü"]])
	menu("ZIEL!","Gesamtzeit   "+time_text(game.elapsed),entries,"\n".join(rows))

func race_hud(game):
	var car = game.car
	if game.course.open_stage:
		var near = game.course.nearest(car.x,car.y)
		var remaining = game.course.meta.length_m*(1-near.x/(game.course.points.size()-1))
		timing.text = "%s\nZeit   %s\nBis zum Ziel   %.2f km\nBestzeit   %s" % [game.course.meta.title,time_text(game.elapsed),remaining/1000,record_text(game.record("best_race"))]
	else:
		var best = game.record("best_lap")
		for t in game.laps:
			if best <= 0 or t < best: best = t
		timing.text = "Runde   %d / %d\nZeit   %s\nRundenzeit   %s\nBeste Runde   %s" % [
			game.laps.size()+1, game.lap_count, time_text(game.elapsed), time_text(game.elapsed-game.lap_start), record_text(best)]
	speed.text = "%s%s     %d km/h" % ["R" if car.gear < 0 else str(car.gear), " M" if car.manual else "", roundi(car.speed/car.SCALE*3.6)]
	rpm.value = 100*car.rpm/car.spec.maxRpm
	rpm.modulate = Color.TOMATO if car.rpm > car.spec.shiftUpRpm-400 else Color.WHITE
	surface.text = game.surface.name
	var wear = car.damage.wheel_wear
	var bent = maxf(maxf(wear[0],wear[1]),maxf(wear[2],wear[3])) >= 0.05
	if car.damage.worst >= 0.025 or bent:
		var condition = []
		if car.damage.worst >= 0.025: condition.append("Karosserie %.0f cm" % (car.damage.worst*100))
		if car.damage.engine_loss >= 0.05: condition.append("Motor −%.0f %%" % (car.damage.engine_loss*100))
		if bent: condition.append("Fahrwerk")
		surface.text += "\n"+" · ".join(condition)
	dash_panel.visible = game.camera_mode==2
	instruments.visible = not dash_panel.visible
	if instruments.visible: instruments.update(car,surface.text)
	map.car = car
	map.ghost = game.ghost
	map.checkpoint = game.next_checkpoint
	map.queue_redraw()
	if game.pacenotes.shown <= 0: codriver_panel.hide()

static func time_text(seconds):
	var ms = roundi(seconds*1000)
	return "%d:%02d.%03d" % [ms/60000,(ms/1000)%60,ms%1000]

static func record_text(seconds):
	return time_text(seconds) if seconds > 0 else "--:--.---"
