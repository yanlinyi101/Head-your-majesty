extends SceneTree

const MainScene := preload("res://scenes/Main.tscn")
const AnimalHeadScene := preload("res://scenes/AnimalHead.tscn")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var main := MainScene.instantiate()
	root.add_child(main)
	await process_frame
	main.set_physics_process(false)
	main.get_node("BotBrain").set_physics_process(false)
	main.get_node("Bot").set_physics_process(false)
	var player := main.get_node("Player") as CharacterActor
	player.reset_from_out_of_bounds(Vector3(-1.5, 2.5, 3.0))
	var rig := player.get_node("PhysicalRig")
	rig.reset_pose()
	var source := player.get_node("CatVisual").find_child("Cat_Head", true, false) as MeshInstance3D
	var left_head := _make_head(main, source, rig.get_hand_position("left"))
	var right_head := _make_head(main, source, rig.get_hand_position("right"))
	var left := rig.get_node("LeftHandGrabber")
	var right := rig.get_node("RightHandGrabber")
	left.release()
	right.release()
	if not left.grab(left_head) or not right.grab(right_head):
		_fail("Both physical hands could not grab separate animal heads")
		return
	left_head.global_position = rig.get_hand_position("left")
	var crown: Vector3 = rig.get_crown_position()
	if left_head.global_position.distance_to(crown) <= 0.6:
		_fail("Low held head fixture was too close to crown")
		return
	right_head.global_position = crown
	Input.action_press("grab_left")
	Input.action_press("grab_right")
	main.call("_physics_process", 0.0)
	# Physics queries can still return the consumed head before the end of the frame.
	var bot_rig: PhysicalRig = main.get_node("Bot/PhysicalRig")
	var other_hand: HandGrabber = bot_rig.get_node("RightHandGrabber")
	right_head.global_position = bot_rig.get_hand_position("right")
	right_head.force_update_transform()
	if other_hand._is_valid_candidate(right_head):
		_fail("Another hand could target the consumed head before its deferred deletion")
		return
	await process_frame
	if player.get_node("Loadout").get_part("head") != "cat" or is_instance_valid(right_head):
		_fail("Right hand head at crown was ignored because left hand held a lower head")
		return
	if left.held_body != left_head or left.get("_joint") == null:
		_fail("Equipping the right head released the unrelated left hand head")
		return
	if right.held_body != null or right.get("_joint") != null:
		_fail("Equipped right hand head retained a grab joint")
		return
	for _frame in 5:
		await physics_frame
		if left.held_body != left_head:
			_fail("Wearing the right-hand head interrupted the left-hand grip")
			return
		if right.held_body != null:
			_fail("A freed animal head remained in the right hand after deferred cleanup")
			return
	Input.action_release("grab_left")
	Input.action_release("grab_right")
	left.release()
	await physics_frame
	await process_frame
	left_head.global_position = rig.get_hand_position("right")
	if not right.grab(left_head):
		_fail("The right hand could not grab again after wearing a head and releasing the button")
		return
	right.release()
	if main.get_node("MatchController").current_carrier_id != "":
		_fail("Dual animal head equip incorrectly granted king scoring")
		return
	print("DUAL ANIMAL HEAD TESTS PASSED")
	quit(0)

func _make_head(main: Node, source: MeshInstance3D, position: Vector3) -> RigidBody3D:
	var head := AnimalHeadScene.instantiate() as RigidBody3D
	main.add_child(head)
	head.set_visual(source)
	head.global_position = position
	return head

func _fail(message: String) -> void:
	push_error(message)
	quit(1)
