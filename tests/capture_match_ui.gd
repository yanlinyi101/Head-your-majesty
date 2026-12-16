extends SceneTree

const HudScene := preload("res://scenes/HUD.tscn")
const MainScene := preload("res://scenes/Main.tscn")

func _initialize() -> void:
	call_deferred("_capture_all")

func _capture_all() -> void:
	if DisplayServer.get_name().to_lower().contains("headless"):
		push_error("Screenshot capture requires a graphical Godot display; rerun without --headless.")
		quit(1)
		return
	var capture_failed := false
	var backdrop := ColorRect.new()
	backdrop.color = Color("8dcfc0")
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(backdrop)
	var hud := HudScene.instantiate()
	root.add_child(hud)
	await process_frame
	var output_dir := ProjectSettings.globalize_path("res://artifacts/match-ui")
	DirAccess.make_dir_recursive_absolute(output_dir)
	for size in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		DisplayServer.window_set_size(size)
		get_root().size = size
		await process_frame
		for state in ["normal", "fallen", "result"]:
			hud.set_time(38.0)
			hud.set_scores({"player": 7, "bot_1": 4})
			hud.set_carrier("player")
			hud.set_hand_status("head", "free", true)
			hud.set_pickup_visible(true)
			hud.set_action_status("standing" if state == "normal" else "fallen", 0.42)
			hud.get_node("%ResultShade").visible = state == "result"
			if state == "result":
				hud.show_result({"winners": ["player"], "highest_score": 7})
			await process_frame
			await RenderingServer.frame_post_draw
			var image := get_root().get_texture().get_image()
			var file_path := "%s/match_%dx%d_%s.png" % [output_dir, size.x, size.y, state]
			var error := image.save_png(file_path)
			if error != OK:
				push_error("Failed to save screenshot: %s" % file_path)
				capture_failed = true
			else:
				print("CAPTURED ", file_path)
	for child in root.get_children():
		child.queue_free()
	await process_frame
	DisplayServer.window_set_size(Vector2i(1280, 720))
	get_root().size = Vector2i(1280, 720)
	var main := MainScene.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var main_image := get_root().get_texture().get_image()
	var main_path := "%s/main_default_1280x720.png" % output_dir
	if main_image.save_png(main_path) == OK:
		print("CAPTURED live Main default HUD ", main_path)
	else:
		push_error("Failed to save screenshot: %s" % main_path)
		capture_failed = true
	quit(1 if capture_failed else 0)
