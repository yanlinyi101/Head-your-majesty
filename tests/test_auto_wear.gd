extends SceneTree

const MainScene := preload("res://scenes/Main.tscn")
const HeadSystem := preload("res://scripts/game/head_system.gd")

var failures: Array[String] = []

func _initialize() -> void:
	var main := MainScene.instantiate()
	root.add_child(main)
	await process_frame
	var head: HeadSystem = main.get_node("KingHead")
	var player = main.get_node("Player")
	var match_controller = main.get_node("MatchController")
	var bot_brain = main.get_node("BotBrain")
	bot_brain.set_physics_process(false)
	main.get_node("Bot").set_physics_process(false)
	head.mark_landed()
	# Put the player on the arena and let the head settle before real input.
	player.reset_from_out_of_bounds(Vector3(0, 2.5, 3))
	for _frame in range(30):
		await physics_frame
	# The centre scaffold has a solid overhead frame. Lift in the open upper-floor lane.
	player.reset_from_out_of_bounds(Vector3(-7, 2.5, 4))
	player.get_node("PhysicalRig").reset_pose()
	await physics_frame
	# Place the loose head in front of the torso, reachable by both extending hands.
	head.global_position = player.global_position + Vector3(0, -0.4, -0.75)
	await physics_frame
	var left = player.get_node("PhysicalRig/LeftHandGrabber")
	var right = player.get_node("PhysicalRig/RightHandGrabber")
	Input.action_press("grab_left")
	Input.action_press("grab_right")
	var start_position: Vector3 = player.global_position
	for _frame in range(30):
		await physics_frame
	Input.action_press("move_forward")
	for _frame in range(30):
		await physics_frame
	Input.action_release("move_forward")
	if player.global_position.distance_to(start_position) < 0.3:
		failures.append("Auto wear: normal player physics did not move while holding the head.")
	if not left.is_holding(head):
		failures.append("Auto wear: real left mouse input did not grab the head.")
	for _frame in range(12):
		await physics_frame
	if not right.is_holding(head):
		failures.append("Auto wear: real right mouse input did not share the head.")
	if not head.is_grabbed():
		failures.append("Auto wear: shared hand joints were not registered.")
	main.get_node("Bot").global_position = head.global_position
	if head.can_pick_up(main.get_node("Bot")):
		failures.append("Auto wear: BOT remained eligible while player held the head.")
	main.get_node("Bot").reset_from_out_of_bounds(main.spawn_positions[main.get_node("Bot")])
	var score_before := int(match_controller.scores.get("player", 0))
	for _frame in range(600):
		await physics_frame
		if not left.is_holding(head) or not right.is_holding(head) or head.state != HeadSystem.State.LOOSE:
			failures.append("Auto wear: held head reset or changed state during 600 frames.")
			break
		if not head.global_position.is_finite() or not head.linear_velocity.is_finite():
			failures.append("Auto wear: held head position or velocity became non-finite.")
			break
	if int(match_controller.scores.get("player", 0)) != score_before:
		failures.append("Auto wear: hand-held head incorrectly scored.")

	# Lift through the real rig using R; Main performs the crown check.
	var lift_start_y: float = head.global_position.y
	var max_lift: float = 0.0
	var worn_frame := -1
	Input.action_press("lift_arms")
	for frame in range(600):
		await physics_frame
		if head.state == HeadSystem.State.WORN:
			worn_frame = frame
			if left.held_body != null or right.held_body != null:
				failures.append("Auto wear: a worn head retained a hand reference.")
			var joints := player.get_node("PhysicalRig").get_children().filter(func(node: Node) -> bool: return node.name.ends_with("GrabJoint") and not node.is_queued_for_deletion())
			if not joints.is_empty():
				failures.append("Auto wear: a worn head retained an active GrabJoint.")
			break
		max_lift = maxf(max_lift, head.global_position.y - lift_start_y)
	if worn_frame < 0:
		failures.append("Auto wear: R lift did not wear the head within 600 frames.")
	if max_lift < 0.25:
		failures.append("Auto wear: physical R lift rose only %.3fm." % max_lift)
	print("AUTO WEAR LIFT height=%.3f frames=%d" % [max_lift, worn_frame])
	Input.action_release("lift_arms")
	Input.action_release("grab_left")
	Input.action_release("grab_right")
	await physics_frame
	if head.state != HeadSystem.State.WORN or not player.is_carrier:
		failures.append("Auto wear: real grab + R lift did not wear the head.")
	if left.held_body != null or right.held_body != null:
		failures.append("Auto wear: left hand retained the head after wearing.")
	var worn_start: Vector3 = player.global_position
	Input.action_press("move_forward")
	for _frame in range(30):
		await physics_frame
	Input.action_release("move_forward")
	if player.global_position.distance_to(worn_start) < 0.3:
		failures.append("Auto wear: player could not move after wearing the head.")

	# A head merely flying through the crown area is never wearable.
	head.detach_from_carrier(Vector3.ZERO)
	head.gravity_scale = 0.0
	head.global_position = main.call("_crown_position", player)
	await physics_frame
	if not main.call("_head_is_at_player_crown") or head.state == HeadSystem.State.WORN:
		failures.append("Auto wear: unheld head crown gate fixture was invalid or wore the head.")
	if head.state == HeadSystem.State.WORN:
		failures.append("Auto wear: an unheld head flew through the crown and was worn.")

	# WORN heads are no longer valid grab targets.
	head.attach_to_carrier("player", player)
	if head.can_be_grabbed() or head.is_grabbed():
		failures.append("Auto wear: WORN head remained grabbable.")

	main.free()
	await process_frame
	if failures.is_empty():
		print("AUTO WEAR TESTS PASSED")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)
