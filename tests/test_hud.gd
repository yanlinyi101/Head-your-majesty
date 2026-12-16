extends SceneTree

const HudScene := preload("res://scenes/HUD.tscn")
const TeamScene := preload("res://scenes/TeamMain.tscn")
const ControlBindings := preload("res://scripts/util/control_bindings.gd")

class InputProbe extends Node:
	var mouse_presses := 0

	func _unhandled_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			mouse_presses += 1

func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	root.content_scale_size = Vector2i(1280, 720)
	root.gui_disable_input = false
	var hud = HudScene.instantiate()
	root.add_child(hud)
	await process_frame
	var errors: Array[String] = []
	if not hud.has_method("set_action_status"):
		errors.append("HUD should expose set_action_status.")
	else:
		await _test_hud_data(hud, errors)
	hud.free()
	if errors.is_empty():
		print("HUD TESTS PASSED")
		quit(0)
	else:
		for error in errors:
			push_error(error)
		quit(1)

func _test_hud_data(hud: CanvasLayer, errors: Array[String]) -> void:
	var timer: Label = hud.get_node("%TimerLabel")
	var player_score: Label = hud.get_node("%ScoreLabel")
	var opponent_score: Label = hud.get_node("%OpponentLabel")
	var carrier: Label = hud.get_node("%CarrierLabel")
	var prompt: Label = hud.get_node("%PromptLabel")
	var result: Label = hud.get_node("%ResultLabel")
	var shade: ColorRect = hud.get_node("%ResultShade")
	var cooldown: ProgressBar = hud.get_node("%CooldownBar")
	var reset_button: Button = hud.get_node_or_null("%ResetButton")
	if reset_button == null:
		errors.append("HUD should expose a quick reset button.")
	if shade.visible:
		errors.append("Result overlay should start hidden.")
	hud.set_time(61.2)
	if timer.text != "01:02":
		errors.append("Timer should round up to the next whole second.")
	hud.set_time(-2.0)
	if timer.text != "00:00":
		errors.append("Timer should clamp at zero.")
	hud.set_scores({"player": 7, "bot_1": 4})
	if not player_score.text.contains("合法性") or not player_score.text.contains("7"):
		errors.append("Player score should update under 合法性.")
	if not opponent_score.text.contains("合法性") or not opponent_score.text.contains("4"):
		errors.append("Opponent score should update under 合法性.")
	hud.set_carrier("")
	if not carrier.text.contains("无"):
		errors.append("Empty carrier should be shown as 无.")
	hud.set_carrier("bot_1")
	if not carrier.text.contains("对手"):
		errors.append("Carrier HUD should use the Chinese opponent label.")
	hud.set_hand_status("head", "free", true)
	if not prompt.text.contains("左手") or not prompt.text.contains("头") or prompt.text.contains("右手"):
		errors.append("A held object should name only the occupied hand.")
	hud.set_pickup_visible(true)
	if not prompt.text.contains("正在举头"):
		errors.append("Raising the head should show progress without a control list.")
	hud.set_action_status("fallen", 0.0)
	if prompt.text != "倒地" or cooldown.visible:
		errors.append("A fallen player should see recovery status without a ready gauge.")
	hud.set_pickup_visible(false)
	hud.set_hand_status("free", "free", false)
	hud.set_action_status("standing", 0.0)
	if hud.get_node("Root/PromptCard").visible:
		errors.append("An idle HUD should leave the arena clear for contextual guidance.")
	hud.set_action_status("standing", 1.0)
	if prompt.text != "飞扑冷却" or cooldown.value != 100.0 or not cooldown.visible:
		errors.append("The cooldown gauge should appear while a lunge is recharging.")
	hud.set_scoring_status("国王头待争夺")
	hud.set_action_status("fallen", 0.0)
	if not carrier.text.contains("待争夺") or not prompt.text.contains("倒地"):
		errors.append("The score strip and action feedback should each retain their own context.")
	hud.set_scoring_status("")
	hud.set_context_feedback("抓实 · 左手", "grab")
	if not prompt.text.contains("抓实") or not prompt.text.contains("左手"):
		errors.append("Combat context feedback should appear in the live prompt.")
	hud.set_context_feedback("飞扑受阻 · 双手均已占用", "blocked")
	if not prompt.text.contains("飞扑受阻") or not prompt.text.contains("双手"):
		errors.append("Blocked lunge feedback should explain the actual reason.")
	hud.show_result({"is_tie": false, "winners": ["player"], "highest_score": 7})
	if not shade.visible or not result.text.contains("你") or not result.text.contains("合法性") or not result.text.contains("7"):
		errors.append("Result HUD should show winner and latest scores without a scores field.")
	hud.show_result({"is_tie": true, "highest_score": 7})
	if not result.text.contains("平局"):
		errors.append("Tied matches should show a Chinese draw result.")
	for control in hud.find_children("*", "Control", true, false):
		var expected_filter := Control.MOUSE_FILTER_STOP if control == reset_button else Control.MOUSE_FILTER_IGNORE
		if control.mouse_filter != expected_filter:
			errors.append("All HUD Controls should ignore mouse input.")
			break
	await _test_team_ultra_badges(errors)
	await _test_reset_button_input(hud, errors)
	await _test_rebound_ultra_hint(hud, errors)

func _test_team_ultra_badges(errors: Array[String]) -> void:
	var team := TeamScene.instantiate()
	root.add_child(team)
	await process_frame
	var actors: Array = team.get("actors")
	var team_hud: CanvasLayer = team.get_node("HUD")
	if actors.size() != 4 or not team_hud.has_method("set_team_ultras"):
		errors.append("Team HUD should accept the four real actors through set_team_ultras(actors).")
		team.free()
		await process_frame
		return
	team_hud.call("set_team_ultras", actors)
	await process_frame
	var badges: Variant = team_hud.get("_team_ultra_badges")
	if not badges is Dictionary:
		errors.append("Team HUD should retain Ultra badges by team in _team_ultra_badges.")
		team.free()
		await process_frame
		return
	if not badges.has("coral") or not badges.has("teal") or badges["coral"].size() != 2 or badges["teal"].size() != 2:
		errors.append("Each team should have two stable Ultra badge slots.")
		team.free()
		await process_frame
		return
	var coral_empty := badges.get("coral", []) as Array
	var teal_empty := badges.get("teal", []) as Array
	for badge in coral_empty + teal_empty:
		if _badge_text(badge).contains("猫") or _badge_text(badge).contains("鹰"):
			errors.append("An empty Ultra slot must not report a stored or active animal.")
			break
		var member_label: Label = badge.get("member_label") as Label
		var status_label: Label = badge.get("status_label") as Label
		var portrait: TextureRect = badge.get("portrait") as TextureRect
		if member_label == null or member_label.get_theme_font_size("font_size") < 11 or status_label == null or status_label.get_theme_font_size("font_size") < 11:
			errors.append("Ultra badge member and status text must remain at least 11px readable.")
			break
		if portrait == null or portrait.custom_minimum_size.x < 40.0 or portrait.custom_minimum_size.y < 40.0:
			errors.append("Ultra badge portraits must retain a readable 40px minimum.")
			break
	var coral_actors: Array = []
	var teal_actors: Array = []
	for actor in actors:
		if str(actor.team_id) == "coral":
			coral_actors.append(actor)
		elif str(actor.team_id) == "teal":
			teal_actors.append(actor)
	if coral_actors.size() != 2 or teal_actors.size() != 2:
		errors.append("Real team fixture should expose two actors per team for Ultra badge states.")
		team.free()
		await process_frame
		return
	var coral_first = coral_actors[0]
	var coral_second = coral_actors[1]
	var teal_first = teal_actors[0]
	var teal_second = teal_actors[1]
	coral_first.get_node("Loadout").set_part("head", "")
	team_hud.set_ability_status(coral_first)
	team_hud.set_team_ultras(actors)
	if not team_hud.ability_status_label.text.contains("无头") or not _badge_text(badges["coral"][0]).contains("暂停"):
		errors.append("A headless player's HUD and team badge should show paused charge.")
	coral_first.get_node("Loadout").set_part("head", "cat")
	coral_first.abilities.state.stored_species = "cat"
	coral_first.abilities.state.energy = coral_first.abilities.state.energy_threshold
	coral_second.abilities.state.active_species = "eagle"
	coral_second.abilities.state.active_time_remaining = 3.5
	coral_second.abilities.state.stored_species = "cat"
	coral_second.abilities.state.energy = coral_second.abilities.state.energy_threshold
	teal_first.abilities.state.stored_species = "eagle"
	teal_first.abilities.state.energy = teal_first.abilities.state.energy_threshold
	teal_second.abilities.state.stored_species = "cat"
	teal_second.abilities.state.energy = teal_second.abilities.state.energy_threshold
	teal_second.abilities.state.crowned = true
	team_hud.call("set_team_ultras", actors)
	await process_frame
	badges = team_hud.get("_team_ultra_badges")
	var coral_text := _badge_text(badges["coral"][0])
	var active_and_stored_text := _badge_text(badges["coral"][1])
	var eagle_text := _badge_text(badges["teal"][0])
	var locked_text := _badge_text(badges["teal"][1])
	if not coral_text.contains("猫") or not active_and_stored_text.contains("存猫") or _badge_species(badges["coral"][1], "species") != "eagle":
		errors.append("Stored cat, active eagle, and the next stored cat should be visible on real actor badges.")
	if not eagle_text.contains("鹰") or _badge_species(badges["teal"][1], "stored_species") != "cat" or (not locked_text.contains("锁") and not locked_text.contains("暂停")):
		errors.append("Crowned stored Ultra should retain its animal and show a locked or paused marker.")
	team_hud.set_team_scores({"coral": 89, "teal": 12})
	if not team_hud.get_node("%ScoreLabel").text.contains("89/90") or not team_hud.get_node("%OpponentLabel").text.contains("12/90"):
		errors.append("Team HUD should preserve the existing 90-point target display.")
	var progress_count := 0
	for node in team_hud.find_children("*", "ProgressBar", true, false):
		if is_equal_approx(float(node.max_value), 90.0):
			progress_count += 1
	if progress_count < 2:
		errors.append("Both team target progress bars should keep a max of 90.")
	var local_players = team.get_node_or_null("LocalPlayers")
	if local_players != null:
		local_players.join_device(0)
		local_players.join_device(1)
		team_hud.call("set_team_ultras", actors)
		await process_frame
		badges = team_hud.get("_team_ultra_badges")
		if not _badge_text(badges["coral"][0]).contains("你") or not _badge_text(badges["coral"][1]).contains("队友") or not _badge_text(badges["teal"][0]).contains("敌方1") or not _badge_text(badges["teal"][1]).contains("敌方2"):
			errors.append("Joining local players must not exchange the fixed team Ultra badge membership order.")
	var king_head = team.get_node("KingHead")
	var rig = coral_first.get_node("PhysicalRig")
	var hand = rig.get_node("LeftHandGrabber")
	king_head.reset_to_drop()
	king_head.mark_landed()
	king_head.global_position = rig.get_hand_position("left") + Vector3(0.0, 0.0, -0.08)
	await physics_frame
	if hand.grab(king_head):
		coral_first.abilities.state.active_species = "cat"
		team.call("_sync_held_head_participants")
		if not team_hud.get_node("%CarrierLabel").text.contains("暂停"):
			errors.append("An active Ultra holder must show legitimacy paused, not half-rate scoring.")
		hand.release()
	else:
		errors.append("Could not establish the real loose-head hand fixture for Ultra scoring-status validation.")
	team_hud.set_practice_mode()
	await process_frame
	if _any_visible_badge(badges["coral"]) or _any_visible_badge(badges["teal"]):
		errors.append("Practice mode must not show team Ultra badges or fake team status.")
	team_hud.set_ability_status(coral_first)
	var energy_value: Label = team_hud.ability_card.find_child("EnergyValueLabel", true, false) as Label
	if energy_value == null or not energy_value.text.contains("100"):
		errors.append("Practice HUD should retain the local actor's personal Ultra energy.")
	team.free()
	await process_frame

func _badge_text(badge: Variant) -> String:
	if badge == null:
		return ""
	var text := ""
	if badge is Dictionary:
		text = str(badge.get("member_name", ""))
		badge = badge.get("control")
		if badge == null or not is_instance_valid(badge):
			return text
	elif not is_instance_valid(badge):
		return ""
	if badge is Label:
		text += (badge as Label).text
	for label in badge.find_children("*", "Label", true, false):
		text += " " + (label as Label).text
	return text

func _badge_species(badge: Variant, field: String) -> String:
	if badge is Dictionary:
		return str(badge.get(field, ""))
	return ""

func _any_visible_badge(badges: Array) -> bool:
	for badge in badges:
		var control: Variant = badge.get("control") if badge is Dictionary else badge
		if control == null or not is_instance_valid(control):
			continue
		if control is CanvasItem and (control as CanvasItem).is_visible_in_tree():
			return true
	return false

func _test_reset_button_input(hud: CanvasLayer, errors: Array[String]) -> void:
	if DisplayServer.get_name().to_lower().contains("headless"):
		print("SKIP HUD reset pointer probe in headless display; graphical quick-reset acceptance covers it.")
		return
	var reset_button: Button = hud.get_node_or_null("%ResetButton")
	if reset_button == null:
		return
	var reset_count := [0]
	hud.reset_requested.connect(func(): reset_count[0] += 1)
	root.gui_disable_input = false
	var previous_mouse_mode := Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var rect := reset_button.get_global_rect()
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = rect.position + rect.size * 0.5
	click.global_position = click.position
	click.pressed = true
	root.push_input(click, true)
	click = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = rect.position + rect.size * 0.5
	click.global_position = click.position
	click.pressed = false
	root.push_input(click, true)
	await process_frame
	if reset_count[0] != 1:
		errors.append("A real left click on the quick reset button should emit reset_requested once.")
	reset_count[0] = 0
	var outside := InputEventMouseButton.new()
	outside.button_index = MOUSE_BUTTON_LEFT
	outside.position = Vector2(640.0, 360.0)
	outside.global_position = outside.position
	outside.pressed = true
	root.push_input(outside, true)
	if reset_count[0] != 0:
		errors.append("A click outside the quick reset button must not trigger reset_requested.")
	var probe := InputProbe.new()
	root.add_child(probe)
	var label_rect: Rect2 = hud.get_node("%ScoreLabel").get_global_rect()
	var probe_event := InputEventMouseButton.new()
	probe_event.button_index = MOUSE_BUTTON_LEFT
	probe_event.position = label_rect.position + label_rect.size * 0.5
	probe_event.global_position = probe_event.position
	probe_event.pressed = true
	root.push_input(probe_event, true)
	await process_frame
	if probe.mouse_presses == 0:
		errors.append("A click on non-reset HUD content should pass through to unhandled input.")
	probe.free()
	Input.mouse_mode = previous_mouse_mode

func _test_rebound_ultra_hint(hud: CanvasLayer, errors: Array[String]) -> void:
	if not OS.get_cmdline_user_args().has("--isolated-settings"):
		print("SKIP HUD keyboard-rebind probe without --isolated-settings.")
		return
	ControlBindings.load_settings()
	ControlBindings.bind("keyboard", "ultra", KEY_U)
	hud.configure_team_display({"coral": "珊瑚队", "teal": "青绿队"}, {"player": "你", "bot_1": "敌方1"})
	await process_frame
	var prompt: String = str(hud.get_node("%PromptLabel").text)
	if prompt.contains("F8") or prompt.contains("Q Ultra"):
		errors.append("F8 keyboard rebinding should not leave a fixed Q Ultra hint in the HUD.")
	ControlBindings.restore("keyboard")
