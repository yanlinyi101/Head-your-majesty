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
	game.match_controller.award_bowling_pin("teal")
	var passed: bool = presentation.current_cue.contains("珊瑚队 +1") and presentation.current_cue.contains("青绿卫兵倒下")
	game.free()
	if passed:
		print("BOWLING PRESENTATION EVENT TESTS PASSED")
		quit(0)
	else:
		push_error("Bowling score event should show beneficiary team and fallen guard.")
		quit(1)
