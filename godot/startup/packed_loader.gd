extends RefCounted
## Lädt eine Szene nativ im Hintergrund. Im Einzelthread-Webexport ist das Statusbild bereits sichtbar.
static func fetch(tree: SceneTree, path: String, progress: Callable) -> PackedScene:
	if OS.has_feature("web") and not OS.has_feature("threads"):
		return ResourceLoader.load(path,"PackedScene") as PackedScene
	if ResourceLoader.load_threaded_request(path,"PackedScene") != OK: return null
	var measured = []
	while true:
		match ResourceLoader.load_threaded_get_status(path,measured):
			ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				if not measured.is_empty(): progress.call(float(measured[0]))
				await tree.process_frame
			ResourceLoader.THREAD_LOAD_LOADED:
				return ResourceLoader.load_threaded_get(path) as PackedScene
			ResourceLoader.THREAD_LOAD_FAILED:
				ResourceLoader.load_threaded_get(path)
				return null
			_:
				return null
	return null
