extends SceneTree

func _initialize() -> void:
	var file := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	if file == null:
		quit(1)
		return
	file.store_line(Engine.get_license_text())
	for component in Engine.get_copyright_info():
		file.store_line(component.name)
		for part in component.parts:
			file.store_line(str(part.copyright))
			file.store_line(part.license)
	var licenses := Engine.get_license_info()
	for name in licenses:
		file.store_line(name)
		file.store_line(licenses[name])
	file.close()
	quit()
