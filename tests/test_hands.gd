extends SceneTree

const CharacterScene := preload("res://scenes/Character.tscn")
const HandGrabberScript := preload("res://scripts/characters/hand_grabber.gd")
const ControllerScript := preload("res://scripts/characters/player_controller.gd")
var failures: Array[String] = []

func _initialize() -> void:
	var arena := Node3D.new()
	root.add_child(arena)
	var ground := StaticBody3D.new()
	var ground_shape := CollisionShape3D.new()
	var ground_box := BoxShape3D.new()
	ground_box.size = Vector3(20, 1, 20)
	ground_shape.shape = ground_box
	ground.add_child(ground_shape)
	ground.position.y = -0.5
	arena.add_child(ground)
	var actor := CharacterScene.instantiate()
	actor.position = Vector3(0, 2, 0)
	arena.add_child(actor)
	actor.set_physics_process(false)
	var pivot := Node3D.new()
	pivot.name = "CameraPivot"
	actor.add_child(pivot)
	var controller := Node.new()
	controller.set_script(ControllerScript)
	controller.actor_path = NodePath("../Character")
	controller.camera_pivot_path = NodePath("../Character/CameraPivot")
	arena.add_child(controller)
	var block := _make_block("Block", Vector3(0, 1.6, -0.9))
	arena.add_child(block)
	await process_frame
	for _frame in range(30):
		await physics_frame
	block.global_position = actor.get_node("PhysicalRig").get_hand_position("left") + Vector3(0, 0, -0.15)
	block.linear_velocity = Vector3.ZERO
	block.sleeping = false
	await physics_frame
	var left = actor.get_node("PhysicalRig/LeftHandGrabber")
	var right = actor.get_node("PhysicalRig/RightHandGrabber")
	if left == null or right == null:
		failures.append("H2: both hand grabber nodes are required.")
	else:
		_test_input_actions()
		await _test_controller_safety(controller, left, right)
		Input.action_press("grab_left")
		for _frame in range(30):
			await physics_frame
		if left.held_body != block or not left.is_holding(block):
			failures.append("H2: left hand did not hold a nearby grabbable body.")
		var before := block.global_position
		Input.action_press("lift_arms")
		for _frame in range(180):
			await physics_frame
		if block.global_position.y < before.y + 0.25:
			failures.append("H2: raised hand did not physically lift the block.")
		Input.action_release("lift_arms")
		Input.action_release("grab_left")
		for _frame in range(10):
			await physics_frame
		if left.held_body != null:
			failures.append("H2: release did not clear held body.")
		# Right mouse button follows the same real input path and must be independent.
		block.global_position = actor.get_node("PhysicalRig").get_hand_position("right") + Vector3(0, 0, -0.15)
		block.linear_velocity = Vector3.ZERO
		Input.action_press("grab_right")
		for _frame in range(30):
			await physics_frame
		if right.held_body != block:
			failures.append("H2.1: right hand did not hold a nearby grabbable body.")
		Input.action_release("grab_right")
		for _frame in range(3):
			await physics_frame
		Input.action_release("grab_left")
		for _frame in range(3):
			await physics_frame
		# The same body can be held by both hands; releasing one preserves the other.
		var hand_center: Vector3 = (actor.get_node("PhysicalRig").get_hand_position("left") + actor.get_node("PhysicalRig").get_hand_position("right")) * 0.5
		actor.get_node("PhysicalRig").reset_pose()
		Input.action_release("grab_left")
		Input.action_release("grab_right")
		for _frame in range(120):
			await physics_frame
		hand_center = actor.global_position + Vector3(0, -0.4, -0.75)
		var shared := _make_block("Shared", hand_center)
		arena.add_child(shared)
		block.global_position = actor.global_position + Vector3(10, 0, 0)
		Input.action_press("grab_left")
		Input.action_press("grab_right")
		for _frame in range(60):
			await physics_frame
			if left.held_body == shared and right.held_body == shared:
				break
		if left.held_body != shared or right.held_body != shared:
			failures.append("H2.3: both hands did not hold the same body.")
		Input.action_release("grab_left")
		for _frame in range(3):
			await physics_frame
		if right.held_body != shared:
			failures.append("H2.3: releasing one hand lost same-body hold in other hand.")
		if not actor in shared.get_collision_exceptions():
			failures.append("H2.5: same-body collision exception was removed while another hand held it.")
		controller._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
		await physics_frame
		if left.held_body != null or right.held_body != null:
			failures.append("H2.10: focus loss did not release both held hands.")
		if actor in shared.get_collision_exceptions():
			failures.append("H2.5: final hand release did not remove actor collision exception.")
		controller.input_active = true
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		Input.action_release("grab_right")
		for _frame in range(3):
			await physics_frame
		shared.queue_free()
		await process_frame
		# A wall blocks the ray; removing it restores the real grab path.
		var wall := _make_wall(actor.get_node("PhysicalRig").get_hand_position("left") + Vector3(0, 0, -0.35))
		arena.add_child(wall)
		block.global_position = actor.get_node("PhysicalRig").get_hand_position("left") + Vector3(0, 0, -0.7)
		Input.action_press("grab_left")
		for _frame in range(8):
			await physics_frame
		if left.held_body != null:
			failures.append("H2.4: wall blocked body was grabbed.")
		Input.action_release("grab_left")
		wall.queue_free()
		await process_frame
		block.global_position = actor.get_node("PhysicalRig").get_hand_position("left") + Vector3(0, 0, -0.15)
		Input.action_press("grab_left")
		for _frame in range(12):
			await physics_frame
		if left.held_body != block:
			failures.append("H2.4: body became ungrabbable after wall removal.")
		Input.action_release("grab_left")
		for _frame in range(3):
			await physics_frame
		if right.held_body != null:
			failures.append("H2.1: right hand release did not clear held body.")
		var block2 := _make_block("Block2", actor.get_node("PhysicalRig").get_hand_position("left") + Vector3(0, 0, -0.15))
		arena.add_child(block2)
		# Both hands can hold separate bodies at once.
		block.global_position = actor.get_node("PhysicalRig").get_hand_position("right") + Vector3(0, 0, -0.15)
		block2.global_position = actor.get_node("PhysicalRig").get_hand_position("left") + Vector3(0, 0, -0.15)
		block.collision_layer = 0
		Input.action_press("grab_left")
		for _frame in range(10):
			await physics_frame
		block.collision_layer = 1
		Input.action_press("grab_right")
		for _frame in range(10):
			await physics_frame
		if left.held_body != block2 or right.held_body != block:
			failures.append("H2.4: both hands did not hold separate bodies simultaneously.")
		Input.action_release("grab_left")
		for _frame in range(3):
			await physics_frame
		if right.held_body != block:
			failures.append("H2.5: releasing one hand lost the other hand's hold.")
		Input.action_release("grab_right")
		for _frame in range(3):
			await physics_frame
		# Deleting a held body must release its stale reference and joint.
		block2.global_position = actor.get_node("PhysicalRig").get_hand_position("left") + Vector3(0, 0, -0.15)
		Input.action_press("grab_left")
		for _frame in range(10):
			await physics_frame
		if left.held_body != block2:
			failures.append("H2.6: delete fixture was not held before deletion.")
		block2.queue_free()
		for _frame in range(5):
			await physics_frame
		if left.held_body != null:
			failures.append("H2.6: deleting a held body left a stale hand reference.")
		# Distance and line of sight are checked before choosing a candidate.
		block.global_position = actor.get_node("PhysicalRig").get_hand_position("left") + Vector3(10, 0, 0)
		Input.action_release("grab_left")
		await physics_frame
		Input.action_press("grab_left")
		for _frame in range(5):
			await physics_frame
		if left.held_body != null:
			failures.append("H2.7: distant body was grabbed.")
		Input.action_release("grab_left")
		for _frame in range(3):
			await physics_frame
		# A held body remains simulated and finite during every one of 600 steps.
		block.global_position = actor.get_node("PhysicalRig").get_hand_position("left") + Vector3(0, 0, -0.15)
		Input.action_press("grab_left")
		for _frame in range(12):
			await physics_frame
		if left.held_body != block:
			failures.append("H2.8: finite-state fixture was not held before 600-frame run.")
		for _frame in range(600):
			await physics_frame
			if left.held_body != block or not block.global_position.is_finite() or not block.linear_velocity.is_finite():
				failures.append("H2.8: held fixture lost hold or developed non-finite physics state.")
		Input.action_release("grab_left")
		for _frame in range(3):
			await physics_frame
		# Repeated normal release must not permanently block a hand.
		for cycle in range(30):
			block.global_position = actor.get_node("PhysicalRig").get_hand_position("left") + Vector3(0, 0, -0.15)
			block.linear_velocity = Vector3.ZERO
			Input.action_press("grab_left")
			for _frame in range(10):
				await physics_frame
			if left.held_body != block:
				failures.append("H2.2: left hand failed repeated grab cycle %d." % cycle)
			Input.action_release("grab_left")
			for _frame in range(3):
				await physics_frame
		if _grab_joint_count(actor) != 0:
			failures.append("H2.9: 30 grab/release cycles left active grab joints.")
		# A stretch break is latched until release, then a new press may grab.
		left.max_stretch = 0.5
		block.global_position = actor.get_node("PhysicalRig").get_hand_position("left") + Vector3(0, 0, -0.15)
		Input.action_press("grab_left")
		for _frame in range(15):
			await physics_frame
		block.global_position += Vector3(10, 0, 0)
		await physics_frame
		block.global_position = actor.get_node("PhysicalRig").get_hand_position("left") + Vector3(0, 0, -0.15)
		for _frame in range(5):
			await physics_frame
		if left.held_body != null:
			failures.append("H2.3: stretched hand re-grabbed while button remained held.")
		Input.action_release("grab_left")
		left.max_stretch = 2.0
		for _frame in range(10):
			await physics_frame
		block.global_position = actor.get_node("PhysicalRig").get_hand_position("left") + Vector3(0, 0, -0.15)
		block.linear_velocity = Vector3.ZERO
		block.sleeping = false
		await physics_frame
		Input.action_press("grab_left")
		for _frame in range(10):
			await physics_frame
		if left.held_body != block:
			failures.append("H2.3: hand did not re-grab after stretch latch was released.")
		Input.action_release("grab_left")
		for _frame in range(3):
			await physics_frame
	actor.queue_free()
	arena.queue_free()
	await process_frame
	if failures.is_empty():
		print("HANDS TESTS PASSED")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)

func _make_block(node_name: String, at: Vector3) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.name = node_name
	body.mass = 1.0
	body.add_to_group("grabbable")
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3.ONE * 0.5
	shape.shape = box
	body.add_child(shape)
	body.position = at
	return body

func _make_wall(at: Vector3) -> StaticBody3D:
	var wall := StaticBody3D.new()
	wall.name = "GrabWall"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.0, 2.0, 0.2)
	shape.shape = box
	wall.add_child(shape)
	wall.position = at
	return wall

func _grab_joint_count(actor: Node) -> int:
	var count := 0
	for child in actor.get_node("PhysicalRig").get_children():
		if child is PinJoint3D and (child.name.ends_with("GrabJoint")):
			count += 1
	return count

func _test_input_actions() -> void:
	for action in ["grab_left", "grab_right", "lift_arms"]:
		if not InputMap.has_action(action):
			failures.append("H2: missing input action %s." % action)
		if InputMap.has_action("lunge") and InputMap.action_get_events("lunge").is_empty():
			failures.append("H2: lunge action has no C binding.")
	var lunge_events := InputMap.action_get_events("lunge")
	var has_c := false
	var has_shift := false
	for event in lunge_events:
		if event is InputEventKey and (event.physical_keycode == KEY_SHIFT or event.keycode == KEY_SHIFT):
			has_shift = true
		if event is InputEventKey and (event.physical_keycode == KEY_C or event.keycode == KEY_C):
			has_c = true
	if not has_c:
		failures.append("H2: lunge must have a C key binding.")
	if has_shift:
		failures.append("H2: lunge must not bind Shift.")
	var left_events := InputMap.action_get_events("grab_left")
	var right_events := InputMap.action_get_events("grab_right")
	if left_events.is_empty() or not (left_events[0] is InputEventMouseButton) or left_events[0].button_index != MOUSE_BUTTON_LEFT:
		failures.append("H2: grab_left must be bound to mouse button 1.")
	if right_events.is_empty() or not (right_events[0] is InputEventMouseButton) or right_events[0].button_index != MOUSE_BUTTON_RIGHT:
		failures.append("H2: grab_right must be bound to mouse button 2.")

func _test_controller_safety(controller: Node, left: Node, right: Node) -> void:
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	Input.parse_input_event(escape)
	controller._unhandled_input(escape)
	if controller.input_active or Input.is_action_pressed("grab_left") or Input.is_action_pressed("grab_right"):
		failures.append("H2: Esc/focus deactivation did not clear input state.")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	Input.parse_input_event(click)
	controller._unhandled_input(click)
	await physics_frame
	if left.held_body != null or right.held_body != null or Input.is_action_pressed("grab_left") or Input.is_action_pressed("grab_right"):
		failures.append("H2: first capture click grabbed or left a grab action pressed.")
	if not controller.input_active:
		failures.append("H2: first click did not restore input capture.")
	Input.action_release("grab_left")
	controller.input_active = true
	await physics_frame



