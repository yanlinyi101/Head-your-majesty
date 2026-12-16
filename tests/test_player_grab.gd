extends SceneTree

const CharacterScene := preload("res://scenes/Character.tscn")

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var world := Node3D.new()
	world.name = "PlayerGrabWorld"
	root.add_child(world)
	var floor := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(30.0, 1.0, 30.0)
	floor_shape.shape = floor_box
	floor.add_child(floor_shape)
	floor.position.y = -0.5
	world.add_child(floor)

	var source := CharacterScene.instantiate() as CharacterActor
	source.name = "Source"
	source.position = Vector3(0.0, 2.0, 0.0)
	world.add_child(source)
	var target := CharacterScene.instantiate() as CharacterActor
	target.name = "Target"
	target.is_bot = true
	target.position = Vector3(-0.8, 2.0, -0.7)
	world.add_child(target)
	await process_frame
	for _frame in range(90):
		await physics_frame

	var source_rig := source.get_node("PhysicalRig") as PhysicalRig
	var target_rig := target.get_node("PhysicalRig") as PhysicalRig
	var left := source_rig.get_node("LeftHandGrabber") as HandGrabber
	var right := source_rig.get_node("RightHandGrabber") as HandGrabber
	var target_upper := target_rig.get_upper_body()
	if target_upper == null or target_upper.collision_layer != 2 or target_upper.collision_mask != 3:
		failures.append("PGR-1: target upper body must remain a layer-2/mask-3 grab surface.")
	if left._is_valid_candidate(source_rig.get_upper_body()):
		failures.append("PGR-1: a hand accepted its own UpperBody as a target.")
	if left._is_valid_candidate(target_rig.get_hand_body("left")):
		failures.append("PGR-1: a target limb was accepted instead of only UpperBody.")

	Input.action_release("grab_left")
	Input.action_release("grab_right")
	Input.action_press("grab_left")
	for _frame in range(30):
		await physics_frame
	if left.held_body != target_upper:
		failures.append("PGR-2 RED: left input did not grab another player's UpperBody.")
	else:
		var start_target := target.global_position
		var max_pin_error := 0.0
		source.set_move_direction(Vector3.RIGHT)
		for _frame in range(90):
			await physics_frame
		if left.held_body != target_upper or left.get("_joint") == null:
			failures.append("PGR-3: player hold did not remain an active PinJoint during drag.")
		else:
			var joint := left.get("_joint") as PinJoint3D
			var hand_body := source_rig.get_hand_body("left")
			var anchor_a: Vector3 = hand_body.global_transform * PhysicsServer3D.pin_joint_get_local_a(joint.get_rid())
			var anchor_b: Vector3 = target_upper.global_transform * PhysicsServer3D.pin_joint_get_local_b(joint.get_rid())
			max_pin_error = maxf(max_pin_error, anchor_a.distance_to(anchor_b))
			if anchor_a.distance_to(anchor_b) > 0.35:
				failures.append("PGR-3: player grab pin error exceeded 0.35m during drag.")
		print("PGR_DRAG start=", start_target, "finish=", target.global_position, "source=", source.global_position, "hand=", source_rig.get_hand_position("left"), "upper=", target_upper.global_position, "distance=", target.global_position.distance_to(start_target), "max_pin_error=", max_pin_error, "held=", left.held_body == target_upper)
		if target.global_position.distance_to(start_target) < 0.15:
			failures.append("PGR-3: dragging the hand did not move the target CharacterBody root.")
		if target.abilities.get("_external_motion_lock") <= 0.0:
			failures.append("PGR-4: target pull did not mark external motion.")
		var wall := StaticBody3D.new()
		wall.name = "DragWall"
		var wall_shape := CollisionShape3D.new()
		var wall_box := BoxShape3D.new()
		wall_box.size = Vector3(0.2, 2.0, 2.0)
		wall_shape.shape = wall_box
		wall.add_child(wall_shape)
		wall.position = Vector3(target.global_position.x + 1.5, 1.0, target.global_position.z)
		world.add_child(wall)
		for _frame in range(60):
			await physics_frame
		if target.global_position.x > wall.global_position.x - 0.5:
			failures.append("PGR-4: dragged target root crossed a blocking wall.")
		Input.action_release("grab_left")
		for _frame in range(5):
			await physics_frame
		if left.held_body != null:
			failures.append("PGR-5: releasing the source input did not release the player hold.")

	# Two real hand holds block a normal lunge without consuming its request.
	Input.action_release("grab_left")
	target.reset_from_out_of_bounds(Vector3(-0.4, 1.0, -0.45))
	source.reset_from_out_of_bounds(Vector3(0.0, 1.0, 0.0))
	Input.action_release("grab_left")
	Input.action_release("grab_right")
	for _frame in range(3):
		await physics_frame
	Input.action_press("grab_left")
	Input.action_press("grab_right")
	for _frame in range(10):
		await physics_frame
	var right_block := RigidBody3D.new()
	right_block.name = "RightHandBlock"
	right_block.add_to_group("grabbable")
	var right_shape := CollisionShape3D.new()
	var right_box := BoxShape3D.new()
	right_box.size = Vector3(0.3, 0.3, 0.3)
	right_shape.shape = right_box
	right_block.add_child(right_shape)
	world.add_child(right_block)
	right_block.global_position = source_rig.get_hand_position("right")
	await physics_frame
	if left.held_body != target_upper and not left.grab(target_upper):
		failures.append("PGR-6: left hand could not establish a real player hold.")
	if right.held_body != right_block and not right.grab(right_block):
		failures.append("PGR-6: two hands could not establish real occupied holds.")
	else:
		source.request_lunge()
		await physics_frame
		if source.action_state != CharacterActor.ActionState.STANDING or source.is_lunging():
			failures.append("PGR-7 RED: two occupied hands did not block a normal lunge.")
		Input.action_release("grab_left")
		left.release()
		await physics_frame
		source.request_lunge()
		await physics_frame
		if source.action_state != CharacterActor.ActionState.DIVING:
			failures.append("PGR-8: releasing one hand did not restore lunge eligibility.")

	# Lifecycle: a real incoming hold is released by target reset, target despawn,
	# and source despawn without leaving a foreign collision exception.
	Input.action_release("grab_left")
	Input.action_release("grab_right")
	left.release()
	right.release()
	if not await _prepare_player_hold(source, target, left):
		failures.append("PGR-9: could not establish the real incoming hold before target reset.")
	target.reset_from_out_of_bounds(Vector3(-0.4, 1.0, -0.45))
	for _frame in range(2):
		await physics_frame
	if left.held_body != null or left.get("_joint") != null:
		failures.append("PGR-9: target reset left an incoming player hold or joint behind.")
	if not await _prepare_player_hold(source, target, left):
		failures.append("PGR-10: could not re-establish a real hold before target despawn.")
	target.queue_free()
	for _frame in range(3):
		await physics_frame
	if left.held_body != null or left.get("_joint") != null:
		failures.append("PGR-10: target despawn left an incoming player hold or joint behind.")

	var target_two := CharacterScene.instantiate() as CharacterActor
	target_two.name = "TargetTwo"
	target_two.is_bot = true
	target_two.position = Vector3(-0.4, 1.0, -0.45)
	world.add_child(target_two)
	await process_frame
	if not await _prepare_player_hold(source, target_two, left):
		failures.append("PGR-11: could not establish a real hold before source despawn.")
	var target_two_upper: RigidBody3D = target_two.get_node("PhysicalRig").get_upper_body()
	source.queue_free()
	for _frame in range(3):
		await physics_frame
	if _has_foreign_character_exception(target_two_upper, target_two):
		failures.append("PGR-11: source despawn left a foreign collision exception on the target.")
	target_two.queue_free()
	Input.action_release("grab_left")
	Input.action_release("grab_right")
	world.queue_free()
	await process_frame
	if failures.is_empty():
		print("PASS test_player_grab")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)

func _prepare_player_hold(source: CharacterActor, target: CharacterActor, left: HandGrabber) -> bool:
	source.reset_from_out_of_bounds(Vector3(0.0, 1.0, 0.0))
	target.reset_from_out_of_bounds(Vector3(-0.4, 1.0, -0.45))
	Input.action_release("grab_left")
	for _frame in range(3):
		await physics_frame
	Input.action_press("grab_left")
	for _frame in range(24):
		await physics_frame
	return left.held_body == target.get_node("PhysicalRig").get_upper_body()

func _has_foreign_character_exception(body: CollisionObject3D, owner: CharacterActor) -> bool:
	if body == null or not is_instance_valid(body):
		return false
	for exception in body.get_collision_exceptions():
		if exception is CharacterActor and exception != owner:
			return true
	return false
