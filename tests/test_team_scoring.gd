extends SceneTree

const MatchController := preload("res://scripts/game/match_controller.gd")
const MatchRulesTests := preload("res://tests/test_match_rules.gd")

func _initialize() -> void:
	var failures: Array[String] = []
	failures.append_array(MatchRulesTests.new().run())
	_test_held_participants_score_half_rate(failures)
	_test_two_hands_for_one_player_are_deduplicated(failures)
	_test_stability_gate_and_holder_change(failures)
	_test_contested_holding_pauses_for_allies_and_opponents(failures)
	_test_blocked_holder_and_worn_head_precedence(failures)
	_test_fractional_points_stay_with_each_player(failures)
	_test_fractional_scoring_is_partition_invariant(failures)
	_test_team_winner_and_tie(failures)
	_test_deadline_clamps_scoring_and_finish_is_final(failures)
	if failures.is_empty():
		print("TEAM SCORING TESTS PASSED")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)

func _test_held_participants_score_half_rate(failures: Array[String]) -> void:
	var ctrl := _team_match()
	ctrl.set_held_participants(["p1"])
	ctrl.advance_match_time(0.25)
	if ctrl.scores["p1"] != 0:
		failures.append("The 0.25 second hold gate must not itself award points.")
	ctrl.advance_match_time(2.0)
	if ctrl.scores["p1"] != 1 or ctrl.team_scores["red"] != 1:
		failures.append("Expected one individual and team point after two eligible holding seconds.")
	ctrl.free()

func _test_two_hands_for_one_player_are_deduplicated(failures: Array[String]) -> void:
	var ctrl := _team_match()
	ctrl.set_held_participants(["p1", "p1"])
	ctrl.advance_match_time(0.25)
	ctrl.advance_match_time(2.0)
	if ctrl.scores["p1"] != 1:
		failures.append("Two hands from one player must count as one holder at half rate.")
	ctrl.free()

func _test_stability_gate_and_holder_change(failures: Array[String]) -> void:
	var ctrl := _team_match()
	ctrl.set_held_participants(["p1"])
	ctrl.advance_match_time(0.2)
	ctrl.set_held_participants(["p2"])
	ctrl.advance_match_time(0.25)
	if ctrl.scores["p1"] != 0 or ctrl.scores["p2"] != 0:
		failures.append("Changing the holder must reset the stability gate and not transfer progress.")
	ctrl.advance_match_time(2.0)
	if ctrl.scores["p2"] != 1:
		failures.append("A new stable holder should score after the gate and two seconds at half rate.")
	ctrl.free()

func _test_contested_holding_pauses_for_allies_and_opponents(failures: Array[String]) -> void:
	var ctrl := _team_match()
	ctrl.set_held_participants(["p1", "p2"])
	ctrl.advance_match_time(4.0)
	if ctrl.scores["p1"] != 0 or ctrl.scores["p2"] != 0:
		failures.append("Multiple allied holders must pause scoring.")
	ctrl.set_held_participants(["p1", "p3"])
	ctrl.advance_match_time(4.0)
	if ctrl.scores["p1"] != 0 or ctrl.scores["p3"] != 0:
		failures.append("Contested holding across teams must pause scoring.")
	ctrl.set_held_participants(["p1"])
	ctrl.advance_match_time(0.25)
	ctrl.advance_match_time(2.0)
	if ctrl.scores["p1"] != 1:
		failures.append("A single holder should resume only after a fresh stability gate.")
	ctrl.free()

func _test_blocked_holder_and_worn_head_precedence(failures: Array[String]) -> void:
	var ctrl := _team_match()
	ctrl.set_carrier("p1")
	ctrl.set_score_blocked("p1", true)
	ctrl.advance_match_time(3.0)
	if ctrl.scores["p1"] != 0:
		failures.append("A score-blocked wearer must not produce points.")
	ctrl.clear_carrier()
	ctrl.set_held_participants(["p1"])
	ctrl.advance_match_time(3.0)
	if ctrl.scores["p1"] != 0:
		failures.append("A score-blocked holder must not produce points.")
	ctrl.set_score_blocked("p1", false)
	ctrl.set_carrier("p2")
	ctrl.set_held_participants(["p1"])
	ctrl.advance_match_time(2.0)
	if ctrl.scores["p1"] != 0 or ctrl.scores["p2"] != 2:
		failures.append("Wearing must take precedence over hand contact and score at the wear rate.")
	ctrl.free()

func _test_fractional_points_stay_with_each_player(failures: Array[String]) -> void:
	var ctrl := _team_match()
	ctrl.set_held_participants(["p1"])
	ctrl.advance_match_time(0.25)
	ctrl.advance_match_time(1.0)
	ctrl.set_held_participants(["p2"])
	ctrl.advance_match_time(0.25)
	ctrl.advance_match_time(1.0)
	if ctrl.scores["p1"] != 0 or ctrl.scores["p2"] != 0:
		failures.append("Each player's partial point must stay with that player instead of combining into an individual point.")
	if ctrl.team_scores["red"] != 1:
		failures.append("Team totals should aggregate fractional contributions without frame rounding.")
	ctrl.free()

func _test_fractional_scoring_is_partition_invariant(failures: Array[String]) -> void:
	var one_step := _team_match()
	one_step.set_held_participants(["p1"])
	one_step.advance_match_time(2.25)
	var frames := _team_match()
	frames.set_held_participants(["p1"])
	for _frame in range(135):
		frames.advance_match_time(1.0 / 60.0)
	if one_step.scores["p1"] != 1 or frames.scores["p1"] != 1 or frames.team_scores["red"] != 1:
		failures.append("Scoring the same 2.25 second hold in one step or 135 frames should award one point.")
	one_step.free()
	frames.free()

func _test_team_winner_and_tie(failures: Array[String]) -> void:
	var ctrl := _team_match()
	ctrl.scores["p1"] = 4
	ctrl.scores["p2"] = 1
	ctrl.scores["p3"] = 2
	var result := ctrl.finish_match()
	if result.get("winners", []) != ["red"] or result.get("highest_score", -1) != 5 or result.get("scores", {}).get("p1", -1) != 4:
		failures.append("Team mode should select the team with the highest combined individual score.")
	ctrl.free()
	ctrl = _team_match()
	ctrl.scores["p1"] = 5
	ctrl.scores["p3"] = 5
	result = ctrl.finish_match()
	if result.get("is_tie", false) != true or result.get("highest_score", -1) != 5 or result.get("winners", []).size() != 2:
		failures.append("Equal positive team totals should produce a team tie.")
	ctrl.free()

func _test_deadline_clamps_scoring_and_finish_is_final(failures: Array[String]) -> void:
	var ctrl := _team_match()
	ctrl.match_time_remaining = 1.0
	ctrl.set_carrier("p1")
	ctrl.advance_match_time(4.0)
	ctrl.set_carrier("p2")
	ctrl.advance_match_time(10.0)
	if ctrl.scores["p1"] != 1 or ctrl.scores["p2"] != 0:
		failures.append("Scoring must clamp to remaining match time and stop after finish.")
	ctrl.free()

func _team_match() -> MatchController:
	var ctrl := MatchController.new()
	ctrl.add_participant("p1", "red")
	ctrl.add_participant("p2", "red")
	ctrl.add_participant("p3", "blue")
	return ctrl
