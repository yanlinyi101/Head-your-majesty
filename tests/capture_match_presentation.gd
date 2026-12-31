extends SceneTree

const TeamScene: PackedScene = preload("res://scenes/TeamMain.tscn")

func _initialize() -> void:
	call_deferred("_capture")

func _capture() -> void:
	if DisplayServer.get_name().to_lower().contains("headless"):
		push_error("Presentation capture requires a graphical Godot display.")
		quit(1)
		return
	DisplayServer.window_set_size(Vector2i(1280, 720))
	get_root().size = Vector2i(1280, 720)
	var game := TeamScene.instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	for brain in get_nodes_in_group("bot_brains"):
		brain.set_physics_process(false)
	game.match_controller.set_process(false)
	var output_dir := ProjectSettings.globalize_path("res://artifacts/match-presentation")
	DirAccess.make_dir_recursive_absolute(output_dir)
	await process_frame
	await RenderingServer.frame_post_draw
	_save(output_dir + "/opening.png")
	# Freeze holder polling for this fixed scoreboard fixture. The director and
	# presentation read the same controller state as in a live match.
	game.set_physics_process(false)
	game.king_head.mark_landed()
	var controller: MatchController = game.match_controller
	controller.set_held_participants(["player", "bot_1"])
	for n in 4:
		await process_frame
	if not game.get_node("MatchPresentation").current_cue.contains("两队同时抓住"):
		push_error("Contest capture did not show the controller's opposing holders.")
		quit(1)
		return
	await RenderingServer.frame_post_draw
	_save(output_dir + "/contest.png")
	# Drive the real TeamMain finish path: attach the actual KingHead, then let
	# MatchController award the target score and emit match_finished.
	controller.set_held_participants([])
	game.player.get_node("Loadout").equip_limb_pair("fore", "crab")
	game.player.get_node("Loadout").equip_limb_pair("hind", "cat")
	game.player.get_node("Loadout").set_part("head", "cat")
	controller.advance_match_time(5.0)
	game._wear_head(game.player)
	game.match_controller.advance_match_time(90.0)
	var show := game.get_node("MatchPresentation/PresentationRoot/VictoryShow")
	for sample in [[0.92, "cheer"], [3.0, "spin"], [5.1, "wave"], [6.6, "pose"]]:
		while show._elapsed < sample[0]:
			await process_frame
		await RenderingServer.frame_post_draw
		_save(output_dir + "/mvp-" + sample[1] + ".png")
	await show.finished
	if not game.match_controller._finished or not game.hud.result_label.text.contains("90") or not game.hud.result_label.text.contains("达标"):
		push_error("Missing real target-score result in capture.")
		quit(1)
		return
	await RenderingServer.frame_post_draw
	_save(output_dir + "/result-rematch.png")
	print("MATCH PRESENTATION CAPTURED ", output_dir)
	quit(0)

func _save(path: String) -> void:
	var error := get_root().get_texture().get_image().save_png(path)
	if error != OK:
		push_error("Failed to save presentation capture: %s" % path)
