extends RefCounted

const MainScene := preload("res://scenes/Main.tscn")
const HeadSystem := preload("res://scripts/game/head_system.gd")

func run(tree: SceneTree) -> Array[String]:
	var failures: Array[String] = []
	await _test_actor_recovery_without_head(tree, failures, "Player", Vector3(-3, 2, -3))
	await _test_actor_recovery_without_head(tree, failures, "Bot", Vector3(3, 2, -3))
	await _test_actor_recovery_with_head(tree, failures, "Player", Vector3(-3, 2, -3))
	await _test_actor_recovery_with_head(tree, failures, "Bot", Vector3(3, 2, -3))
	await _test_dropping_head_recovery(tree, failures)
	await _test_held_block_recovery(tree, failures)
	return failures

func _test_held_block_recovery(tree: SceneTree, failures: Array[String]) -> void:
	var main := MainScene.instantiate()
	tree.root.add_child(main)
	await tree.process_frame
	var player = main.get_node("Player")
	var bot = main.get_node("Bot")
	main.get_node("BotBrain").set_physics_process(false)
	var controller = main.get_node("PlayerController")
	controller.input_active = true
	var cube: RigidBody3D = main.get_node("CarryBlockA")
	var rig = player.get_node("PhysicalRig")
	for _frame in range(30):
		await tree.physics_frame
	cube.global_position = rig.get_hand_position("left") + Vector3(0, 0, -0.15)
	cube.linear_velocity = Vector3.ZERO
	Input.action_press("grab_left")
	for _frame in range(30):
		await tree.physics_frame
	var hand = rig.get_node("LeftHandGrabber")
	if hand.held_body != cube:
		failures.append("Recovery: held block was not grabbed before player recovery.")
	var player_spawn: Vector3 = main.spawn_positions.get(player, Vector3.ZERO)
	player.global_position.y = -5.0
	for _frame in range(4):
		await tree.physics_frame
	if hand.held_body != null:
		failures.append("Recovery: out-of-bounds reset left a held hand reference.")
	if _active_grab_joints(rig) != 0:
		failures.append("Recovery: out-of-bounds reset left an active grab joint.")
	if cube.global_position.distance_to(player_spawn) < 0.5:
		failures.append("Recovery: held cube was dragged back to the player spawn.")
	for _frame in range(180):
		await tree.physics_frame
		if not player.global_position.is_finite() or not cube.global_position.is_finite() or not cube.linear_velocity.is_finite():
			failures.append("Recovery: post-reset hand fixture developed non-finite physics state.")
			break
	Input.action_release("grab_left")
	Input.action_release("grab_right")
	Input.action_release("lift_arms")
	main.free()
	await tree.process_frame

func _active_grab_joints(rig: Node) -> int:
	var count := 0
	for child in rig.get_children():
		if child is PinJoint3D and child.name.ends_with("GrabJoint") and not child.is_queued_for_deletion():
			count += 1
	return count

func _test_actor_recovery_without_head(tree: SceneTree, failures: Array[String], actor_name: String, spawn: Vector3) -> void:
	var main := MainScene.instantiate()
	tree.root.add_child(main)
	await tree.process_frame
	var actor = main.get_node(actor_name)
	spawn = main.spawn_positions.get(actor, spawn)
	actor.set_physics_process(false)
	if actor_name == "Bot":
		main.get_node("BotBrain").set_physics_process(false)
	actor.global_position = Vector3(0, -5, 0)
	actor.velocity = Vector3(4, -20, 3)
	actor.set_move_direction(Vector3.RIGHT)
	await tree.physics_frame
	await tree.physics_frame
	if actor.global_position.distance_to(spawn) > 0.2:
		failures.append("Recovery: headless %s was not restored to its spawn position." % actor_name)
	if actor.velocity != Vector3.ZERO:
		failures.append("Recovery: headless %s velocity was not cleared." % actor_name)
	if actor.desired_direction != Vector3.ZERO:
		failures.append("Recovery: headless %s movement was not cleared." % actor_name)
	main.free()
	await tree.process_frame

func _test_actor_recovery_with_head(tree: SceneTree, failures: Array[String], actor_name: String, spawn: Vector3) -> void:
	var main := MainScene.instantiate()
	tree.root.add_child(main)
	await tree.process_frame
	var player = main.get_node(actor_name)
	spawn = main.spawn_positions.get(player, spawn)
	var head: HeadSystem = main.get_node("KingHead")
	var match_controller = main.get_node("MatchController")
	player.set_physics_process(false)
	main.call("_wear_head", player)
	match_controller.advance_match_time(1.0)
	var score_before_recovery := int(match_controller.scores.get(player.participant_id, 0))
	player.global_position = Vector3(0, -5, 0)
	player.velocity = Vector3(2, -10, 0)
	await tree.physics_frame
	await tree.physics_frame
	if player.global_position.distance_to(spawn) > 0.2:
		failures.append("Recovery: carrying %s was not restored to its spawn position." % actor_name)
	if player.is_carrier or head.state == HeadSystem.State.WORN or head.carrier_id != "":
		failures.append("Recovery: carrying Player/head state was not released.")
	if match_controller.current_carrier_id != "":
		failures.append("Recovery: MatchController carrier was not cleared.")
	match_controller.advance_match_time(1.0)
	if int(match_controller.scores.get(player.participant_id, 0)) != score_before_recovery:
		failures.append("Recovery: score continued after %s recovery." % actor_name)
	if head.state != HeadSystem.State.DROPPING or head.global_position.y < -4.0 or absf(head.global_position.x - head.drop_origin.x) > 0.01 or absf(head.global_position.z - head.drop_origin.z) > 0.01:
		failures.append("Recovery: carried head was not reset to the center drop position.")
	main.free()
	await tree.process_frame

func _test_dropping_head_recovery(tree: SceneTree, failures: Array[String]) -> void:
	var head := HeadSystem.new()
	tree.root.add_child(head)
	await tree.process_frame
	head.drop_origin = Vector3(0, 6, 0)
	head.position = Vector3(0, -5, 0)
	await tree.physics_frame
	await tree.physics_frame
	if head.state != HeadSystem.State.DROPPING or head.global_position.y < -4.0 or absf(head.global_position.x - head.drop_origin.x) > 0.01 or absf(head.global_position.z - head.drop_origin.z) > 0.01:
		failures.append("Recovery: DROPPING head was not restored after leaving bounds.")
	head.free()
	await tree.process_frame
