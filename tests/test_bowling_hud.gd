extends SceneTree

const HudScene := preload("res://scenes/HUD.tscn")

func _initialize() -> void:
	var hud := HudScene.instantiate()
	root.add_child(hud)
	await process_frame
	var failures: Array[String] = []
	var switched := [false]
	var objective_mode := [""]
	hud.bowling_switch_requested.connect(func(): switched[0] = true)
	hud.objective_switch_requested.connect(func(mode: String): objective_mode[0] = mode)
	hud.configure_team_display({"coral": "珊瑚队", "teal": "青绿队"}, {})
	hud._unhandled_input(InputEventKey.new())
	var photo_key := InputEventKey.new()
	photo_key.keycode = KEY_F2
	photo_key.pressed = true
	hud._unhandled_input(photo_key)
	_check(objective_mode[0] == "photo", failures, "F2 should request the photo objective.")
	var delivery_key := InputEventKey.new()
	delivery_key.keycode = KEY_F3
	delivery_key.pressed = true
	hud._unhandled_input(delivery_key)
	_check(objective_mode[0] == "delivery", failures, "F3 should request the delivery objective.")
	hud.configure_objective_display("photo")
	hud.set_objective_status("机位 2 · 倒数 3")
	hud.set_team_scores({"coral": 2, "teal": 1}, 90)
	_check(hud.get_node("%PromptLabel").text.contains("倒数 3") and hud.get_node("%ScoreLabel").text.contains("合照分 2"), failures, "Photo HUD should show the countdown and team photo points.")
	hud.configure_bowling_display()
	hud.set_team_scores({"coral": 6, "teal": 4}, 90)
	_check(hud.get_node("%ScoreLabel").text.contains("击倒 6") and not hud.get_node("%ScoreLabel").text.contains("合法"), failures, "Bowling HUD should show the single live knockdown score.")
	_check(not hud.get_node("Root/PromptCard").visible, failures, "Bowling should leave the HUD clear until an actionable cue.")
	_check(not hud.get_node("%CarrierLabel").text.contains("国王头") and hud.get_node("%CarrierLabel").text.contains("预赛击球"), failures, "Bowling HUD should not show king-head carrier copy.")
	hud.show_result({"is_tie": false, "winners": ["coral"], "team_scores": {"coral": 8, "teal": 3}, "final_start_points": {"coral": 3, "teal": 0}})
	_check(hud.get_node("%ResultLabel").text.contains("击倒比分") and not hud.get_node("%ResultLabel").text.contains("决赛起始分"), failures, "Bowling result should show only this round's knockdown score.")
	if failures.is_empty():
		print("BOWLING HUD TESTS PASSED")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)

func _check(condition: bool, failures: Array[String], message: String) -> void:
	if not condition:
		failures.append(message)
