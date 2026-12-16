extends SceneTree

const TeamScene: PackedScene = preload("res://scenes/TeamMain.tscn")

var failures: Array[String] = []

func _init() -> void:
	call_deferred("_run")

func _run() -> void:
	change_scene_to_packed(TeamScene)
	await scene_changed
	var game := current_scene
	await process_frame
	var presentation := game.get_node_or_null("MatchPresentation")
	_check(presentation != null, "TeamMain should create a separate match presentation layer.")
	if presentation != null:
		var cue_card := presentation.get_node("PresentationRoot/CueCard") as Control
		_check(cue_card.visible and presentation.current_cue.contains("王冠"), "Opening cue should introduce the crown objective.")
		var accept := InputEventAction.new()
		accept.action = "ui_accept"
		accept.pressed = true
		root.push_input(accept)
		_check(not cue_card.visible, "Confirm should skip the opening without starting a new match.")
		for brain in get_nodes_in_group("bot_brains"):
			brain.set_physics_process(false)
		game.match_controller.set_process(false)
		game._wear_head(game.bot)
		for n in 3:
			await process_frame
		_check(presentation.current_cue.contains("青绿队开始涨分"), "A teal first crown should identify teal.")
		game.match_controller.advance_match_time(72.0)
		for n in 50:
			await process_frame
		_check(presentation.current_cue.contains("18 合法性"), "Match point should show the actual distance to the target.")
		game.match_controller.advance_match_time(18.0)
		_check(game.hud.result_label.text.contains("青绿队 获胜") and game.hud.result_label.text.contains("达标"), "Target win should appear on the real result card.")
		_check(game.bot.has_node("VictoryCrown") and not game.player.has_node("VictoryCrown"), "Only winners should receive the visual award.")
		_check(presentation.rematch_available and game.get_node("PartPicks").pending.is_empty(), "Finish should close choices and enable rematch.")
		root.push_input(accept)
		await scene_changed
		await process_frame
		game = current_scene
		_check(game.match_controller.team_scores == {"coral": 0, "teal": 0}, "Rematch should reset team scores.")
		game.match_controller.finish_match("time")
		_check(game.hud.result_label.text.contains("平局") and game.hud.result_label.text.contains("超时"), "Timed tie should use the real result screen.")
		_check(game.find_children("VictoryCrown", "Sprite3D", true, false).is_empty(), "Draws should bow without a winning crown.")
	# Let the audio mixer release the ending jingle before this test exits.
	game.free()
	await create_timer(0.18).timeout
	if failures.is_empty():
		print("MATCH PRESENTATION TESTS PASSED")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
