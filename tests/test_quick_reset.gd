extends SceneTree

const MainScene := preload("res://scenes/Main.tscn")
const HeadSystem := preload("res://scripts/game/head_system.gd")
const CharacterActorScript := preload("res://scripts/characters/character_actor.gd")

var failures: Array[String] = []
var main_nodes_added := [0]
var initial_mouse_mode := Input.mouse_mode

func _initialize() -> void:
	if DisplayServer.get_name().to_lower().contains("headless"):
		push_error("Quick reset integration tests require graphical mode for real GUI clicks; rerun without --headless.")
		quit(1)
		return
	root.size = Vector2i(1280, 720)
	root.content_scale_size = Vector2i(1280, 720)
	root.gui_disable_input = false
	node_added.connect(func(node: Node):
		if node.name == "Main":
			main_nodes_added[0] += 1
	)
	await _test_escape_then_real_button_click_resets_live_scene()
	await _test_f5_reloads_finished_scene_once_without_echo()
	await _test_button_reloads_from_above_result_shade()
	Input.mouse_mode = initial_mouse_mode
	for action in _all_game_actions():
		Input.action_release(action)
	if failures.is_empty():
		print("QUICK RESET TESTS PASSED")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)

func _test_escape_then_real_button_click_resets_live_scene() -> void:
	var main := await _new_current_main()
	var player = main.get_node("Player")
	var rig = player.get_node("PhysicalRig")
	var left = rig.get_node("LeftHandGrabber")
	var block: RigidBody3D = main.get_node("CarryBlockA")
	for _frame in range(45):
		await physics_frame
	block.global_position = rig.get_hand_position("left") + Vector3(0.0, 0.0, -0.15)
	block.linear_velocity = Vector3.ZERO
	if not left.grab(block) or left.held_body != block:
		failures.append("Live reset fixture could not establish an actual held block.")
		return
	var old_player_id := player.get_instance_id()
	var old_main_id := main.get_instance_id()
	var old_grab_joints := _count_grab_joints(rig)
	if old_grab_joints != 1:
		failures.append("Live reset fixture expected one real GrabJoint before requesting reset.")
	left.set_physics_process(false)
	player.set_physics_process(false)
	player.action_state = CharacterActorScript.ActionState.FALLEN
	main.get_node("MatchController").scores["player"] = 5
	var button: Button = main.get_node("HUD").get_node_or_null("%ResetButton")
	if button == null:
		failures.append("Live HUD is missing ResetButton.")
		return
	if button.mouse_filter != Control.MOUSE_FILTER_STOP:
		failures.append("ResetButton must receive mouse clicks after the game releases capture.")
	var clicks := [0]
	button.pressed.connect(func(): clicks[0] += 1)
	_send_key(KEY_ESCAPE, true)
	await process_frame
	if Input.mouse_mode != Input.MOUSE_MODE_VISIBLE or main.get_node("PlayerController").input_active:
		failures.append("Escape did not release the mouse for HUD interaction.")
	_send_key(KEY_ESCAPE, false)
	var click_position := button.get_global_rect().get_center()
	_send_mouse_button(MOUSE_BUTTON_LEFT, click_position, true)
	_send_mouse_button(MOUSE_BUTTON_LEFT, click_position, false)
	if clicks[0] != 1:
		failures.append("Headless real GUI click did not press ResetButton; click count=%d." % clicks[0])
	if is_instance_valid(main) and left.held_body != null:
		failures.append("Quick reset did not synchronously release the old held object.")
	var new_main: Node = await _wait_for_new_scene(main, 60)
	if new_main == null:
		failures.append("Clicking ResetButton did not reload the current Main scene.")
		return
	if main_nodes_added[0] != 2:
		failures.append("ResetButton caused %d Main additions; exactly one reload is expected." % (main_nodes_added[0] - 1))
	if is_instance_valid(main):
		failures.append("ResetButton left the old scene instance alive.")
	_assert_fresh_scene(new_main)
	if is_instance_valid(player) or old_player_id == new_main.get_node("Player").get_instance_id() or old_main_id == new_main.get_instance_id():
		failures.append("Reload reused the old scene or player instance.")
	var new_player = new_main.get_node("Player")
	var new_left = new_player.get_node("PhysicalRig/LeftHandGrabber")
	if new_left.held_body != null or _count_grab_joints(new_player.get_node("PhysicalRig")) != 0:
		failures.append("Reload retained an old held body or grab joint.")
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		failures.append("New PlayerController did not recapture the mouse after reload.")
	for action in _all_game_actions():
		if Input.is_action_pressed(action):
			failures.append("Mapped input %s stayed pressed across the reset." % action)
			break
	var new_block: RigidBody3D = new_main.get_node("CarryBlockA")
	new_block.global_position = new_player.get_node("PhysicalRig").get_hand_position("left") + Vector3(0.0, 0.0, -0.15)
	new_block.linear_velocity = Vector3.ZERO
	if not new_left.grab(new_block) or new_left.held_body != new_block:
		failures.append("Player could not grab again in the reloaded scene.")
	else:
		new_left.release()
	new_main.free()
	await process_frame

func _test_f5_reloads_finished_scene_once_without_echo() -> void:
	var main: Node = await _new_current_main()
	var match_controller = main.get_node("MatchController")
	var reset_count := [0]
	main.get_node("HUD").reset_requested.connect(func(): reset_count[0] += 1)
	match_controller.scores["player"] = 9
	match_controller.finish_match()
	if not main.get_node("HUD/Root/ResultShade").visible:
		failures.append("F5 result-path fixture did not display the result overlay.")
		return
	for action in _all_game_actions():
		Input.action_press(action)
	_send_key(KEY_F5, true, true)
	if reset_count[0] != 0:
		failures.append("F5 echo emitted reset request.")
	await process_frame
	if current_scene != main:
		failures.append("Echoed F5 incorrectly triggered quick reset.")
	_send_key(KEY_F5, true, false)
	if reset_count[0] != 1:
		failures.append("Non-echo F5 did not emit exactly one reset request; count=%d." % reset_count[0])
	_send_key(KEY_F5, true, true)
	_send_key(KEY_F5, true, false)
	var new_main: Node = await _wait_for_new_scene(main, 60)
	if new_main == null:
		failures.append("F5 did not reload the current scene after match finish.")
		return
	if main_nodes_added[0] != 4:
		failures.append("F5/repeated key events caused %d Main additions; exactly one reload is expected." % (main_nodes_added[0] - 2))
	_assert_fresh_scene(new_main)
	for action in _all_game_actions():
		if Input.is_action_pressed(action):
			failures.append("Mapped input %s stayed pressed after the finished-match reset." % action)
			break
	new_main.free()
	await process_frame

func _test_button_reloads_from_above_result_shade() -> void:
	var main: Node = await _new_current_main()
	main.get_node("MatchController").finish_match()
	var button: Button = main.get_node("HUD").get_node_or_null("%ResetButton")
	if not main.get_node("HUD/Root/ResultShade").visible or button == null:
		failures.append("Result overlay fixture or ResetButton is missing.")
		return
	_send_key(KEY_ESCAPE, true)
	await process_frame
	_send_key(KEY_ESCAPE, false)
	var click_position := button.get_global_rect().get_center()
	_send_mouse_button(MOUSE_BUTTON_LEFT, click_position, true)
	_send_mouse_button(MOUSE_BUTTON_LEFT, click_position, false)
	var new_main: Node = await _wait_for_new_scene(main, 60)
	if new_main == null:
		failures.append("ResetButton did not click through the result shade after match finish.")
		return
	_assert_fresh_scene(new_main)
	new_main.free()
	await process_frame

func _new_current_main() -> Node:
	var main := MainScene.instantiate()
	root.add_child(main)
	current_scene = main
	await process_frame
	return main

func _wait_for_new_scene(old_main: Node, max_frames: int) -> Node:
	for _frame in range(max_frames):
		await process_frame
		if current_scene != null and current_scene != old_main:
			for _settle in range(3):
				await physics_frame
			return current_scene
	return null

func _assert_fresh_scene(main: Node) -> void:
	var match_controller = main.get_node("MatchController")
	var player = main.get_node("Player")
	var bot = main.get_node("Bot")
	var head: HeadSystem = main.get_node("KingHead")
	if int(match_controller.scores.get("player", -1)) != 0 or int(match_controller.scores.get("bot_1", -1)) != 0:
		failures.append("Reload did not reset both players' scores to zero.")
	if match_controller.match_time_remaining > 180.0 or match_controller.match_time_remaining < 178.0:
		failures.append("Reload did not restart the match clock near 180 seconds.")
	if player.action_state != CharacterActorScript.ActionState.STANDING or bot.action_state != CharacterActorScript.ActionState.STANDING:
		failures.append("Reload did not restore both actors to STANDING.")
	if not player.can_interact() or not bot.can_interact():
		failures.append("Reload left an actor unable to interact.")
	if match_controller.current_carrier_id != "" or head.state == HeadSystem.State.WORN or head.carrier_id != "":
		failures.append("Reload retained the prior carrier or worn head state.")

func _count_grab_joints(rig: Node) -> int:
	var count := 0
	for child in rig.get_children():
		if child is PinJoint3D and child.name.ends_with("GrabJoint") and not child.is_queued_for_deletion():
			count += 1
	return count

func _all_game_actions() -> Array[String]:
	return ["move_forward", "move_back", "move_left", "move_right", "grab_left", "grab_right", "lift_arms", "jump", "lunge"]

func _send_key(keycode: Key, pressed: bool, echo := false) -> void:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	event.pressed = pressed
	event.echo = echo
	root.push_input(event, true)

func _send_mouse_button(button_index: MouseButton, position: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button_index
	event.pressed = pressed
	event.position = position
	event.global_position = position
	root.push_input(event, true)
