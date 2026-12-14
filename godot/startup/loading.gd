extends CanvasLayer

const WindowDisplay = preload("res://settings/window_display.gd")
const Loader = preload("res://startup/packed_loader.gd")
const GAME_PATH = "res://main.tscn"
const START_PACKS = [
	["res://assets/track.scn", "Streckenmodell laden …"],
	["res://assets/groupB.scn", "Gruppe B laden …"],
	["res://assets/compact.scn", "Kompaktwagen laden …"],
	["res://assets/wrc.scn", "WRC laden …"],
]

var save_path = WindowDisplay.SAVE_PATH
var save_data = ConfigFile.new()
var display

@onready var status: Label = $Background/Feedback/Status
@onready var progress: ProgressBar = $Background/Feedback/Progress
@onready var retry: Button = $Background/Feedback/Retry

func _ready():
	var self_test = OS.get_cmdline_user_args().has("--release-test")
	if self_test: save_path = OS.get_temp_dir().path_join("rallye-test-%d.cfg" % OS.get_process_id())
	save_data.load(save_path)
	display = WindowDisplay.new(get_window(),save_data,save_path)
	retry.pressed.connect(get_tree().reload_current_scene)
	await show_step("Spieldaten laden …",0)
	var packed: PackedScene = await load_game()
	if not packed:
		show_error()
		return

	await show_step("Spielwelt öffnen …",1)
	var game = packed.instantiate()
	if not game or not game.has_method("prepare_menu"):
		if game: game.free()
		show_error()
		return
	game.save_path = save_path
	game.save_data = save_data
	game.display = display
	display = null
	game.staged_start = true
	game.process_mode = Node.PROCESS_MODE_DISABLED
	get_tree().root.add_child(game)
	await show_step("Landschaft aufbauen …",2)
	await game.prepare_landscape(show_build_progress)
	await show_step("Fahrzeug vorbereiten …",3)
	game.prepare_vehicle()
	await show_step("Strecke aus dem Spielstand vorbereiten …",4)
	await game.prepare_menu(show_build_progress)
	await show_step("Hauptmenü bereit",5)
	game.process_mode = Node.PROCESS_MODE_INHERIT
	get_tree().current_scene = game
	if self_test: await preload("res://release/check_export.gd").run(game)
	queue_free()

func _exit_tree():
	if display: display.flush()

func show_error():
	status.text = "Die Spieldaten konnten nicht geladen werden."
	progress.hide()
	retry.show()
	retry.grab_focus()

func load_game() -> PackedScene:
	# Die Binärmodelle bleiben für die Spielszene im Ressourcencache.
	# Skripte und ihre statischen Initialisierer werden auf dem Hauptthread geladen.
	var models: Array[PackedScene] = []
	for i in START_PACKS.size():
		status.text = START_PACKS[i][1]
		progress.value = float(i) / START_PACKS.size()
		await get_tree().process_frame
		var model = await Loader.fetch(get_tree(),START_PACKS[i][0],model_progress.bind(i))
		if not model: return null
		models.append(model)
	return ResourceLoader.load(GAME_PATH,"PackedScene") as PackedScene

func model_progress(fraction: float, index: int):
	progress.value = maxf(progress.value,(index+fraction)/START_PACKS.size())

func show_step(caption: String, completed: int):
	status.text = caption
	progress.value = completed
	# Zwischen den Signalen kann der neue Status auch im Einzelthread-Export gezeichnet werden.
	await get_tree().process_frame
	await get_tree().process_frame

func show_build_progress(caption: String, point: int, total: int):
	status.text = "%s aufbauen … %d %%" % [caption, 100 * point / total]
	await get_tree().process_frame
