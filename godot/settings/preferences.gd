extends RefCounted
const Woods = preload("res://landscape/woodland.gd")
const Controls = preload("res://scripts/controls.gd")
const TABS = ["Gameplay","Grafik","Sound","Eingabe"]
const PAGES = [
	["assist","ghost","manual","declutch","damage","codriver","shake"],
	["contact_shadows","dust_shadows","meadow_grass","tree_detail_m","resolution","antialiasing","frame_limit"],
	["muted","master_volume","motor_volume","turbo_volume","listen"],
	["stick_zone","pedal_zone","key_gas","key_brake","key_left","key_right","key_handbrake","reset_keys"]
]
# Beschriftung, Hilfe, wählbare Werte, Standardwert und Einheit.
const SWITCH = [false,true]
const LEVELS = [0,10,20,30,40,50,60,70,80,90,100]
const OPTIONS = {
	"assist":["Lenkhilfe","Lenkt im Drift leicht gegen und stabilisiert das Fahrzeug.",SWITCH,true,""],
	"ghost":["Geisterauto","Zeigt deine persönliche Bestrunde als durchsichtiges Fahrzeug.",SWITCH,true,""],
	"manual":["Schaltung","Manuell schaltest du mit Q und E oder den Schultertasten am Gamepad.",SWITCH,false,""],
	"declutch":["Auskuppeln beim Bremsen","Aus: Beim Bremsen und mit der Handbremse fällt der Motor nicht in den Leerlauf, mit Gas dreht er weiter hoch.",SWITCH,true,""],
	"damage":["Schadensmodell","Aus: Zusammenstöße und harte Landungen hinterlassen keinen Schaden an Karosserie, Fahrwerk und Motor.",SWITCH,true,""],
	"codriver":["Beifahrer","Sagt Kurven (1 eng bis 6 schnell), Kuppen und Sprünge an. Die Stimme kommt aus der Sprachausgabe des Systems.",["Stimme und Text","Nur Text","Aus"],"Stimme und Text",""],
	"shake":["Kamerabewegung","Stärke der Erschütterungen durch Fahrbahn und Landungen.",LEVELS,100," %"],
	"contact_shadows":["Screen-Space-Schatten","Zusätzliche Kontaktschatten für Halme, Geröll und Fahrzeuge in Forward+.",SWITCH,true,""],
	"dust_shadows":["Staubschatten","Die Staubfahne wirft einen weichen Schatten auf Fahrbahn, Gelände und Fahrzeuge.",SWITCH,true,""],
	"meadow_grass":["Dichtes 3D-Gras","Animierte Grashalme und ihr Schattenwurf am Streckenrand.",SWITCH,true,""],
	"tree_detail_m":["Baumdetails bis","Reichweite der detaillierten Bäume. Danach beginnt die weiche Überblendung.",[],Woods.DEFAULT_DETAIL," m"],
	"window_mode":["Fenstermodus","Randloses Vollbild nutzt die Auflösung des aktuellen Bildschirms.",[false,true],false,""],
	"window_size":["Fensterauflösung","Größe der Spielfläche in Pixeln. Du kannst auch den Fensterrahmen ziehen.",[],Vector2i.ZERO,""],
	"resolution":["3D-Auflösung","Interne Auflösung der 3D-Szene. Kleinere Werte entlasten die GPU.",[50,60,70,80,90,100],100," %"],
	"antialiasing":["Kantenglättung","Glättet Kanten. Mehrfachabtastung (MSAA) kostet zusätzliche Grafikleistung.",["Standard","Aus","FXAA","MSAA 2×","MSAA 4×"],"Standard",""],
	"frame_limit":["Bildratenlimit","Begrenzt die Bilder pro Sekunde. Das Display kann eine niedrigere Grenze setzen.",[0,30,60,90,120,144],0," FPS"],
	"muted":["Stummschaltung","Schaltet den gesamten Spielton stumm. Auch während der Fahrt mit M.",SWITCH,false,""],
	"master_volume":["Gesamtlautstärke","Regelt die Lautstärke aller Spielgeräusche.",LEVELS,100," %"],
	"motor_volume":["Motor","Lautstärke des Motorgeräuschs beim Fahren und auf dem Prüfstand.",LEVELS,100," %"],
	"turbo_volume":["Turbolader","Lautstärke von Verdichterpfeifen und Druckablass bei Fahrzeugen mit Turbolader.",LEVELS,100," %"],
	"listen":["Klangprobe","Der gewählte Motor dreht kurz hoch und geht in den Schubbetrieb."],
	"stick_zone":["Lenkstick · Totzone","Kleine Bewegungen um die Mittelstellung des Gamepad-Sticks ignorieren.",[0,5,10,15,20,25,30],15," %"],
	"pedal_zone":["Pedale · Totzone","Unbeabsichtigtes Gas oder Bremsen bei ruhenden Gamepad-Triggern unterdrücken.",[0,5,10,15,20,25],5," %"],
	"key_gas":["Gas","Zusätzlich funktioniert immer die Pfeiltaste nach oben."],
	"key_brake":["Bremse / Rückwärts","Zusätzlich funktioniert immer die Pfeiltaste nach unten."],
	"key_left":["Nach links lenken","Zusätzlich funktioniert immer die linke Pfeiltaste."],
	"key_right":["Nach rechts lenken","Zusätzlich funktioniert immer die rechte Pfeiltaste."],
	"key_handbrake":["Handbremse","Am Gamepad bleibt die untere Aktionstaste die Handbremse."],
	"reset_keys":["Tasten zurücksetzen","Stellt W, S, A, D und die Leertaste wieder her."]
}

var game
var tree_distances = range(Woods.MIN_DETAIL,Woods.MAX_DETAIL+1,Woods.DETAIL_STEP)
var camera_shake = 1.0

func _init(owner_game):
	game = owner_game

func page(tab):
	if tab != 1: return PAGES[tab]
	var items = PAGES[tab].duplicate()
	if RenderingServer.get_current_rendering_method() != "forward_plus": items.erase("contact_shadows")
	if game.display.available or game.display.embedded or game.display.browser_fullscreen: items = ["window_mode","window_size"]+items
	return items

func choices(id):
	if id == "window_size": return game.display.resolutions()
	if id == "antialiasing" and RenderingServer.get_current_rendering_method() == "gl_compatibility":
		return ["Standard","Aus","MSAA 2×","MSAA 4×"]
	return tree_distances if id == "tree_detail_m" else OPTIONS[id][2]

func value(id):
	if id == "window_mode": return game.display.fullscreen()
	if id == "window_size": return game.display.selected_size()
	var saved = game.save_data.get_value("settings",id,OPTIONS[id][3])
	if id == "tree_detail_m": return Woods.detail_metres
	if OPTIONS[id][2] == SWITCH and typeof(saved) != TYPE_BOOL: return OPTIONS[id][3]
	return saved if saved in choices(id) else OPTIONS[id][3]

func title_for(id):
	if id.begins_with("key_"): return Controls.key_name(game.controls.keys[id])
	if id == "listen": return "Abspielen"
	if id == "reset_keys": return "Standard"
	var v = value(id)
	if id == "window_mode": return "Randloses Vollbild" if v else ("Browserfenster" if game.display.browser_fullscreen else "Fenster")
	if id == "window_size":
		if game.display.embedded and game.display.fullscreen(): return "Bildschirmauflösung"
		return "%d × %d" % [v.x,v.y]
	if id == "manual": return "Manuell" if v else "Automatik"
	if typeof(v) == TYPE_BOOL: return "An" if v else "Aus"
	if id == "frame_limit" and v == 0: return "Unbegrenzt"
	return str(v)+OPTIONS[id][4]

func load_saved():
	Woods.set_detail(game.save_data.get_value("settings","tree_detail_m",Woods.DEFAULT_DETAIL))
	game.controls.load_keys(game.save_data.get_value("settings","drive_keys",{}))
	for id in ["contact_shadows","dust_shadows","meadow_grass","shake","resolution","antialiasing","frame_limit","muted","master_volume","motor_volume","turbo_volume","stick_zone","pedal_zone"]:
		apply(id,value(id))

func change(id, new_value):
	apply(id,new_value)
	if id not in ["window_mode","window_size"]: game.save_data.set_value("settings",id,new_value)
	game.persist()

func apply(id, v):
	match id:
		"contact_shadows","dust_shadows","meadow_grass":
			game.get_tree().set_group(id,"world_shadows" if id == "dust_shadows" else "visible",v)
			game.get_tree().set_meta(id,v)
		"assist": game.car.steer_assist = v
		"ghost": game.ghost.set_enabled(v)
		"manual": game.car.manual = v
		"declutch": game.car.brake_declutch = v
		"damage":
			game.car.damage.enabled = v
			if not v: game.car.damage.repair()
		"shake": camera_shake = v/100.0
		"tree_detail_m":
			Woods.set_detail(v)
			game.get_tree().call_group("tree_lod","update_tree_ranges")
		"window_mode": game.display.set_fullscreen(v)
		"window_size": game.display.resize_window(v)
		"resolution": game.get_viewport().scaling_3d_scale = v/100.0
		"antialiasing":
			var viewport = game.get_viewport()
			var standard = v == "Standard"
			var method = RenderingServer.get_current_rendering_method()
			viewport.use_taa = standard and method == "forward_plus" and ProjectSettings.get_setting_with_override("rendering/anti_aliasing/quality/use_taa")
			if method != "gl_compatibility":
				viewport.screen_space_aa = ProjectSettings.get_setting_with_override("rendering/anti_aliasing/quality/screen_space_aa") if standard else (Viewport.SCREEN_SPACE_AA_FXAA if v == "FXAA" else Viewport.SCREEN_SPACE_AA_DISABLED)
			viewport.msaa_3d = ProjectSettings.get_setting_with_override("rendering/anti_aliasing/quality/msaa_3d") if standard else {"MSAA 2×":Viewport.MSAA_2X,"MSAA 4×":Viewport.MSAA_4X}.get(v,Viewport.MSAA_DISABLED)
		"frame_limit": Engine.max_fps = v
		"muted": game.get_node("Sound").muted = v
		"master_volume": AudioServer.set_bus_volume_linear(0,v/100.0)
		"motor_volume": game.get_node("Sound").motor_level = v/100.0
		"turbo_volume": game.get_node("Sound").turbo_level = v/100.0
		"stick_zone": game.controls.stick_zone = v/100.0
		"pedal_zone": game.controls.pedal_zone = v/100.0

func save_keys():
	game.save_data.set_value("settings","drive_keys",game.controls.keys.duplicate())
	game.persist()
