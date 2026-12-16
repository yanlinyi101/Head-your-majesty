extends SceneTree

const MainScene: PackedScene = preload("res://scenes/Main.tscn")
const TeamScene: PackedScene = preload("res://scenes/TeamMain.tscn")
const HeadSystemScript = preload("res://scripts/game/head_system.gd")
const CharacterActorScript = preload("res://scripts/characters/character_actor.gd")

var failures: Array[String] = []

func _initialize() -> void:
	await _check_head_recovery_near_props()
	await _check_bot_reaches_heads_around_props()
	await _check_team_keyboard_opening_claim()
	if failures.is_empty():
		print("EXTERNAL PLAYTEST ARENA TESTS PASSED")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)

func _new_main() -> Node:
	var main := MainScene.instantiate()
	root.add_child(main)
	main.get_node("PlayerController").set_physics_process(false)
	await process_frame
	for _frame in range(60):
		await physics_frame
	return main

func _place_head(main: Node, position: Vector3) -> HeadSystem:
	var head: HeadSystem = main.get_node("KingHead")
	head.reset_to_drop()
	head.mark_landed()
	head.global_position = position
	PhysicsServer3D.body_set_state(head.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, head.global_transform)
	head.linear_velocity = Vector3.ZERO
	head.angular_velocity = Vector3.ZERO
	head.sleeping = false
	return head

func _check_head_recovery_near_props() -> void:
	var main := await _new_main()
	main.get_node("BotBrain").set_physics_process(false)
	main.get_node("Bot").set_carrier_enabled(false)
	var crown := main.get_node("KingHead") as HeadSystem
	var returns: Array[Vector3] = []
	crown.reset_to_center.connect(func(): returns.append(crown.global_position))
	var positions := [
		Vector3(10.5, 2.2, -13.0),
		Vector3(10.5, 2.2, -11.5),
		Vector3(-8.5, 2.2, -6.5),
		Vector3(8.25, 2.2, 7.2),
		Vector3(8.05, 0.95, 25.7),
		Vector3(3.0, -9.0, 44.0),
	]
	for position: Vector3 in positions:
		var head := _place_head(main, position)
		returns.clear()
		# Crossing the lip should reset immediately. On the platform a free
		# crown may roll but must eventually return from the original location.
		for _frame in range(600 if position.y > 0.0 else 80):
			await physics_frame
			if not returns.is_empty() and head.can_be_grabbed():
				break
		var distance := Vector2(head.position.x, head.position.z).distance_to(Vector2(head.drop_origin.x, head.drop_origin.z))
		print("CROWN_RETURN from=%s resets=%d central_offset=%.3f grabbable=%s" % [position, returns.size(), distance, head.can_be_grabbed()])
		if returns.size() != 1 or not returns[0].is_equal_approx(head.drop_origin) or distance > 2.0 or not head.can_be_grabbed():
			failures.append("Expected exactly one return to a loose central crown from %s." % position)
	main.free()
	await process_frame

func _check_bot_reaches_heads_around_props() -> void:
	var upper_start := Vector3(0.0, 2.5, 3.0)
	var routes := [
		[upper_start, Vector3(10.0, 2.2, 5.0)],
		[upper_start, Vector3(-8.5, 2.2, -6.5)],
		[upper_start, Vector3(6.5, 2.2, 7.2)],
		[Vector3(-4.5, 1.4, 28.0), Vector3(-5.0, 2.2, 11.0)],
		[Vector3(14.0, 1.4, 30.0), Vector3(9.0, 2.2, 11.0)],
		[Vector3(-11.0, 1.4, 27.0), Vector3(-10.5, 2.2, 11.0)],
	]
	for route in routes:
		var position: Vector3 = route[1]
		var main := await _new_main()
		var bot: CharacterActorScript = main.get_node("Bot")
		bot.set_carrier_enabled(false)
		bot.reset_from_out_of_bounds(route[0])
		var head := _place_head(main, position)
		var reset_count := [0]
		head.reset_to_center.connect(func() -> void: reset_count[0] += 1)
		var picked := false
		var pick_frame := -1
		for _frame in range(360):
			await physics_frame
			if not picked and (head.state == HeadSystemScript.State.WORN or bot.is_carrier):
				picked = true
				pick_frame = _frame + 1
		print("BOT_HEAD_ROUTE position=%s picked=%s pick_seconds=%.3f resets=%d bot=%s head=%s" % [position, picked, pick_frame / 60.0, reset_count[0], bot.global_position, head.global_position])
		if not picked or reset_count[0] > 0:
			failures.append("BOT should pick the original loose head within 6s near prop at %s; picked=%s resets=%d bot=%s head=%s" % [position, picked, reset_count[0], bot.global_position, head.global_position])
		main.free()
		await process_frame

func _check_team_keyboard_opening_claim() -> void:
	change_scene_to_file("res://scenes/TeamMain.tscn")
	await scene_changed
	var main: Node = current_scene
	var player: CharacterActorScript = main.player
	var controller = main.get_node("PlayerController")
	var head: HeadSystemScript = main.king_head
	var left = player.get_node("PhysicalRig/LeftHandGrabber")
	var right = player.get_node("PhysicalRig/RightHandGrabber")
	var first_wearer := [""]
	var first_wear_frame := [-1]
	var grip_frame := [-1]
	var start_frame := Engine.get_physics_frames()
	head.worn.connect(func(carrier_id):
		if first_wearer[0] == "":
			first_wearer[0] = carrier_id
			first_wear_frame[0] = Engine.get_physics_frames())
	for _frame in range(5):
		await physics_frame
	controller.reactivate_input()
	Input.action_press("move_forward")
	Input.action_press("grab_right")
	Input.action_press("grab_left")
	for frame in range(240):
		await physics_frame
		var delta_to_head: Vector3 = head.position - player.position
		if head.state != HeadSystemScript.State.WORN and not left.is_holding(head) and not right.is_holding(head):
			if Vector2(delta_to_head.x, delta_to_head.z).length() > 0.65:
				controller._yaw = atan2(-delta_to_head.x, -delta_to_head.z)
				Input.action_press("move_forward")
			else:
				Input.action_release("move_forward")
		if left.is_holding(head) or right.is_holding(head):
			if grip_frame[0] < 0:
				grip_frame[0] = Engine.get_physics_frames()
			Input.action_release("move_forward")
			Input.action_press("lift_arms")
		if player.is_carrier:
			break
	Input.action_release("move_forward")
	Input.action_release("grab_left")
	Input.action_release("grab_right")
	Input.action_release("lift_arms")
	var first_seconds: float = (first_wear_frame[0] - start_frame) / 60.0 if first_wear_frame[0] >= 0 else -1.0
	var grip_seconds: float = (grip_frame[0] - start_frame) / 60.0 if grip_frame[0] >= 0 else -1.0
	print("TEAM_KEYBOARD_OPENING first_wearer=%s grip_seconds=%.3f first_wear_seconds=%.3f player_wore=%s player_pos=%s head_pos=%s" % [first_wearer[0], grip_seconds, first_seconds, player.is_carrier and head.state == HeadSystemScript.State.WORN, player.position, head.position])
	if first_wearer[0] != player.participant_id or first_seconds <= 0.0 or grip_frame[0] < 0 or not player.is_carrier or head.state != HeadSystemScript.State.WORN:
		failures.append("Team keyboard opening should give the player a real first-crown opportunity; first_wearer=%s at %.3fs." % [first_wearer[0], first_seconds])
	main.free()
	await process_frame
