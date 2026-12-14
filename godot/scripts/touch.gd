extends Control
## Touch-Steuerung für Handy und Tablet (Mehrfingerbedienung).
##
##   Linke Bildhälfte   Lenken: Finger auflegen und seitlich ziehen (stufenlos,
##                      voller Einschlag nach STEER_RANGE Pixeln)
##   Rechts unten       Gas (groß), Bremse daneben, Handbremse darüber; ein Finger
##                      kann zwischen den Pedalen hin- und herrutschen
##   Rechts oben        Pause, Kamera, Checkpoint
##   Neben der Bremse   + / − zum Schalten (nur bei Schaltung „Manuell“)
## Sichtbar wird die Steuerung auf Geräten mit Touchscreen oder nach der ersten
## Berührung, und nur im Rennen. Menüs bedient man mit Antippen (Godot macht
## aus Berührungen Mausklicks).

signal pressed(id)                # "pause", "camera", "reset", "shift_up", "shift_down"

const STEER_RANGE = 110.0         # px Fingerweg für vollen Einschlag
const STEER_ZONE = 0.45           # Anteil der Bildbreite links, der zum Lenken dient
const PEDALS = ["gas", "brake", "handbrake"]
const LABELS = {"gas": "GAS", "brake": "BREMSE", "handbrake": "HAND", "pause": "II", "camera": "KAM",
	"reset": "CP", "shift_up": "+", "shift_down": "−"}
const FILL = Color(0.05, 0.08, 0.09, 0.45)
const ACTIVE = Color(0.96, 0.77, 0.26, 0.75)
const LINE = Color(1, 1, 1, 0.55)

var active = OS.has_feature("mobile") or DisplayServer.is_touchscreen_available()
var manual = false:               # Schaltknöpfe zeigen
	set(value):
		if value != manual:
			manual = value
			queue_redraw()
var steer = 0.0
var gas = 0.0
var brake = 0.0
var handbrake = false
var touches = {}                  # Fingerindex → {kind, origin, pos}

func _ready():
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visibility_changed.connect(release)
	hide()

## Mittelpunkt und Radius jedes Knopfs (Bildkoordinaten).
func buttons():
	var s = get_viewport_rect().size
	var layout = {
		"gas": [Vector2(s.x-120, s.y-130), 78.0],
		"brake": [Vector2(s.x-290, s.y-105), 62.0],
		"handbrake": [Vector2(s.x-120, s.y-310), 52.0],
		"pause": [Vector2(s.x-52, 52), 34.0],
		"camera": [Vector2(s.x-134, 52), 34.0],
		"reset": [Vector2(s.x-216, 52), 34.0],
	}
	if manual:
		layout["shift_up"] = [Vector2(s.x-290, s.y-265), 40.0]
		layout["shift_down"] = [Vector2(s.x-385, s.y-200), 40.0]
	return layout

func hit(pos, kinds = null):
	var layout = buttons()
	for kind in layout:
		if kinds != null and kind not in kinds: continue
		if pos.distance_to(layout[kind][0]) <= layout[kind][1] * 1.15: return kind
	if kinds == null and pos.x < get_viewport_rect().size.x * STEER_ZONE: return "steer"
	return ""

func _input(event):
	if event is InputEventScreenTouch:
		if not active:
			active = true
			return
		if not visible: return
		if event.pressed:
			var kind = hit(event.position)
			if kind == "": return
			if kind in PEDALS or kind == "steer":
				touches[event.index] = {"kind": kind, "origin": event.position, "pos": event.position}
			else:
				pressed.emit(kind)
		elif touches.has(event.index):
			touches.erase(event.index)
		else: return
		update_values()
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag and visible and touches.has(event.index):
		var t = touches[event.index]
		t.pos = event.position
		if t.kind in PEDALS:
			var other = hit(event.position, PEDALS)
			if other != "": t.kind = other
		update_values()
		get_viewport().set_input_as_handled()

func update_values():
	steer = 0.0
	gas = 0.0
	brake = 0.0
	handbrake = false
	for t in touches.values():
		match t.kind:
			"steer": steer = clampf((t.pos.x - t.origin.x) / STEER_RANGE, -1, 1)
			"gas": gas = 1.0
			"brake": brake = 1.0
			"handbrake": handbrake = true
	queue_redraw()

## Beim Ausblenden (Pause, Menü) alle Finger loslassen.
func release():
	touches.clear()
	update_values()

func _draw():
	var font = ThemeDB.fallback_font
	var s = get_viewport_rect().size
	var held = {}
	for t in touches.values(): held[t.kind] = t
	# Lenkfeld: Ring am Aufsetzpunkt und Knopf am Finger, sonst ein Hinweis
	var home = held.steer.origin if held.has("steer") else Vector2(190, s.y - 300)
	draw_arc(home, STEER_RANGE, 0, TAU, 48, LINE, 2.0)
	draw_line(home - Vector2(STEER_RANGE, 0), home + Vector2(STEER_RANGE, 0), LINE, 2.0)
	var knob = home + Vector2(steer * STEER_RANGE, 0)
	draw_circle(knob, 34, ACTIVE if held.has("steer") else FILL)
	if not held.has("steer"):
		draw_string(font, home + Vector2(-STEER_RANGE, -STEER_RANGE - 12), "←  LENKEN  →", HORIZONTAL_ALIGNMENT_CENTER,
			2 * STEER_RANGE, 18, LINE)
	for kind in buttons():
		var b = buttons()[kind]
		draw_circle(b[0], b[1], ACTIVE if held.has(kind) else FILL)
		draw_arc(b[0], b[1], 0, TAU, 40, LINE, 2.0)
		var size = 22 if b[1] > 45 else 20
		draw_string(font, b[0] + Vector2(-b[1], size * 0.35), LABELS[kind], HORIZONTAL_ALIGNMENT_CENTER, 2 * b[1], size, Color.WHITE)
