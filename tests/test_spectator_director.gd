extends SceneTree

const Director := preload("res://scripts/game/spectator_director.gd")
const TeamScene := preload("res://scenes/TeamMain.tscn")

var failures: Array[String] = []

func _initialize() -> void:
	var director := Director.new()
	director.name = "SpectatorDirectorTest"
	root.add_child(director)

	if director.trigger_event("first_crown") != true:
		failures.append("A controllable first-crown trigger should start a spectator reaction.")
	if director.current_reaction() != "first_crown":
		failures.append("The first-crown trigger should expose its active reaction kind.")
	if director.trigger_event("drop") != true:
		failures.append("A drop should interrupt a lower-priority contest reaction.")
	if director.current_reaction() != "drop":
		failures.append("The drop reaction should replace first-crown immediately.")
	if director.trigger_event("first_crown") != false:
		failures.append("A non-terminal reaction should respect the global cooldown.")
	if director.trigger_event("finish", {"is_tie": true}) != true:
		failures.append("Finish should override cooldown and take priority.")
	if director.current_reaction() != "finish_tie":
		failures.append("A tied finish should use the tied-finish reaction.")
	if director.trigger_event("finish", {"is_tie": false}) != false:
		failures.append("Finish should only fire once per match.")

	director.free()
	await _test_team_scene_integration()
	await preload("res://tests/audio_teardown.gd").drain(self)
	if failures.is_empty():
		print("SPECTATOR DIRECTOR TESTS PASSED")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)

func _test_team_scene_integration() -> void:
	var team_scene := TeamScene.instantiate()
	root.add_child(team_scene)
	team_scene.set_process(false)
	team_scene.set_physics_process(false)
	team_scene.get_node("MatchController").set_process(false)
	team_scene.get_node("KingHead").set_physics_process(false)
	for actor in team_scene.actors:
		actor.set_process(false)
		actor.set_physics_process(false)
	for brain in get_nodes_in_group("bot_brains"):
		brain.set_process(false)
		brain.set_physics_process(false)
	await process_frame
	await process_frame
	var scene_director = team_scene.get_node_or_null("SpectatorDirector")
	if scene_director == null:
		failures.append("TeamMain should include SpectatorDirector.")
	else:
		if scene_director._pivots.size() != 2:
			failures.append("TeamMain should bind exactly two imported spectator puppets.")
		else:
			team_scene.get_node("KingHead").reset_to_drop()
			var anchor_positions: Array[Vector3] = []
			for pivot in scene_director._pivots:
				anchor_positions.append(pivot.global_position)
			scene_director.trigger_event("drop")
			for _frame in range(30):
				await physics_frame
			for _frame in range(30):
				await physics_frame
			for index in scene_director._pivots.size():
				if scene_director._pivots[index].global_position.distance_to(anchor_positions[index]) > 0.001:
					failures.append("Spectator foot pivot %d drifted during a reaction." % index)
			var head = team_scene.get_node("KingHead")
			var match_controller = team_scene.get_node("MatchController")
			var player = team_scene.get_node("Player")
			head.attach_to_carrier("player", player)
			await physics_frame
			await process_frame
			if scene_director.last_event_kind() != "first_crown":
				failures.append("A real worn signal should produce the first-crown reaction.")
			head.detach_from_carrier(Vector3.ZERO)
			await process_frame
			if scene_director.last_event_kind() != "drop":
				failures.append("A real carrier detach should produce the drop reaction.")
			var contest_holders: Array[String] = ["player", "ally_1"]
			match_controller.set_held_participants(contest_holders)
			await process_frame
			if not scene_director._contest_active:
				failures.append("Two real participants holding a loose head should enter contest posture.")
			await process_frame
			match_controller.team_scores["coral"] = 1
			match_controller.team_score_changed.emit("coral", 1)
			await process_frame
			match_controller.team_scores["teal"] = 2
			match_controller.team_score_changed.emit("teal", 2)
			await process_frame
			if scene_director.last_event_kind() != "reversal":
				failures.append("A real strict-leader change should produce one reversal reaction.")
			for _frame in range(12):
				await physics_frame
			var highest_jump := 0.0
			for index in scene_director._pivots.size():
				highest_jump = maxf(highest_jump, scene_director._pivots[index].global_position.y - anchor_positions[index].y)
			if highest_jump <= 0.01:
				failures.append("A reversal should visibly lift at least one spectator.")
			for _frame in range(80):
				await physics_frame
			for index in scene_director._pivots.size():
				if scene_director._pivots[index].global_position.distance_to(anchor_positions[index]) > 0.001:
					failures.append("A finished reaction should return both spectator foot pivots to rest.")
			match_controller.team_scores["teal"] = 1
			match_controller.finish_match("time")
			await physics_frame
			await process_frame
			if scene_director.last_event_kind() != "finish_tie" or scene_director.trigger_event("finish"):
				failures.append("A real tied finish should take terminal priority and fire only once.")
	team_scene.free()
	await process_frame
