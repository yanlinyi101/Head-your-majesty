extends SceneTree

func _initialize() -> void:
	var failures: Array[String] = []
	for tied in [false, true]:
		var match_rules := MatchController.new()
		match_rules.match_mode = "bowling"
		match_rules.add_participant("player", "coral")
		match_rules.add_participant("bot", "teal")
		match_rules.set_carrier("player")
		match_rules.advance_match_time(10.0)
		match_rules.clear_carrier()
		match_rules.set_held_participants(["bot"])
		match_rules.advance_match_time(10.0)
		if match_rules.team_scores != {"coral": 0, "teal": 0}:
			failures.append("Carrying a head changed the bowling score")
		for pin in 91:
			match_rules.award_bowling_pin("teal")
			if tied:
				match_rules.award_bowling_pin("coral")
		match_rules.advance_match_time(40.0)
		if match_rules._finished or not match_rules._part_pick_at_sixty or match_rules.team_scores.coral != 91:
			failures.append("Bowling did not continue past 90 points to the one-minute limb pick")
		match_rules.advance_match_time(120.0)
		if not match_rules._finished:
			failures.append("Bowling did not finish at three minutes")
		var result := match_rules.finish_match()
		if result.has("final_start_points") or result.is_tie != tied or not "coral" in result.winners:
			failures.append("Wrong standalone result for tie=%s: %s" % [tied, result])
		match_rules.award_bowling_pin("teal")
		if match_rules.team_scores.coral != 91:
			failures.append("A guard scored after the result")
		match_rules.free()
	for reason in failures:
		push_error(reason)
	if failures.is_empty():
		print("ROYAL BOWLING RULES PASSED")
	quit(0 if failures.is_empty() else 1)
