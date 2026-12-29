extends SceneTree

const BowlingScene := preload("res://scenes/RoyalBowling.tscn")

func _initialize() -> void:
	change_scene_to_packed(BowlingScene)
	await scene_changed
	await process_frame
	var game := current_scene
	var presentation := game.get_node_or_null("MatchPresentation")
	if presentation == null:
		push_error("Team scene should create MatchPresentation.")
		quit(1)
		return
	var rules: MatchController = game.match_controller
	var failures: Array[String] = []
	rules.award_bowling_pin("teal")
	if not presentation.current_cue.contains("珊瑚队 +1") or not presentation.current_cue.contains("青绿卫兵倒下") or presentation.current_cue.contains("乌龙"):
		failures.append("An unclaimed ball should name only the beneficiary and the fallen guard.")
	rules.award_bowling_pin("coral", "player")
	rules.award_bowling_pin("coral", "player")
	if not presentation.current_cue.contains("青绿队 +2") or not presentation.current_cue.contains("乌龙"):
		failures.append("A coral own goal chain should be identified and merged for teal.")
	if rules.team_scores != {"coral": 1, "teal": 2} or rules.scores.player != 0:
		failures.append("Neither an unclaimed ball nor an own goal awards a personal point.")
	rules.award_bowling_pin("coral")
	if presentation.current_cue.contains("乌龙"):
		failures.append("An unclaimed ball must not inherit the previous striker's own goal.")
	rules.award_bowling_pin("teal", "player")
	if presentation.current_cue.contains("乌龙") or not presentation.current_cue.contains("珊瑚队 +2") or rules.scores.player != 1:
		failures.append("An ordinary pin should keep the team combo and credit the player.")
	game.free()
	await preload("res://tests/audio_teardown.gd").drain(self)
	if failures.is_empty():
		print("BOWLING PRESENTATION EVENT TESTS PASSED")
		quit(0)
	else:
		for message in failures:
			push_error(message)
		quit(1)
