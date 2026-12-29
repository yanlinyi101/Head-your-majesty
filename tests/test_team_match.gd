extends SceneTree

const TeamScene: PackedScene = preload("res://scenes/TeamMain.tscn")
const MainScene: PackedScene = preload("res://scenes/Main.tscn")
const AnimalHeadScene: PackedScene = preload("res://scenes/AnimalHead.tscn")
const HeadSystem = preload("res://scripts/game/head_system.gd")

var failures: Array[String] = []

func _initialize() -> void:
	await _test_team_match_setup()
	await _test_real_hand_contact_and_multihand_deduplication()
	await _test_real_talon_hold_scores_and_deduplicates()
	await _test_legacy_mode_ignores_hand_contact()
	await _test_allied_lunge_protection_and_enemy_knockoff()
	await _test_natural_round_finish()
	await preload("res://tests/audio_teardown.gd").drain(self)
	if failures.is_empty():
		print("TEAM MATCH TESTS PASSED")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)

func _test_team_match_setup() -> void:
	var main: Node3D = await _new_team_scene()
	var match_controller = main.get_node("MatchController")
	var actors: Array = main.get("actors")
	if not main.team_mode or actors.size() != 4:
		failures.append("Team mode should start with one player and three BOT actors.")
	var expected_teams := {"player": "coral", "ally_1": "coral", "bot_1": "teal", "bot_2": "teal"}
	for participant_id in expected_teams:
		if not match_controller.participant_teams.has(participant_id) or match_controller.participant_teams[participant_id] != expected_teams[participant_id]:
			failures.append("Participant %s should be registered on team %s." % [participant_id, expected_teams[participant_id]])
	if get_nodes_in_group("bot_brains").size() != 3:
		failures.append("Team mode should run a BOT brain for all three BOT actors.")
	var assembly: Node = main.get_node_or_null("AssemblyPanel")
	if assembly == null or assembly.visible:
		failures.append("Team match should include the closed assembly panel.")
	if actors.size() == 4 and main.get_node("HUD").has_method("set_team_scores"):
		var hud = main.get_node("HUD")
		hud.set_team_scores(match_controller.team_scores)
		hud.set_carrier("ally_1")
		hud.set_scoring_status("稳定抓持后获得合法性")
		if not hud.get_node("%ScoreLabel").text.contains("珊瑚队") or not hud.get_node("%OpponentLabel").text.contains("青绿队") or not hud.get_node("%CarrierLabel").text.contains("队友"):
			failures.append("Team HUD should show both team totals and the teammate carrier name.")
		if not hud.get_node("%CarrierLabel").text.contains("抓稳后计分"):
			failures.append("Team HUD should show a short, human-readable loose-head scoring status.")
		hud.show_result({"winners": ["coral"], "team_scores": {"coral": 1, "teal": 0}, "is_tie": false})
		if not hud.get_node("%ResultLabel").text.contains("珊瑚队"):
			failures.append("Team result HUD should name the winning team.")
	else:
		failures.append("Team HUD should expose a team score update method.")
	main.free()
	await process_frame

func _test_legacy_mode_ignores_hand_contact() -> void:
	var main: Node3D = MainScene.instantiate()
	root.add_child(main)
	await process_frame
	await physics_frame
	main.get_node("BotBrain").set_physics_process(false)
	var player = main.get_node("Player")
	var rig = player.get_node("PhysicalRig")
	var head = main.get_node("KingHead")
	head.reset_to_drop()
	head.mark_landed()
	head.global_position = rig.get_hand_position("left") + Vector3(0.0, 0.0, -0.08)
	await physics_frame
	var left = rig.get_node("LeftHandGrabber")
	if not left.grab(head):
		failures.append("Legacy fixture could not establish an actual loose-head grab.")
	else:
		main._sync_held_head_participants()
		var match_controller = main.get_node("MatchController")
		match_controller.advance_match_time(3.0)
		if int(match_controller.scores.get("player", 0)) != 0:
			failures.append("Legacy 1v1 mode must not award loose-hand contact points.")
		left.release()
	main.free()
	await process_frame

func _test_real_talon_hold_scores_and_deduplicates() -> void:
	var main: Node3D = await _new_team_scene()
	for brain in get_nodes_in_group("bot_brains"):
		brain.set_physics_process(false)
	main.get_node("PlayerController").process_mode = Node.PROCESS_MODE_DISABLED
	var player: CharacterActor = main.get_node("Player")
	var rig = player.get_node("PhysicalRig")
	var loadout = player.get_node("Loadout")
	var head: HeadSystem = main.get_node("KingHead")
	loadout.set_part("hind_left", "eagle")
	player.global_position = Vector3(-1.5, 5.0, 3.0)
	player.velocity = Vector3.ZERO
	rig.reset_pose()
	for _frame in range(3):
		await physics_frame
	var foot: RigidBody3D = rig.get_node("LeftLeg")
	var foot_point: Vector3 = foot.global_transform * Vector3(0.0, -0.4, 0.0)
	_make_loose_near(head, foot_point + Vector3(0.0, -0.25, 0.0))
	if not player.request_head_grab():
		failures.append("Real eagle hind-foot grab did not attach to the loose King head in the team scene.")
	else:
		player.set_physics_process(false)
		main._sync_held_head_participants()
		var controller = main.get_node("MatchController")
		if controller._held_participants != ["player"]:
			failures.append("A foot-only King head carry should register the talon owner as one holder.")
		controller.advance_match_time(0.25)
		controller.advance_match_time(2.0)
		if int(controller.scores.get("player", 0)) != 1 or int(controller.team_scores.get("coral", 0)) != 1:
			failures.append("A stable foot-only loose-head carry should score for the player and team.")
		var hand = rig.get_node("LeftHandGrabber")
		var hand_grabbed: bool = hand.grab(head)
		if not hand_grabbed:
			failures.append("Could not establish an additional real hand while the same actor held by talon.")
		else:
			main._sync_held_head_participants()
			if controller._held_participants != ["player"]:
				failures.append("One actor holding with both hand and talon must remain one scoring holder.")
			var ally: CharacterActor = main.get_node("ally_1")
			var ally_rig = ally.get_node("PhysicalRig")
			var ally_hand_position: Vector3 = ally_rig.get_hand_position("right")
			ally.global_position += head.global_position - ally_hand_position
			ally_rig.reset_pose()
			ally.set_physics_process(false)
			for _frame in range(3):
				await physics_frame
			ally.global_position += head.global_position - ally_rig.get_hand_position("right")
			ally_rig.reset_pose()
			var ally_hand = ally_rig.get_node("RightHandGrabber")
			ally_hand.release()
			var hand_body: RigidBody3D = ally_rig.get_hand_body("right")
			hand_body.global_position = head.global_position + Vector3.UP * 0.49
			PhysicsServer3D.body_set_state(hand_body.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, hand_body.global_transform)
			if not ally_hand.grab(head):
				failures.append("Could not establish an opposing real hand while the King head was talon-held.")
			else:
				main._sync_held_head_participants()
				if controller._held_participants.size() != 2:
					failures.append("A second person's hand on a talon-held head should make holding contested.")
				var score_before_contest := int(controller.scores["player"])
				controller.advance_match_time(4.0)
				if int(controller.scores["player"]) != score_before_contest:
					failures.append("Contested hand plus talon holding should pause team scoring.")
				ally_hand.release()
				main._sync_held_head_participants()
				controller.advance_match_time(0.25)
				controller.advance_match_time(2.0)
				if int(controller.scores["player"]) != score_before_contest + 1:
					failures.append("After a contest ends, talon holding should require a fresh stability gate.")
		hand.release()
		player.abilities.head_abilities.release_carry()
	main.free()
	await process_frame

func _make_loose_near(head: HeadSystem, position: Vector3) -> void:
	if head.state == HeadSystem.State.WORN and is_instance_valid(head.carrier_node):
		head.detach_from_carrier(Vector3.ZERO)
	head.state = HeadSystem.State.LOOSE
	head.remove_from_group("worn")
	head.add_to_group("grabbable")
	head.global_position = position
	PhysicsServer3D.body_set_state(head.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, head.global_transform)
	head.linear_velocity = Vector3.ZERO
	head.angular_velocity = Vector3.ZERO
	head.sleeping = false

func _test_real_hand_contact_and_multihand_deduplication() -> void:
	var main: Node3D = await _new_team_scene()
	for brain in get_nodes_in_group("bot_brains"):
		brain.set_physics_process(false)
	var player = main.get_node("Player")
	var rig = player.get_node("PhysicalRig")
	var head = main.get_node("KingHead")
	head.reset_to_drop()
	head.mark_landed()
	var left = rig.get_node("LeftHandGrabber")
	var right = rig.get_node("RightHandGrabber")
	head.global_position = rig.get_hand_position("left") + Vector3(0.0, 0.0, -0.08)
	await physics_frame
	var grabbed: bool = left.grab(head)
	for _frame in range(4):
		if grabbed:
			break
		await physics_frame
		grabbed = left.grab(head)
	if not grabbed:
		failures.append("Team Main fixture could not establish a real, range-checked hand grab on the loose King head.")
		main.free()
		await process_frame
		return
	main._sync_held_head_participants()
	var match_controller = main.get_node("MatchController")
	match_controller.advance_match_time(0.25)
	match_controller.advance_match_time(2.0)
	if int(match_controller.scores.get("player", 0)) != 1 or int(match_controller.team_scores.get("coral", 0)) != 1:
		failures.append("A real loose-head grab should score for its holder and team after stability and two seconds.")
	player.get_node("Loadout").set_part("head", "cat")
	player.add_rune_energy(100.0)
	var wheel = main.hud.get_node("Root/UltraWheel_player")
	wheel._process(wheel.SPIN)
	if not player.request_ultra() or not player.is_ultra_active():
		failures.append("Team contact fixture could not activate a stored Ultra.")
	else:
		main._sync_held_head_participants()
		match_controller.advance_match_time(2.0)
		if int(match_controller.scores.get("player", 0)) != 1:
			failures.append("A real hand holder should earn no points during an active Ultra.")
		player.abilities.state.end_active_effect()
	var second_hand_grabbed: bool = right.grab(head)
	if second_hand_grabbed:
		main._sync_held_head_participants()
		if int(match_controller.scores.get("player", 0)) != 1:
			failures.append("Two real hands holding for one player must still score as one holder.")
	elif match_controller._held_participants != ["player"]:
		failures.append("A real hand contact should report exactly one player as holder.")
	left.release()
	right.release()
	main._sync_held_head_participants()
	if not match_controller._held_participants.is_empty():
		failures.append("Releasing both hands should clear all loose-head holders.")
	var animal_head: RigidBody3D = AnimalHeadScene.instantiate()
	main.add_child(animal_head)
	animal_head.global_position = rig.get_hand_position("left")
	await physics_frame
	if left.grab(animal_head):
		main._sync_held_head_participants()
		match_controller.advance_match_time(2.0)
		if int(match_controller.scores.get("player", 0)) != 1:
			failures.append("Holding an animal head must not count as holding the King head.")
		left.release()
	else:
		failures.append("Team Main fixture could not grab a real animal-head prop.")
	animal_head.queue_free()
	main.free()
	await process_frame

func _test_allied_lunge_protection_and_enemy_knockoff() -> void:
	var main: Node3D = await _new_team_scene()
	var player = main.get_node("Player")
	var ally = main.get_node("ally_1")
	var enemy = main.get_node("Bot")
	var enemy_brain = main.get_node("AllyBrain")
	player.global_position = Vector3(-2.5, 2.5, -2.0)
	ally.global_position = Vector3(-2.5, 2.5, 2.0)
	enemy.global_position = Vector3(2.5, 2.5, -2.0)
	main.get_node("bot_2").global_position = Vector3(2.5, 2.5, 2.0)
	player.is_carrier = true
	enemy_brain._update_state()
	enemy_brain._escort_carrier()
	if enemy_brain.state != enemy_brain.State.ESCORT_CARRIER or enemy_brain.actor.desired_direction.dot(Vector3.RIGHT) < 0.5:
		failures.append("An ally should escort its wearer by moving toward an enemy, not toward the wearer.")
	player.is_carrier = false
	ally.action_state = CharacterActor.ActionState.STANDING
	ally.global_position = player.global_position
	var player_velocity: Vector3 = player.velocity
	var ally_velocity: Vector3 = ally.velocity
	player.velocity = Vector3(0.0, 0.0, 18.0)
	player._pre_move_velocity = player.velocity
	player._locked_lunge_direction = Vector3.BACK
	player._lunge_time_remaining = 0.2
	player.clear_lunge_contacts()
	main._check_lunge_contacts()
	if ally.velocity != ally_velocity or ally.action_state != CharacterActor.ActionState.STANDING:
		failures.append("Friendly lunge contact must not knock down or push an ally.")
	var head = main.get_node("KingHead")
	enemy.set_carrier_enabled(true)
	head.attach_to_carrier(enemy.participant_id, enemy)
	main.get_node("MatchController").set_carrier(enemy.participant_id)
	player.global_position = enemy.global_position
	player.clear_lunge_contacts()
	main._check_lunge_contacts()
	if head.state != HeadSystem.State.LOOSE or enemy.is_carrier:
		failures.append("A strong enemy lunge should knock the King head loose.")
	player.velocity = player_velocity
	main.free()
	await process_frame

func _test_natural_round_finish() -> void:
	var main: Node3D = await _new_team_scene()
	var match_controller = main.get_node("MatchController")
	var spawner := main.get_node("AnimalHeadSpawner")
	var peak := 0
	for _frame in range(10800):
		await physics_frame
		peak = maxi(peak, spawner.count_animal_heads())
	if peak != 8:
		failures.append("The natural round should fill the field and respect the eight-head cap, observed %d." % peak)
	var result: Dictionary = match_controller._build_result()
	var reached_target: bool = result.highest_score == result.target_score
	if not match_controller._finished:
		failures.append("The team round should finish within 180 seconds.")
	elif reached_target and result.finish_reason != "score_target":
		failures.append("Reaching the legality target must end the round by score.")
	elif not reached_target and (result.finish_reason != "time" or result.time_remaining != 0.0 or result.highest_score > result.target_score):
		failures.append("A below-target round must end on time at zero, with neither team above the target.")
	for actor in main.actors:
		if actor.can_interact():
			failures.append("Every team actor should stop accepting input after the natural finish.")
	for brain in get_nodes_in_group("bot_brains"):
		if brain.process_mode != Node.PROCESS_MODE_DISABLED:
			failures.append("All BOT brains should stop after the natural team finish.")
	print("TEAM NATURAL FINISH reason=%s scores=%s teams=%s winners=%s peak_animal_heads=%d" % [result.finish_reason, match_controller.scores, match_controller.team_scores, result.winners, peak])
	main.free()
	await process_frame

func _new_team_scene() -> Node3D:
	var main: Node3D = TeamScene.instantiate()
	root.add_child(main)
	await process_frame
	await physics_frame
	return main
