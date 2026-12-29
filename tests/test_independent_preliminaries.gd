extends SceneTree

var failures: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	change_scene_to_file("res://scenes/TeamMain.tscn")
	await scene_changed
	if not await _switch(KEY_F2, "photo"):
		return
	await _check_knockoff()
	_check_local_result("photo")
	if not await _switch(KEY_F5, "photo"):
		return
	if not await _switch(KEY_F3, "delivery"):
		return
	await _check_knockoff()
	_check_local_result("delivery")
	if not await _switch(KEY_F3, "crown"):
		return
	if not await _switch(KEY_F4, "bowling"):
		return
	if not await _switch(KEY_F2, "photo"):
		return
	if not await _switch(KEY_F2, "crown"):
		return
	if not current_scene.king_head.visible:
		failures.append("The crown did not return in the normal team match")
	current_scene.queue_free()
	await preload("res://tests/audio_teardown.gd").drain(self)
	for failure in failures:
		push_error(failure)
	if failures.is_empty():
		print("INDEPENDENT PRELIMINARIES PASSED: F2/F3/F4, replay, physical knockoffs, local scoreboard and clean crown start")
	quit(0 if failures.is_empty() else 1)

func _switch(key: Key, mode: String) -> bool:
	var previous := current_scene.get_instance_id()
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = true
	root.push_input(event, true)
	for frame in 40:
		await process_frame
		if current_scene != null and current_scene.get_instance_id() != previous:
			var rules: MatchController = current_scene.match_controller
			if rules.match_mode == mode and rules.team_scores == {"coral": 0, "teal": 0}:
				return true
			break
	push_error("Key %s did not start a fresh %s round" % [OS.get_keycode_string(key), mode])
	quit(1)
	return false

func _check_knockoff() -> void:
	var game := current_scene
	for brain in get_nodes_in_group("bot_brains"):
		brain.set_physics_process(false)
	var attacker: CharacterActor = game.player
	var target: CharacterActor = game.bot
	var loadout: CharacterLoadout = target.get_node("Loadout")
	loadout.set_part("head", "frog")
	target.reset_from_out_of_bounds(Vector3(0, 1.27, 27))
	target.set_move_direction(Vector3.ZERO)
	attacker.reset_from_out_of_bounds(Vector3(-6, 1.27, 27))
	game.get_node("PlayerController").set_physics_process(false)
	for frame in 20:
		await physics_frame
	attacker.reset_from_out_of_bounds(target.global_position + Vector3.BACK * 1.95)
	attacker.set_facing_yaw(0.0)
	for frame in 4:
		await physics_frame
	var before := get_nodes_in_group("animal_heads")
	attacker.request_lunge()
	for frame in 24:
		await physics_frame
	var loose := get_nodes_in_group("animal_heads").filter(func(head): return head not in before and head.species == "frog")
	if loadout.get_part("head") != "" or loose.size() != 1:
		failures.append("A direct enemy dive failed to dislodge one wearable frog head in %s" % game.match_controller.match_mode)

func _check_local_result(mode: String) -> void:
	var game := current_scene
	var rules: MatchController = game.match_controller
	if game.king_head.visible or game.king_head.can_be_grabbed():
		failures.append("The crown is accessible during " + mode)
	rules.award_objective_points("coral", 94)
	rules.award_objective_points("teal", 1)
	rules.set_carrier("bot_1")
	rules.advance_match_time(60.0)
	if rules._finished or not rules._part_pick_at_sixty or rules.team_scores.teal != 1:
		failures.append("Crown rules interfered with " + mode)
	rules.advance_match_time(rules.match_time_remaining)
	rules.award_objective_points("teal", 100)
	var result := rules.finish_match()
	if result.finish_reason != "time" or result.winners != ["coral"] or result.team_scores != {"coral": 94, "teal": 1} or result.has("final_start_points"):
		failures.append("Incorrect standalone result for " + mode)
