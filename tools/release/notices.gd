extends SceneTree

func _initialize():
	var file = FileAccess.open(OS.get_cmdline_user_args()[0],FileAccess.WRITE)
	file.store_line(Engine.get_license_text())
	var licenses = Engine.get_license_info()
	for part in Engine.get_copyright_info():
		file.store_line(part.name)
		for entry in part.parts:
			for credit in entry.copyright: file.store_line(credit)
			file.store_line(entry.license)
	for name in licenses:
		file.store_line(name)
		file.store_line(licenses[name])
	file.close()
	quit()
