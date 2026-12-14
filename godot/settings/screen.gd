extends Control
signal back
const Preferences = preload("res://settings/preferences.gd")
const Controls = preload("res://scripts/controls.gd")
const GOLD = Color("#f5c542")
const LIGHT = Color("#dde5e4")
const MUTED = Color("#a5b4b5")
const CLEAR = Color(0,0,0,0)
var prefs
var tab = 0
var selected = 0
var binding = ""
var tabs = []
var rows = []
var column = VBoxContainer.new()
var list = VBoxContainer.new()
var scroll = ScrollContainer.new()
var hint: Label
var return_button: Button

func style(color, line = CLEAR, bottom = 0):
	var s = StyleBoxFlat.new()
	s.bg_color = color
	s.border_color = line
	s.border_width_bottom = bottom
	for side in [SIDE_LEFT,SIDE_RIGHT]: s.set_content_margin(side,10)
	for side in [SIDE_TOP,SIDE_BOTTOM]: s.set_content_margin(side,4)
	return s

func lettering(parent, caption, px, color):
	var label = Label.new()
	label.text = caption
	label.add_theme_font_size_override("font_size",px)
	label.add_theme_color_override("font_color",color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label

func button(parent, caption, callback, px = 16):
	var b = Button.new()
	b.text = caption
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size",px)
	b.add_theme_color_override("font_color",LIGHT)
	b.add_theme_stylebox_override("normal",style(CLEAR))
	b.add_theme_stylebox_override("hover",style(Color("#364448")))
	b.add_theme_stylebox_override("pressed",style(Color("#425055")))
	b.pressed.connect(callback)
	parent.add_child(b)
	return b

func _ready():
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var photo = TextureRect.new()
	photo.texture = preload("res://settings/motorraum.jpg")
	photo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	photo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	add_child(photo)
	photo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	photo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shade = TextureRect.new()
	var ramp = Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0,0.42,0.72,1.0])
	ramp.colors = PackedColorArray([Color("#0c171cfb"),Color("#0c171cf2"),Color("#0c171c56"),Color("#0c171c10")])
	var wash = GradientTexture2D.new()
	wash.gradient = ramp
	wash.fill_to = Vector2.RIGHT
	shade.texture = wash
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(column)
	column.add_theme_constant_override("separation",14)
	lettering(column,"Einstellungen",44,Color.WHITE)
	var bar = HBoxContainer.new()
	bar.add_theme_constant_override("separation",6)
	column.add_child(bar)
	for i in Preferences.TABS.size():
		var b = button(bar,Preferences.TABS[i],open_tab.bind(i),18)
		b.custom_minimum_size.y = 43
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tabs.append(b)
	var contents = VBoxContainer.new()
	contents.size_flags_vertical = Control.SIZE_EXPAND_FILL
	contents.add_theme_constant_override("separation",16)
	column.add_child(contents)
	contents.add_child(scroll)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation",4)
	list.minimum_size_changed.connect(fit_list)
	hint = lettering(contents,"",16,LIGHT)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size.y = 48
	var footer = HBoxContainer.new()
	footer.add_theme_constant_override("separation",10)
	column.add_child(footer)
	return_button = button(footer,"‹  Zurück",func(): back.emit())
	return_button.custom_minimum_size = Vector2(102,40)
	return_button.add_theme_stylebox_override("normal",style(Color("#304044")))
	var guide = lettering(footer,"↑ ↓ wählen   ·   ← → ändern   ·   Tab / LB RB Reiter",14,MUTED)
	guide.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	guide.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	resized.connect(layout)
	get_window().size_changed.connect(refresh_display,CONNECT_DEFERRED)
	layout()

func refresh_display():
	if is_visible_in_tree() and tab == 1 and not rows.is_empty(): select(selected,false)

func layout():
	var margin = clampf(size.x*0.045,18,70)
	var v_margin = clampf(size.y*0.07,16,74)
	column.position = Vector2(margin,v_margin)
	column.size = Vector2(minf(574,size.x-margin*2),maxf(220,size.y-v_margin*2))

func open(options):
	prefs = options
	show()
	open_tab(0)

func open_tab(index):
	binding = ""
	prefs.game.get_node("Sound").sample_time = 0
	tab = posmod(index,Preferences.PAGES.size())
	selected = 0
	for child in list.get_children():
		list.remove_child(child)
		child.queue_free()
	rows.clear()
	for i in tabs.size():
		var active = i == tab
		tabs[i].add_theme_stylebox_override("normal",style(Color("#283537") if active else CLEAR,GOLD if active else Color("#4b5659"),3 if active else 1))
		tabs[i].add_theme_color_override("font_color",GOLD if active else LIGHT)
	for id in prefs.page(tab): add_row(id)
	scroll.scroll_vertical = 0
	select(0)
	fit_list()

func fit_list():
	scroll.custom_maximum_size.y = list.get_combined_minimum_size().y

func add_row(id):
	var index = rows.size()
	var row = PanelContainer.new()
	list.add_child(row)
	var line = HBoxContainer.new()
	row.add_child(line)
	var label = button(line,Preferences.OPTIONS[id][0],activate.bind(index))
	label.alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.custom_minimum_size.y = 43
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var controls = []
	var slider: HSlider
	if id.ends_with("_volume") or id in ["shake","stick_zone","pedal_zone","resolution",
			"grass_density","grass_range_m","tree_detail_m","forest_range_m","lighting"]:
		slider = HSlider.new()
		slider.custom_minimum_size.x = 100
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.focus_mode = Control.FOCUS_NONE
		slider.max_value = prefs.choices(id).size()-1
		slider.step = 1
		slider.scrollable = false
		var rail = StyleBoxFlat.new()
		rail.bg_color = Color("#57686b")
		rail.set_corner_radius_all(3)
		rail.set_content_margin_all(3)
		slider.add_theme_stylebox_override("slider",rail)
		var fill = rail.duplicate()
		fill.bg_color = GOLD
		slider.add_theme_stylebox_override("grabber_area",fill)
		slider.add_theme_stylebox_override("grabber_area_highlight",fill)
		line.add_child(slider)
		slider.value_changed.connect(slide.bind(index))
	if Preferences.OPTIONS[id].size() > 2:
		controls.append(button(line,"‹",step_at.bind(index,-1),24))
	var value_button = button(line,"",activate.bind(index))
	value_button.custom_minimum_size.x = 115
	value_button.add_theme_color_override("font_color",GOLD)
	if not controls.is_empty(): controls.append(button(line,"›",step_at.bind(index,1),24))
	for b in controls: b.custom_minimum_size.x = 36
	for b in line.get_children(): b.mouse_entered.connect(hover.bind(index))
	rows.append({"id":id,"row":row,"label":label,"value_button":value_button,"arrows":controls,"slider":slider})

func slide(position, index):
	binding = ""
	var id = rows[index].id
	prefs.change(id,prefs.choices(id)[int(position)])
	select(index,false)

func hover(index):
	if binding.is_empty(): select(index,false)

func select(index, reveal = true):
	selected = posmod(index,rows.size())
	for i in rows.size():
		var r = rows[i]
		var active = i == selected
		var face = style(Color("#27373cee") if active else Color("#152226de"))
		face.border_width_left = 3
		face.border_color = GOLD if active else CLEAR
		r.row.add_theme_stylebox_override("panel",face)
		r.value_button.text = "Taste drücken …" if r.id == binding else prefs.title_for(r.id)
		if not r.arrows.is_empty():
			var items = prefs.choices(r.id)
			var pos = items.find(prefs.value(r.id))
			var inactive = r.id in Preferences.GRASS_OPTIONS and not prefs.value("meadow_grass")
			if r.slider:
				r.slider.set_value_no_signal(pos)
				r.slider.editable = not inactive
			r.label.disabled = inactive
			r.value_button.disabled = inactive or items.size() <= 1
			r.arrows[0].disabled = r.value_button.disabled or (items.size() > 2 and pos == 0)
			r.arrows[1].disabled = r.value_button.disabled or (items.size() > 2 and pos == items.size()-1)
	hint.text = Preferences.OPTIONS[rows[selected].id][1]
	if rows[selected].label.disabled: hint.text = "Schalte zuerst 3D-Gras ein, um diesen Wert zu ändern."
	if prefs.game.display.embedded and rows[selected].id in ["window_mode","window_size"]:
		hint.text = "Godot steuert die eingebettete Vorschau. Deine Auswahl gilt beim nächsten Start in einem eigenen Spielfenster."
	elif rows[selected].id == "window_size":
		if prefs.game.display.browser_fullscreen:
			hint.text = "Im Web bestimmt der Browser die Größe der Spielfläche."
		elif prefs.game.display.fullscreen():
			hint.text = "Im randlosen Vollbild bestimmt der Bildschirm die Auflösung. Die Fenstergröße bleibt gespeichert."
	if reveal: reveal_selection.call_deferred()

func reveal_selection():
	if is_visible_in_tree() and not rows.is_empty():
		scroll.ensure_control_visible(rows[selected].row)

func activate(index):
	binding = ""
	select(index)
	var id = rows[index].id
	if id.begins_with("key_"):
		binding = id
		select(index)
		hint.text = "Buchstaben, Ziffer oder Leertaste drücken. Esc bricht ab."
	elif id == "reset_keys":
		prefs.game.controls.load_keys({})
		prefs.save_keys()
		select(index)
		hint.text = "Standardbelegung wiederhergestellt."
	elif id == "listen":
		prefs.game.get_node("Sound").sample_time = 2.5
		hint.text = "Stummschaltung aktiv." if prefs.value("muted") else "Klangprobe läuft."
	else: step_at(index,1,true)

func step_at(index, direction, cycle = false):
	binding = ""
	if rows[index].value_button.disabled: return
	var id = rows[index].id
	if Preferences.OPTIONS[id].size() <= 2: return
	var items = prefs.choices(id)
	if items.size() <= 1: return
	var current = items.find(prefs.value(id))
	# Bei individueller Konfiguration führt rechts zu Leistung, links zu Hoch.
	var pos = (items.size() if current < 0 and direction < 0 else current)+direction
	pos = posmod(pos,items.size()) if cycle or items.size() == 2 else clampi(pos,0,items.size()-1)
	prefs.change(id,items[pos])
	select(index)

func capture(code):
	if code == KEY_ESCAPE:
		binding = ""
	elif not Controls.can_bind(code):
		hint.text = "Diese Taste ist reserviert. Wähle einen freien Buchstaben, eine Ziffer oder die Leertaste."
		return
	elif code in prefs.game.controls.keys.values() and prefs.game.controls.keys[binding] != code:
		hint.text = "Diese Taste ist schon belegt. Wähle eine andere Taste oder drücke Esc."
		return
	else:
		prefs.game.controls.keys[binding] = code
		prefs.save_keys()
		binding = ""
	select(selected)

func key(code):
	match code:
		KEY_ESCAPE: back.emit()
		KEY_TAB: open_tab(tab+(-1 if Input.is_key_pressed(KEY_SHIFT) else 1))
		KEY_Q: open_tab(tab-1)
		KEY_E: open_tab(tab+1)
		KEY_UP,KEY_W: select(selected-1)
		KEY_DOWN,KEY_S: select(selected+1)
		KEY_LEFT,KEY_A: step_at(selected,-1)
		KEY_RIGHT,KEY_D: step_at(selected,1)
		KEY_ENTER,KEY_KP_ENTER: activate(selected)
