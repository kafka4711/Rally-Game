extends RefCounted
## Fenstermaße sind die tatsächlichen Pixel der Spielfläche, ohne Rahmen.
const SAVE_PATH = "user://rallye.cfg"
const PRESETS = [
	Vector2i(640,360),Vector2i(800,600),Vector2i(960,540),Vector2i(1024,768),
	Vector2i(1280,720),Vector2i(1280,800),Vector2i(1366,768),Vector2i(1440,900),
	Vector2i(1600,900),Vector2i(1920,1080),Vector2i(1920,1200),Vector2i(2560,1440),
	Vector2i(3440,1440),Vector2i(3840,2160)]
const SAVE_DELAY = 0.45
var window: Window
var config: ConfigFile
var path: String
var save_timer: SceneTreeTimer
var available: bool
var embedded: bool
var browser_fullscreen = false
var windowed_size: Vector2i
var last_mode = Window.MODE_WINDOWED

func _init(target: Window, data: ConfigFile, save_path: String):
	window = target
	config = data
	path = save_path
	var desktop = OS.has_feature("pc") and DisplayServer.get_name() != "headless"
	embedded = desktop and Engine.is_embedded_in_editor()
	available = desktop and not embedded
	if OS.has_feature("web"):
		browser_fullscreen = JavaScriptBridge.get_interface("document").fullscreenEnabled == true
	if not available: return
	windowed_size = window.size if window.mode == Window.MODE_WINDOWED else window.content_scale_size
	var saved = config.get_value("display","window_size",Vector2i.ZERO)
	var mode = config.get_value("display","mode",window.mode)
	if saved is Vector2i and saved.x > 0 and saved.y > 0:
		windowed_size = saved
		if window.mode == Window.MODE_WINDOWED or mode == Window.MODE_WINDOWED: resize_window(saved)
	if mode in [Window.MODE_WINDOWED,Window.MODE_MAXIMIZED,Window.MODE_FULLSCREEN] and window.mode != mode:
		window.mode = mode
	observe()
	# Beim Vollbildwechsel melden einige Fenstermanager die neue Größe vor dem neuen Modus.
	window.size_changed.connect(resized,CONNECT_DEFERRED)

func resized():
	observe()
	if save_timer:
		save_timer.time_left = SAVE_DELAY
	else:
		save_timer = window.get_tree().create_timer(SAVE_DELAY,true,false,true)
		save_timer.timeout.connect(flush)

func flush():
	if save_timer:
		save_timer.timeout.disconnect(flush)
		save_timer = null
	if store() and config.save(path) != OK:
		push_warning("Fenstereinstellungen konnten nicht gespeichert werden.")

func observe():
	if window.mode == Window.MODE_MINIMIZED: return
	last_mode = Window.MODE_FULLSCREEN if fullscreen() else window.mode
	if last_mode == Window.MODE_WINDOWED and window.size.x > 0 and window.size.y > 0:
		windowed_size = window.size

func fullscreen():
	if embedded: return config.get_value("display","mode",Window.MODE_WINDOWED) == Window.MODE_FULLSCREEN
	return window.mode in [Window.MODE_FULLSCREEN,Window.MODE_EXCLUSIVE_FULLSCREEN]

func max_client_size():
	var work = DisplayServer.screen_get_usable_rect(window.current_screen)
	var frame = (window.get_size_with_decorations()-window.size).max(Vector2i.ZERO)
	return (work.size-frame).max(Vector2i.ONE)

func selected_size() -> Vector2i:
	if not embedded: return window.size
	var saved = config.get_value("display","window_size",window.content_scale_size)
	return saved if saved is Vector2i and saved.x > 0 and saved.y > 0 else window.content_scale_size

func resolutions():
	var current = selected_size()
	if (not available and not embedded) or fullscreen(): return [current]
	var sizes = []
	var limit = max_client_size()
	for preset in PRESETS:
		if preset.x <= limit.x and preset.y <= limit.y: sizes.append(preset)
	if current not in sizes: sizes.append(current)
	sizes.sort()
	return sizes

func resize_window(requested: Vector2i):
	if embedded:
		config.set_value("display","window_size",requested)
		return
	if window.mode != Window.MODE_WINDOWED: window.mode = Window.MODE_WINDOWED
	window.size = requested.clamp(Vector2i.ONE,max_client_size())
	var work = DisplayServer.screen_get_usable_rect(window.current_screen)
	var frame_pos = window.get_position_with_decorations()
	var max_pos = (work.end-window.get_size_with_decorations()).max(work.position)
	var shift = frame_pos.clamp(work.position,max_pos)-frame_pos
	if shift != Vector2i.ZERO: window.position += shift
	observe()

func set_fullscreen(enabled: bool):
	if enabled == fullscreen(): return
	if embedded:
		config.set_value("display","mode",Window.MODE_FULLSCREEN if enabled else Window.MODE_WINDOWED)
		return
	if browser_fullscreen:
		window.mode = Window.MODE_FULLSCREEN if enabled else Window.MODE_WINDOWED
		return
	if enabled:
		observe()
		window.mode = Window.MODE_FULLSCREEN
	else:
		resize_window(windowed_size)
	observe()

func store() -> bool:
	if not available: return false
	observe()
	if config.get_value("display","mode",-1) == last_mode and config.get_value("display","window_size",Vector2i.ZERO) == windowed_size:
		return false
	config.set_value("display","window_size",windowed_size)
	config.set_value("display","mode",last_mode)
	return true
