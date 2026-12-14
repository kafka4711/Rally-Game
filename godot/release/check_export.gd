extends RefCounted
## Prüft das gebaute Spiel über den regulären Ladebildschirm.
static func run(game):
	var menu_ok = game.state == "menu" and not game.get_node("Sound").playing
	var button_ok = false
	for button in game.ui.buttons:
		if button.get_meta("action") == "update": button_ok = true
	var helper_ok = FileAccess.file_exists("res://release/windows-helper.bin") if OS.has_feature("windows") else FileAccess.file_exists(OS.get_executable_path().get_base_dir().get_base_dir().path_join("Helpers/rallye-update"))
	game.start_race()
	game._process(0.1)
	var race_ok = game.get_node("Sound").playing
	game.main_menu()
	var quiet = not game.get_node("Sound").playing
	var online_ok = true
	if OS.get_cmdline_user_args().has("--online"):
		game.menu_action("update")
		var until = Time.get_ticks_msec()+30000
		while game.updater.phase == "check" and Time.get_ticks_msec() < until:
			await game.get_tree().process_frame
		online_ok = false
		for label in game.ui.stack.get_children():
			if label is Label and label.text == "Die installierte Version ist aktuell.": online_ok = true
	var ok = menu_ok and button_ok and helper_ok and race_ok and quiet and online_ok
	print("Desktop-Test: Menü=",menu_ok," Update=",button_ok," Helfer=",helper_ok," Rennmotor=",race_ok," Rückkehr stumm=",quiet," Ergebnis=",ok)
	game.get_tree().quit(0 if ok else 1)
