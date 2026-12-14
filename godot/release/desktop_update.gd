extends Node
## Netzwerk und Paketprüfung laufen in einem separaten, mitgelieferten Prozess.
const CHANNEL = preload("res://release/channel.json")
const REPORT = "user://desktop-update-error.txt"

var game
var target: String
var helper: String
var job: String
var offered: String
var pid = -1
var phase = ""
var status: Label
var poll_time = 0.0

static func available():
	return OS.has_feature("desktop_release") and not OS.has_feature("editor") and (OS.has_feature("windows") or OS.has_feature("macos"))

func open(owner_game):
	if not available() or pid > 0: return
	game = owner_game
	game.state = "updates"
	var exe = OS.get_executable_path()
	target = exe.get_base_dir().get_base_dir().get_base_dir() if OS.has_feature("macos") else exe
	job = OS.get_temp_dir().path_join("rallye-"+Crypto.new().generate_random_bytes(16).hex_encode())
	if DirAccess.make_dir_absolute(job) != OK:
		finish("Kein beschreibbarer temporärer Ordner verfügbar.")
		return
	if OS.has_feature("macos"):
		helper = target.path_join("Contents/Helpers/rallye-update")
	else:
		helper = job.path_join("rallye-update.exe")
		var data = FileAccess.get_file_as_bytes("res://release/windows-helper.bin")
		var output = FileAccess.open(helper,FileAccess.WRITE)
		if data.is_empty() or output == null or not output.store_buffer(data):
			finish("Der Update-Helfer konnte nicht bereitgestellt werden.")
			return
		output.close()
	if FileAccess.file_exists(REPORT):
		var message = FileAccess.get_file_as_string(REPORT)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(REPORT))
		finish(message)
		return
	begin("check",["check",CHANNEL.data.version],"GitHub wird nach einer neuen Version gefragt …")

func begin(task, args, caption):
	phase = task
	status = game.ui.menu("SPIELUPDATE",caption,[],"Installiert: "+CHANNEL.data.version)
	var reply = job.path_join(task+".json")
	var command = PackedStringArray(["--reply",reply])
	command.append_array(PackedStringArray(args))
	pid = OS.create_process(helper,command)
	if pid <= 0: finish("Der Update-Helfer konnte nicht gestartet werden.")

func install():
	if phase != "offer" or pid > 0: return
	begin("prepare",["prepare",CHANNEL.data.version,offered,target,job.path_join("progress")],
		"Version %s wird heruntergeladen …" % offered)

func finish(caption):
	pid = -1
	phase = "done"
	game.ui.menu("SPIELUPDATE",caption,[["update_back","Zurück"]],"Installiert: "+CHANNEL.data.version)
	cleanup_job()

func cleanup_job():
	if job.is_empty(): return
	if OS.has_feature("windows"): DirAccess.remove_absolute(helper)
	for file in ["check.json","prepare.json","progress","ready"]:
		DirAccess.remove_absolute(job.path_join(file))
	DirAccess.remove_absolute(job)
	job = ""

func back():
	if pid > 0: return
	cleanup_job()
	game.main_menu(4)

func _process(dt):
	if pid <= 0: return
	poll_time -= dt
	if poll_time > 0: return
	poll_time = 0.15
	if phase == "apply":
		if FileAccess.file_exists(job.path_join("ready")):
			game.get_tree().quit()
		elif not OS.is_process_running(pid):
			var error = FileAccess.get_file_as_string(REPORT) if FileAccess.file_exists(REPORT) else "Der Neustart ist fehlgeschlagen."
			finish(error)
		return
	var reply = job.path_join(phase+".json")
	if not FileAccess.file_exists(reply):
		if not OS.is_process_running(pid):
			finish("Der Update-Helfer wurde unerwartet beendet.")
		elif phase == "prepare" and FileAccess.file_exists(job.path_join("progress")):
			var percent = FileAccess.get_file_as_string(job.path_join("progress")).strip_edges()
			if percent.is_valid_int():
				status.text = "Paket wird geprüft …" if percent.to_int() >= 100 else "Download: %s %%" % percent
		return
	pid = -1
	var result = JSON.parse_string(FileAccess.get_file_as_string(reply))
	if not result is Dictionary or not result.has("value"):
		finish("Die Antwort des Update-Helfers war unvollständig.")
	elif result.has("error"):
		finish(result.error)
	elif phase == "check":
		offered = result.value
		if offered.is_empty():
			finish("Die installierte Version ist aktuell.")
		else:
			phase = "offer"
			game.ui.menu("SPIELUPDATE","Version %s ist verfügbar." % offered,
				[["update_install","Herunterladen und neu starten"],["update_back","Später"]],"Installiert: "+CHANNEL.data.version)
	elif phase == "prepare":
		status.text = "Geprüftes Update wird installiert …"
		phase = "apply"
		pid = OS.create_process(helper,["apply",target,result.value,str(OS.get_process_id()),
			ProjectSettings.globalize_path(REPORT),job.path_join("ready")])
		if pid <= 0: finish("Der Installer konnte nicht gestartet werden.")
