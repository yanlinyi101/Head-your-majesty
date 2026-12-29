extends SceneTree

const TeamScene: PackedScene = preload("res://scenes/TeamMain.tscn")

var failures: Array[String] = []
var _initial_mouse_mode := Input.mouse_mode
var _freeze_reloaded_scene := false

func _initialize() -> void:
	if DisplayServer.get_name().to_lower().contains("headless"):
		push_error("Assembly reset integration tests require a graphical Godot display; rerun without --headless.")
		quit(1)
		return
	root.size = Vector2i(1280, 720)
	root.content_scale_size = Vector2i(1280, 720)
	node_added.connect(_on_node_added)
	await _test_f6_open_close()
	await _test_f5_resets_from_paused_assembly()
	Input.mouse_mode = _initial_mouse_mode
	await preload("res://tests/audio_teardown.gd").drain(self)
	if failures.is_empty():
		print("ASSEMBLY RESET TESTS PASSED")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)

func _test_f6_open_close() -> void:
	var main: Node3D = await _new_team_scene()
	var panel = main.get_node("AssemblyPanel")
	_send_key(KEY_F6, true)
	await process_frame
	_send_key(KEY_F6, false)
	if not panel.visible or not paused:
		failures.append("F6 should open the assembly panel and pause the team match.")
	_send_key(KEY_F6, true)
	await process_frame
	_send_key(KEY_F6, false)
	if panel.visible or paused or not main.get_node("PlayerController").input_active:
		failures.append("F6 should close the assembly panel, resume the match, and restore player input.")
	main.free()
	await process_frame

func _test_f5_resets_from_paused_assembly() -> void:
	var main: Node3D = await _new_team_scene()
	_send_key(KEY_F6, true)
	await process_frame
	_send_key(KEY_F6, false)
	if not paused or not main.get_node("AssemblyPanel").visible:
		failures.append("Reset fixture could not open the paused assembly panel.")
		paused = false
		main.free()
		await process_frame
		return
	main.get_node("MatchController").scores["player"] = 9
	main.get_node("AssemblyPanel")._set_all_parts("eagle")
	if main.get_node("AnimalHeadSpawner").count_animal_heads() != 1:
		failures.append("The reset fixture should start with a worn eagle head.")
	var old_main := main
	_freeze_reloaded_scene = true
	_send_key(KEY_F5, true)
	await process_frame
	_send_key(KEY_F5, false)
	var fresh_main: Node3D
	for _frame in range(120):
		await process_frame
		if current_scene != old_main and current_scene != null:
			fresh_main = current_scene
			break
	if fresh_main == null:
		failures.append("F5 should reload the paused TeamMain scene from the assembly panel.")
		paused = false
		main.free()
		await process_frame
		return
	if paused or fresh_main.get_node("AssemblyPanel").visible:
		failures.append("F5 should return to an unpaused scene with assembly closed.")
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		failures.append("F5 reload should recapture the mouse in the new PlayerController.")
	var controller = fresh_main.get_node("MatchController")
	if int(controller.scores.get("player", -1)) != 0 or controller.match_time_remaining > 180.0 or controller.match_time_remaining < 178.0:
		failures.append("F5 should reset team match scores and the clock.")
	if fresh_main.get_node("AnimalHeadSpawner").count_animal_heads() != 0:
		failures.append("F5 should clear the previous round's animal heads.")
	for actor in fresh_main.actors:
		var expected_parts := {"head": "", "fore_left": "", "fore_right": "", "hind_left": "", "hind_right": ""}
		if actor.get_node("Loadout").get_parts() != expected_parts or not is_zero_approx(actor.abilities.state.energy):
			failures.append("F5 should restore headless wood puppets and zero Ultra energy.")
			break
		if int(controller.scores.get(actor.participant_id, -1)) != 0:
			failures.append("F5 should reset every participant's individual score.")
			break
	fresh_main.free()
	await process_frame

func _on_node_added(node: Node) -> void:
	if _freeze_reloaded_scene and node.name == "TeamMain":
		_freeze_reloaded_scene = false
		node.process_mode = Node.PROCESS_MODE_DISABLED

func _new_team_scene() -> Node3D:
	var main: Node3D = TeamScene.instantiate()
	root.add_child(main)
	current_scene = main
	await process_frame
	await physics_frame
	return main

func _send_key(keycode: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	event.pressed = pressed
	root.push_input(event, true)
