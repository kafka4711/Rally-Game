extends RefCounted
## Eingabe von Tastatur und Gamepad (Xbox- bzw. PlayStation-Belegung).
##
## Gamepad im Rennen:
##   Linker Stick        Lenken (stufenlos)
##   R2 / L2 (Pedale)     Gas / Bremse (stufenlos)
##   R1 / L1              Hoch- / Herunterschalten (Schaltung „Manuell“)
##   A bzw. ✕ (unten)     Handbremse
##   Kreuz ← →            Kamera wechseln
##   Kreuz ↓ (halten)     Nach hinten schauen
##   Kreuz ↑              Einstellungen (pausiert das Rennen)
##   Y bzw. △ (oben)      Zurück zum letzten Checkpoint
##   Start / Options      Pause
##   Back / Share         Ton an/aus
## In Menüs: Kreuz oder linker Stick wählt, A bzw. ✕ bestätigt, B bzw. ○ zurück.
## Touch-Steuerung: godot/scripts/touch.gd (Werte kommen über touch dazu).

const STICK_DEADZONE = 0.15     # kleine Ausschläge des Sticks ignorieren
const PEDAL_DEADZONE = 0.05     # Pedale liegen in Ruhe nicht immer genau bei 0
const MENU_STICK = 0.6          # Stickausschlag, der in Menüs einen Schritt auslöst

const DEFAULT_KEYS = {"key_gas":KEY_W,"key_brake":KEY_S,"key_left":KEY_A,"key_right":KEY_D,"key_handbrake":KEY_SPACE}
const SHORTCUTS = [KEY_C,KEY_E,KEY_M,KEY_P,KEY_Q,KEY_R,KEY_V]
var keys = DEFAULT_KEYS.duplicate()
var stick_zone = STICK_DEADZONE
var pedal_zone = PEDAL_DEADZONE

static func key_name(code):
	return "Leertaste" if code == KEY_SPACE else OS.get_keycode_string(code)

static func can_bind(code):
	return typeof(code) == TYPE_INT and (code == KEY_SPACE or (code >= KEY_0 and code <= KEY_9)
		or (code >= KEY_A and code <= KEY_Z and code not in SHORTCUTS))

func load_keys(saved):
	keys = DEFAULT_KEYS.duplicate()
	if not saved is Dictionary: return
	var candidate = {}
	for id in DEFAULT_KEYS:
		var code = saved.get(id,DEFAULT_KEYS[id])
		if not can_bind(code) or code in candidate.values(): return
		candidate[id] = code
	keys = candidate

var stick_x = 0.0
var stick_y = 0.0
var gas_pedal = 0.0
var brake_pedal = 0.0
var pad_buttons = {}            # gehaltene Gamepad-Tasten
var touch: Control              # Touch-Steuerung, wenn vorhanden

## Gamepad-Ereignis merken. Gibt für Menüschritte mit dem Stick die passende
## Pfeiltaste zurück, sonst KEY_NONE.
func track(event, horizontal = false):
	if event is InputEventJoypadButton:
		pad_buttons[event.button_index] = event.pressed
	elif event is InputEventJoypadMotion:
		var before = stick_x if event.axis==JOY_AXIS_LEFT_X else stick_y
		match event.axis:
			JOY_AXIS_LEFT_X: stick_x = event.axis_value
			JOY_AXIS_LEFT_Y: stick_y = event.axis_value
			JOY_AXIS_TRIGGER_RIGHT: gas_pedal = event.axis_value
			JOY_AXIS_TRIGGER_LEFT: brake_pedal = event.axis_value
		if horizontal and event.axis == JOY_AXIS_LEFT_X:
			if before > -MENU_STICK and stick_x <= -MENU_STICK: return KEY_LEFT
			if before < MENU_STICK and stick_x >= MENU_STICK: return KEY_RIGHT
		if event.axis == JOY_AXIS_LEFT_Y:
			if before > -MENU_STICK and stick_y <= -MENU_STICK: return KEY_UP
			if before < MENU_STICK and stick_y >= MENU_STICK: return KEY_DOWN
	return KEY_NONE

func held(button):
	return pad_buttons.get(button,false)

static func deadzone(value, zone):
	var size = absf(value)
	return 0.0 if size <= zone else signf(value)*(size-zone)/(1-zone)

## Fahreingaben füllen; Tastatur, Gamepad und Touch addieren sich.
func read(inputs, racing):
	var key_left = Input.is_key_pressed(keys.key_left) or Input.is_key_pressed(KEY_LEFT)
	var key_right = Input.is_key_pressed(keys.key_right) or Input.is_key_pressed(KEY_RIGHT)
	var key_gas = Input.is_key_pressed(keys.key_gas) or Input.is_key_pressed(KEY_UP)
	var key_brake = Input.is_key_pressed(keys.key_brake) or Input.is_key_pressed(KEY_DOWN)
	var on_screen = touch != null and touch.visible
	var steer = float(key_right)-float(key_left)+deadzone(stick_x,stick_zone)+(touch.steer if on_screen else 0.0)
	inputs.steer = clampf(steer,-1,1) if racing else 0.0
	inputs.gas = maxf(maxf(float(key_gas),deadzone(gas_pedal,pedal_zone)),touch.gas if on_screen else 0.0) if racing else 0.0
	inputs.brake = maxf(maxf(float(key_brake),deadzone(brake_pedal,pedal_zone)),touch.brake if on_screen else 0.0) if racing else 0.0
	inputs.handbrake = racing and (Input.is_key_pressed(keys.key_handbrake) or held(JOY_BUTTON_A) or (on_screen and touch.handbrake))

func look_back():
	return Input.is_key_pressed(KEY_V) or held(JOY_BUTTON_DPAD_DOWN)

## Gamepad-Taste → Aktion. Menüs bekommen die passende Taste der Tastatur,
## im Rennen gibt es eigene Aktionen ("shift_up", "camera_prev", …).
func action(button, in_menu):
	if in_menu:
		match button:
			JOY_BUTTON_DPAD_UP: return KEY_UP
			JOY_BUTTON_DPAD_DOWN: return KEY_DOWN
			JOY_BUTTON_DPAD_LEFT: return KEY_LEFT
			JOY_BUTTON_DPAD_RIGHT: return KEY_RIGHT
			JOY_BUTTON_A: return KEY_ENTER
			JOY_BUTTON_B: return KEY_ESCAPE
			JOY_BUTTON_START: return KEY_ESCAPE
			JOY_BUTTON_BACK: return KEY_M
		return KEY_NONE
	match button:
		JOY_BUTTON_RIGHT_SHOULDER: return "shift_up"
		JOY_BUTTON_LEFT_SHOULDER: return "shift_down"
		JOY_BUTTON_DPAD_RIGHT: return KEY_C
		JOY_BUTTON_DPAD_LEFT: return "camera_prev"
		JOY_BUTTON_DPAD_UP: return "settings"
		JOY_BUTTON_Y: return KEY_R
		JOY_BUTTON_START: return KEY_ESCAPE
		JOY_BUTTON_BACK: return KEY_M
	return KEY_NONE
