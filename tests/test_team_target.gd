extends SceneTree

const MatchScript := preload("res://scripts/game/match_controller.gd")
const TeamScene := preload("res://scenes/TeamMain.tscn")
const Tuning := preload("res://scripts/util/tuning.gd")
var failures: Array[String] = []
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	_test_exact_target()
	_test_fractional_team_and_contact()
	_test_large_step()
	_test_contact_only_timeout()
	_test_blocked_scoring()
	_test_timeout_and_legacy()
	await _test_real_scene_finish()
	if failures.is_empty():
		print("PASS test_team_target (%d checks)" % checks)
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)

func _match(team: bool = true) -> MatchController:
	var match_node := MatchScript.new()
	match_node.set_process(false)
	root.add_child(match_node)
	match_node.add_participant("player", "coral" if team else "")
	match_node.add_participant("ally_1", "coral" if team else "")
	match_node.add_participant("bot_1", "teal" if team else "")
	match_node.add_participant("bot_2", "teal" if team else "")
	return match_node

func _test_exact_target() -> void:
	var match_node := _match()
	var finishes := [0]
	match_node.match_finished.connect(func(_result): finishes[0] += 1)
	match_node.set_carrier("player")
	match_node.advance_match_time(89.999)
	_check(not match_node._finished and match_node.team_scores["coral"] == 89, "89.999 legitimacy does not finish early.")
	match_node.advance_match_time(0.001)
	_check(match_node._finished and match_node.team_scores["coral"] == 90, "The 90th legitimacy point immediately ends the team round.")
	_check(is_equal_approx(match_node.match_time_remaining, 90.0), "Target finish preserves the unused half-round.")
	var result := match_node.finish_match()
	_check(result.get("finish_reason") == "score_target", "Result identifies a target finish.")
	_check(result.get("target_score") == 90 and result.get("time_remaining") == 90.0, "Result records target and remaining time.")
	_check(result.winners == ["coral"] and not result.is_tie, "The first team at the target wins.")
	match_node.advance_match_time(1000.0)
	match_node.finish_match()
	_check(finishes[0] == 1 and match_node.team_scores["coral"] == 90, "Finished match emits once and awards no later points.")
	match_node.free()

func _test_fractional_team_and_contact() -> void:
	var match_node := _match()
	match_node.set_carrier("player")
	match_node.advance_match_time(88.6)
	match_node.set_carrier("ally_1")
	match_node.advance_match_time(0.4)
	_check(match_node.team_scores["coral"] == 89, "Teammate fractional wear scores combine into the same team total.")
	match_node.clear_carrier()
	match_node.set_held_participants(["ally_1"])
	match_node.advance_match_time(0.25)
	_check(not match_node._finished and match_node.team_scores["coral"] == 89, "The ordinary hold stability gate does not grant free target points.")
	match_node.advance_match_time(2.0)
	_check(match_node._finished and match_node.team_scores["coral"] == 90, "Half-rate loose-head holding can supply the final target point.")
	_check(is_equal_approx(match_node.match_time_remaining, 88.75), "Mixed wear/contact target time includes stability and half-rate scoring.")
	match_node.free()
	match_node = _match()
	match_node.set_carrier("player")
	match_node.advance_match_time(45.25)
	match_node.set_carrier("ally_1")
	match_node.advance_match_time(44.75)
	_check(match_node._finished and match_node.team_scores["coral"] == 90, "Team fractional aggregation triggers the target even if neither individual has 90.")
	match_node.free()

func _test_large_step() -> void:
	var match_node := _match()
	match_node.set_carrier("player")
	match_node.advance_match_time(180.0)
	_check(match_node._finished and match_node.team_scores["coral"] == 90, "A large timestep truncates scoring at the target.")
	_check(is_equal_approx(match_node.match_time_remaining, 90.0), "A large timestep truncates the clock at the crossing instant.")
	match_node.free()

func _test_contact_only_timeout() -> void:
	var match_node := _match()
	match_node.set_held_participants(["player"])
	match_node.advance_match_time(180.0)
	_check(match_node._finished and match_node.team_scores["coral"] == 89, "Contact alone with its stability gate does not reach 90 before timeout.")
	_check(match_node.finish_match().get("finish_reason") == "time", "A below-target round ends by time.")
	match_node.free()

func _test_blocked_scoring() -> void:
	var match_node := _match()
	match_node.set_carrier("player")
	match_node.advance_match_time(89.0)
	match_node.set_score_blocked("player", true)
	match_node.advance_match_time(1.0)
	_check(not match_node._finished and match_node.team_scores["coral"] == 89, "Ultra-blocked wearing cannot reach the target.")
	match_node.clear_carrier()
	match_node.set_score_blocked("player", false)
	match_node.set_held_participants(["player", "ally_1"])
	match_node.advance_match_time(2.0)
	_check(not match_node._finished and match_node.team_scores["coral"] == 89, "Contested holding does not finish the round.")
	match_node.set_held_participants(["player"])
	match_node.advance_match_time(2.25)
	_check(match_node._finished, "A fresh stable hold resumes progress and finishes at 90.")
	match_node.free()

func _test_timeout_and_legacy() -> void:
	var match_node := _match()
	match_node.set_carrier("player")
	match_node.advance_match_time(40.0)
	match_node.set_carrier("bot_1")
	match_node.advance_match_time(40.0)
	match_node.clear_carrier()
	match_node.advance_match_time(100.0)
	var result := match_node.finish_match()
	_check(result.is_tie and result.get("finish_reason") == "time", "Below-target tied timeout retains the existing draw.")
	match_node.free()
	match_node = _match(false)
	match_node.set_carrier("player")
	match_node.advance_match_time(90.0)
	_check(not match_node._finished and match_node.scores["player"] == 90, "Legacy individual mode keeps its full timed round.")
	match_node.advance_match_time(90.0)
	_check(match_node._finished and match_node.scores["player"] == 180, "Legacy mode can continue scoring beyond the team target.")
	match_node.free()

func _test_real_scene_finish() -> void:
	var game := TeamScene.instantiate()
	root.add_child(game)
	await process_frame
	game.match_controller.set_process(false)
	for brain in get_nodes_in_group("bot_brains"):
		brain.set_physics_process(false)
	_check(game.hud.score_label.text.contains("90") and game.hud.opponent_label.text.contains("90"), "Actual team HUD shows both target totals at round start.")
	game._wear_head(game.player)
	game.match_controller.advance_match_time(45.0)
	var progress_bars := 0
	for node in game.hud.find_children("*", "ProgressBar", true, false):
		if is_equal_approx(node.max_value, 90.0):
			progress_bars += 1
	_check(progress_bars == 2, "Actual HUD supplies one target progress bar for each team.")
	game.match_controller.advance_match_time(45.0)
	_check(game.match_controller._finished and game.hud.result_shade.visible, "Target finish uses the actual match result screen.")
	var show: Node = game.match_presentation.get_node_or_null("PresentationRoot/VictoryShow")
	_check(show != null and show.seat_id == "P1" and show.character == "木偶",
		"Winning with only the crown must leave P1's animal head slot empty.")
	for actor in game.actors:
		_check(not actor.can_act() and not actor.can_interact(), "Target finish disables each participant's actions.")
	_check(game.event_log.count("match_finished") == 1, "Actual target finish records one match-finished event.")
	var events: Array = game.event_log.events
	var final_event: Dictionary = events[events.size() - 1] if not events.is_empty() else {}
	_check(final_event.get("finish_reason") == "score_target" and final_event.get("target_score") == 90, "Actual event identifies an early target win.")
	game.free()
	await preload("res://tests/audio_teardown.gd").drain(self)
	_check(not is_instance_valid(show), "Leaving during the victory show should free the stage.")

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)
