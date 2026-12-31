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
		var show := presentation.get_node_or_null("PresentationRoot/VictoryShow")
		_check(show != null and not presentation.rematch_available and game.get_node("PartPicks").pending.is_empty(), "The victory show closes choices and holds rematch.")
		if show != null:
			_check(show.DURATION >= 5.0 and show.DURATION <= 10.0, "Victory lasts five to ten seconds.")
			show._process(show.DURATION - 0.5)
			root.push_input(accept)
			_check(not game._reset_requested and not presentation.rematch_available, "Confirm cannot restart during the victory show.")
			show._process(0.5)
			await process_frame
		_check(presentation.rematch_available, "Rematch should unlock after the victory show.")
		root.push_input(accept)
		await scene_changed
		await process_frame
		game = current_scene
		_check(game.match_controller.team_scores == {"coral": 0, "teal": 0}, "Rematch should reset team scores.")
		game.match_controller.finish_match("time")
		_check(game.match_presentation.rematch_available and not game.match_presentation.has_node("PresentationRoot/VictoryShow"), "A draw goes straight to the result actions.")
		_check(game.hud.result_label.text.contains("平局") and game.hud.result_label.text.contains("超时"), "Timed tie should use the real result screen.")
		_check(game.find_children("VictoryCrown", "Sprite3D", true, false).is_empty(), "Draws should bow without a winning crown.")
	game.free()
	await _check_late_match()
	await preload("res://tests/audio_teardown.gd").drain(self)
	if failures.is_empty():
		print("MATCH PRESENTATION TESTS PASSED")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)

func _check_late_match() -> void:
	for sample in [[35, "倒计时", 37], [38, "追平", 40], [39, "翻盘", 41]]:
		var game := TeamScene.instantiate()
		root.add_child(game)
		await process_frame
		var rules: MatchController = game.match_controller
		var display: MatchPresentation = game.match_presentation
		rules.match_time_remaining = 2.0
		rules.scores.player = 40
		rules.scores.bot_1 = sample[0]
		rules._refresh_team_scores()
		game.get_node("SpectatorDirector")._process(0.016)
		display._process(0.016)
		_check(display.current_cue.contains(sample[1]), "At 40–%d with 2s left, got %s" % [sample[0], display.current_cue])
		if sample[0] == 35:
			_check(not display.current_cue.contains("赛点") and not display.current_cue.contains("翻盘"), "An unreachable tie needs neutral time information only")
		rules.set_carrier("bot_1")
		rules.advance_match_time(2.0)
		_check(rules.team_scores.teal == sample[2] and rules._finished, "Full-speed possession must match the announced outcome")
		game.free()

	var game := TeamScene.instantiate()
	root.add_child(game)
	await process_frame
	var rules: MatchController = game.match_controller
	var display: MatchPresentation = game.match_presentation
	rules.match_time_remaining = 1.5
	rules.scores.bot_1 = 40
	rules.scores.player = 39
	rules._point_accumulators.player = 0.25
	rules._point_accumulators.ally_1 = 0.25
	rules._refresh_team_scores()
	display.show_match_event("match_point")
	_check(display.current_cue.contains("翻盘"), "Two teammates' quarters plus 1.5s reach 41")
	rules.advance_match_time(0.1)
	display._process(0.1)
	_check(display.current_cue.contains("追平"), "At 39.5 plus 1.4s only a tie is reachable")
	rules.advance_match_time(1.0)
	display._process(1.0)
	_check(display.current_cue.contains("倒计时") and not display.current_cue.contains("追平"), "At 39.5 plus 0.4s even a tie is out of reach")
	rules._award_points("player", 0.5)
	_check(display.current_cue.contains("战平"), "A tie during the countdown must clear the trailing-team instruction")
	game.free()

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
