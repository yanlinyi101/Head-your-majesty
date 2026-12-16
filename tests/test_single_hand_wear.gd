extends SceneTree

const MainScene := preload("res://scenes/Main.tscn")
const HeadSystem := preload("res://scripts/game/head_system.gd")

var failures: Array[String] = []

func _initialize() -> void:
	await _run_side("left")
	await _run_side("right")
	if failures.is_empty():
		print("SINGLE HAND WEAR TESTS PASSED")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)

func _run_side(side: String) -> void:
	var main := MainScene.instantiate()
	root.add_child(main)
	await process_frame
	var player = main.get_node("Player")
	var bot = main.get_node("Bot")
	main.get_node("BotBrain").process_mode = Node.PROCESS_MODE_DISABLED
	bot.process_mode = Node.PROCESS_MODE_DISABLED
	player.reset_from_out_of_bounds(Vector3(-1.5, 2.5, 3.0))
	await physics_frame
	var rig = player.get_node("PhysicalRig")
	rig.reset_pose()
	var head: HeadSystem = main.get_node("KingHead")
	head.mark_landed()
	head.global_position = player.global_position + Vector3(0, -0.4, -0.75)
	head.linear_velocity = Vector3.ZERO
	head.angular_velocity = Vector3.ZERO
	await physics_frame
	var action := "grab_left" if side == "left" else "grab_right"
	var hand = player.get_node("PhysicalRig/%sHandGrabber" % side.capitalize())
	Input.action_press(action)
	for _frame in range(30):
		await physics_frame
	if not hand.is_holding(head):
		_fail(side, "did not grab after 30 frames", main, head, rig)
	else:
		var grab_anchor: Vector3 = hand._get_grab_anchor(head)
		var shell := (head.get_node("CollisionShape3D") as CollisionShape3D).shape as SphereShape3D
		if absf(grab_anchor.distance_to(head.global_position) - shell.radius) > 0.01:
			_fail(side, "grab joint anchor missed the surface of the head", main, head, rig)
		Input.action_press("lift_arms")
		var worn := false
		for _frame in range(600):
			await physics_frame
			if head.state == HeadSystem.State.WORN:
				worn = true
				break
		if not worn:
			_fail(side, "did not wear within 600 lift frames", main, head, rig)
	Input.action_release("lift_arms")
	Input.action_release(action)
	main.free()
	await process_frame

func _fail(side: String, reason: String, main: Node, head: HeadSystem, rig: Node) -> void:
	var controller = main.get_node("PlayerController")
	failures.append("Single %s: %s head-player=%s hand=%s raised=%s input_active=%s" % [side, reason, head.global_position - main.get_node("Player").global_position, rig.get_hand_position(side), rig.raised, controller.input_active])
