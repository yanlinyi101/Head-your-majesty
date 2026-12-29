extends SceneTree

const Team := preload("res://scenes/TeamMain.tscn")
const Photo := preload("res://scenes/RoyalPhoto.tscn")
const Bowling := preload("res://scenes/RoyalBowling.tscn")
var failures: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var game := Team.instantiate()
	root.add_child(game)
	await process_frame
	var rules: MatchController = game.match_controller
	rules.set_process(false)
	game.set_physics_process(false)
	var strip: Control = game.hud._strip
	var overlay: Control = game.local_players.members[0].overlay
	_check(strip.get("gains") == Vector2i.ZERO, "Opening totals should not trigger rewards")
	rules.set_held_participants(["player"])
	rules.advance_match_time(1.25)
	rules.set_held_participants(["ally_1"])
	rules.advance_match_time(1.25)
	_check(strip.get("gains") == Vector2i(1, 0) and overlay.get("personal_gain") == 0,
		"Two half points should pulse the team score once without a false personal point")
	rules.set_held_participants([])
	rules.set_carrier("player")
	rules.advance_match_time(0.5)
	_check(overlay.get("personal_gain") == 1 and rules.team_scores.coral == 1,
		"The player's first point must not give the team an extra point")
	game.hud.set_team_scores(rules.team_scores)
	_check(strip.get("gains") == Vector2i(1, 0), "A repeated total must not stack another reward")
	await process_frame
	await process_frame
	rules.set_carrier("bot_1")
	rules.advance_match_time(1.0)
	await process_frame
	await process_frame
	_check(strip.get("callout") == "追平", "Equalising a previous lead is a tie, not a reversal")
	rules.advance_match_time(1.0)
	await process_frame
	await process_frame
	_check(strip.get("callout") == "反超", "The previous leader must survive the intervening tie")
	rules.advance_match_time(80.0)
	game.match_presentation.show_match_event("match_point", {"team_scores": rules.team_scores})
	rules.advance_match_time(1.0)
	_check(game.match_presentation.current_cue.contains("7 合法性"), "Match point distance follows every new point")
	game.impact_confirmed.emit(game.player, game.get_node("ally_1"), 12.0)
	game.impact_confirmed.emit(game.player, game.bot, 12.0)
	game.bot.abilities.ram_crab.contact_blocked.emit(game.player, game.bot)
	var result := rules.finish_match()
	_check(result.get("hits", {}) == {"player": 1} and result.get("blocks", {}) == {"bot_1": 1},
		"Only enemy contacts and actual blocks should earn recognition, including on the losing team")
	_check(result.get("contributions", {}).get("ally_1") == 0.5,
		"The result must retain even a team member's half point")
	_check(game.hud.result_shade.has_node("Contributions"), "Show a contribution board at the actual finish")
	await process_frame
	await process_frame
	var board: Control = game.hud.result_shade.get_node_or_null("Contributions")
	if board:
		var header: Rect2 = game.hud.result_label.get_global_rect()
		_check(board.get_global_rect().encloses(header) and header.end.y <= board.global_position.y + 100 * board.scale.y + 1,
			"The winner must fit above the rows without a window resize")
		_check(board.get("honorees") == [["P2"], ["P1"], ["P2"]],
			"A losing player's confirmed hit deserves the same spotlight as the winner's goal and block")
	game.free()

	game = Photo.instantiate()
	root.add_child(game)
	await process_frame
	rules = game.match_controller
	strip = game.hud._strip
	rules.award_objective_points("teal", 5, {"bot_1": 5})
	await process_frame
	await process_frame
	rules.award_objective_points("coral", 9, {"player": 9})
	rules.award_objective_points("teal", 9, {"bot_1": 9})
	await process_frame
	await process_frame
	_check(strip.get("callout") != "反超" and strip.get("gains") == Vector2i(9, 9),
		"One exposure cannot announce a change of leader between the two tallies")
	_check(game.get_node("SpectatorDirector").last_event_kind() != "reversal",
		"The crowd must also wait for both halves of a single photo")
	_check(game.local_players.members[0].overlay.get("personal_gain") == 9, "Show the full personal photo score")
	rules.award_objective_points("coral", 5, {"player": 5})
	rules.finish_match()
	await process_frame
	await process_frame
	board = game.hud.result_shade.get_node("Contributions")
	_check(board.get("honorees") == [["P1", "P2"], [], []], "Share tied honours, never give awards for zeros")
	_check(game.hud.result_label.get_global_rect().end.y <= board.global_position.y + 132 * board.scale.y + 1,
		"Preliminary skill text cannot overlap player stats")
	game.free()

	game = Bowling.instantiate()
	root.add_child(game)
	await process_frame
	game.local_players.join_device(7, game.bot)
	for i in 3:
		game.match_controller.award_bowling_pin("teal", "player")
	_check(game.local_players.members[0].overlay.get("personal_gain") == 3
		and game.local_players.members[1].overlay.get("personal_gain") == 0,
		"Rapid pins combine in the striker's view only")
	_check(game.match_presentation.current_cue.contains("+3"), "Report a three-pin burst instead of repeating +1")
	game.free()
	await preload("res://tests/audio_teardown.gd").drain(self)
	for message in failures:
		push_error(message)
	if failures.is_empty():
		print("SCORE FEEDBACK PASSED")
	quit(0 if failures.is_empty() else 1)

func _check(passed: bool, message: String) -> void:
	if not passed:
		failures.append(message)
