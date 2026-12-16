extends SceneTree

const TeamScene: PackedScene = preload("res://scenes/TeamMain.tscn")

func _initialize() -> void:
	call_deferred("_capture")

func _capture() -> void:
	if DisplayServer.get_name().to_lower().contains("headless"):
		push_error("Team playtest capture requires a graphical Godot display.")
		quit(1)
		return
	var size := Vector2i(1280, 720)
	DisplayServer.window_set_size(size)
	get_root().size = size
	var main: Node3D = TeamScene.instantiate()
	root.add_child(main)
	await process_frame
	await physics_frame
	main.set_physics_process(false)
	var hud = main.get_node("HUD")
	hud.set_time(38.0)
	hud.set_team_scores({"coral": 7, "teal": 4})
	hud.set_carrier("ally_1")
	hud.set_scoring_status("稳定抓持后获得合法性")
	await RenderingServer.frame_post_draw
	var output_dir := ProjectSettings.globalize_path("res://artifacts/team-playtest")
	DirAccess.make_dir_recursive_absolute(output_dir)
	var live_path := "%s/team-main-1280x720.png" % output_dir
	if get_root().get_texture().get_image().save_png(live_path) != OK:
		push_error("Failed to save team playtest image: %s" % live_path)
		quit(1)
		return
	hud.show_result({"winners": ["coral"], "highest_score": 7, "team_scores": {"coral": 7, "teal": 4}, "is_tie": false})
	await RenderingServer.frame_post_draw
	var result_path := "%s/team-result-1280x720.png" % output_dir
	if get_root().get_texture().get_image().save_png(result_path) != OK:
		push_error("Failed to save team result image: %s" % result_path)
		quit(1)
		return
	print("CAPTURED ", live_path)
	print("CAPTURED ", result_path)
	quit(0)
