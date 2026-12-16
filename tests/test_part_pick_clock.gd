extends SceneTree

const MatchScript := preload("res://scripts/game/match_controller.gd")

var failures: Array[String] = []

func _initialize() -> void:
	_test_regular_boundaries_and_large_delta()
	_test_team_target_at_ninety_seconds_only_emits_sixty()
	_test_target_wins_at_exact_boundary()
	_test_timeout_after_fixed_steps()
	if failures.is_empty():
		print("PASS test_part_pick_clock")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)

func _match(team: bool) -> MatchController:
	var match_node := MatchScript.new()
	match_node.set_process(false)
	root.add_child(match_node)
	match_node.add_participant("player", "coral" if team else "")
	if team:
		match_node.add_participant("bot", "teal")
	return match_node

func _test_regular_boundaries_and_large_delta() -> void:
	var match_node := _match(false)
	var picks: Array[int] = []
	match_node.part_pick_due.connect(func(pick_count: int): picks.append(pick_count))
	match_node.advance_match_time(30.0)
	_check(picks.is_empty(), "MatchController does not emit the opening pick before 60 seconds.")
	match_node.advance_match_time(30.0)
	_check(picks == [1], "MatchController emits one pick exactly at 60 seconds.")
	match_node.advance_match_time(60.0)
	_check(picks == [1] and is_equal_approx(match_node.match_time_remaining, 60.0), "No additional pick is emitted at 120 seconds.")
	match_node.advance_match_time(60.0)
	_check(picks == [1] and match_node._finished, "No additional pick is emitted at 180 seconds and the match times out.")
	match_node.free()

func _test_team_target_at_ninety_seconds_only_emits_sixty() -> void:
	var match_node := _match(true)
	var picks: Array[int] = []
	match_node.part_pick_due.connect(func(pick_count: int): picks.append(pick_count))
	match_node.set_carrier("player")
	match_node.advance_match_time(90.0)
	_check(match_node._finished and match_node._finish_reason == "score_target", "Team target still ends the match at 90 scored seconds.")
	_check(picks == [1], "An early 90-second win emits the 60-second pick but not a 120-second pick.")
	_check(is_equal_approx(match_node.match_time_remaining, 90.0), "Early target finish preserves the unused clock.")
	match_node.free()

func _test_target_wins_at_exact_boundary() -> void:
	var match_node := _match(true)
	var order: Array[String] = []
	match_node.part_pick_due.connect(func(_pick_count: int): order.append("pick"))
	match_node.match_finished.connect(func(_result: Dictionary): order.append("finish"))
	match_node.scores["player"] = 89
	match_node.set_score_blocked("player", true)
	match_node.advance_match_time(59.0)
	match_node.set_score_blocked("player", false)
	match_node.set_carrier("player")
	match_node.advance_match_time(1.0)
	_check(order == ["finish"], "At an exact coincident boundary, settlement takes priority over the 60-second pick signal.")
	match_node.free()

func _test_timeout_after_fixed_steps() -> void:
	var match_node := _match(true)
	for frame in 10800:
		match_node.advance_match_time(1.0 / 60.0)
	_check(match_node._finished and match_node.match_time_remaining == 0.0, "A game played at 60 fps settles after 180 seconds.")
	match_node.free()

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
