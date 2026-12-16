extends SceneTree

const HUDScene: PackedScene = preload("res://scenes/HUD.tscn")

var failures: Array[String] = []

func _initialize() -> void:
	var hud := HUDScene.instantiate()
	root.add_child(hud)
	root.size = Vector2i(1280, 720)
	await process_frame
	if not hud.has_method("set_local_player_count"):
		failures.append("HUD should expose set_local_player_count(count) for local multiplayer layouts.")
		push_error(failures[0])
		hud.free()
		quit(1)
		return
	await _check_compact_layout(hud, 2, Vector2i(1280, 720))
	await _check_compact_layout(hud, 4, Vector2i(1920, 1080))
	hud.set_local_player_count(1)
	await process_frame
	var top_bar: Control = hud.get_node("Root/TopBar")
	var prompt_card: Control = hud.get_node("Root/PromptCard")
	if not hud.ability_card.visible or hud.get_node("Root/PromptCard/PromptStack/CooldownBar").visible:
		failures.append("Returning to one local player should restore the ability card and hide the empty cooldown gauge.")
	if top_bar.get_global_rect().size.y > 100.0 or prompt_card.get_global_rect().size.y > 100.0:
		failures.append("Single-player HUD top and bottom status areas should stay within the paper-HUD height budget.")
	var normal_style: StyleBox = top_bar.get_theme_stylebox("panel")
	print("HUD_GEOMETRY single top=%s prompt=%s" % [top_bar.get_global_rect(), prompt_card.get_global_rect()])
	if hud.score_label.get_theme_font_size("font_size") <= 0 or hud.timer_label.get_theme_font_size("font_size") <= 0 or normal_style == null:
		failures.append("Single-player HUD should retain readable score/timer styles and card styling.")
	if hud.get_node("Root/PromptCard").visible:
		failures.append("The idle one-player HUD should keep the action area clear.")
	hud.set_practice_mode()
	if not hud.carrier_label.text.contains("王冠") or hud.prompt_label.text.contains("F7"):
		failures.append("Practice should introduce the crown objective without debug shortcuts.")
	hud.show_result({"winners": ["coral"], "team_scores": {"coral": 1, "teal": 0}, "is_tie": false})
	await process_frame
	var reset_rect: Rect2 = hud.get_node("Root/ResetButton").get_global_rect()
	if not hud.get_node("Root/ResetButton").visible or not Rect2(Vector2.ZERO, Vector2(root.size)).encloses(reset_rect):
		failures.append("The reset button should stay reachable while a result overlay is visible.")
	hud.free()
	if failures.is_empty():
		print("LOCAL HUD TESTS PASSED")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)

func _check_compact_layout(hud: CanvasLayer, count: int, viewport_size: Vector2i) -> void:
	root.size = viewport_size
	hud.set_local_player_count(count)
	await process_frame
	var top_bar: Control = hud.get_node("Root/TopBar")
	var prompt_card: Control = hud.get_node("Root/PromptCard")
	var reset_button: Control = hud.get_node("Root/ResetButton")
	var top_rect := top_bar.get_global_rect()
	var prompt_rect := prompt_card.get_global_rect()
	var reset_rect := reset_button.get_global_rect()
	print("HUD_GEOMETRY split%d size=%s top=%s prompt=%s reset=%s" % [count, viewport_size, top_rect, prompt_rect, reset_rect])
	if top_rect.size.y > 100.0 or top_rect.end.y > 100.0 or (viewport_size.x == 1280 and top_rect.size.x > 1000.0):
		failures.append("Compact top bar for %d players exceeds the 100-pixel split-screen budget." % count)
	var compact_style: StyleBox = top_bar.get_theme_stylebox("panel")
	if hud.score_label.get_theme_font_size("font_size") <= 0 or hud.timer_label.get_theme_font_size("font_size") <= 0 or compact_style == null:
		failures.append("Compact HUD should use readable compact fonts and card styling.")
	if prompt_rect.size.y > 60.0 or prompt_rect.position.y < viewport_size.y - 60.0 or prompt_rect.end.y > viewport_size.y:
		failures.append("Compact bottom controls for %d players should fit within the reserved 60-pixel bottom region." % count)
	if hud.ability_card.visible or hud.get_node("Root/PromptCard/PromptStack/CooldownBar").visible:
		failures.append("Compact HUD should hide global ability status and cooldown UI.")
	if reset_rect.intersects(top_rect) or reset_rect.intersects(prompt_rect):
		failures.append("Compact reset button must stay clear of the top bar and prompt status.")
	if reset_rect.end.x > viewport_size.x or reset_rect.position.x < 0.0:
		failures.append("Compact reset button should remain inside the viewport.")
	if hud.score_label.text.find("合法性") < 0 or hud.opponent_label.text.find("合法性") < 0:
		failures.append("Compact HUD should keep both team legitimacy totals visible.")
	if hud.prompt_label.text.contains("F5") or hud.prompt_label.text.contains("LT/RT"):
		failures.append("The shared HUD should leave controls to each seat's contextual bubble.")
