extends SceneTree

const CharacterScene := preload("res://scenes/Character.tscn")

var failures: Array[String] = []
var max_torso_distance := 0.0
var max_joint_anchor_error := 0.0
var max_limb_endpoint_error := 0.0

func _initialize() -> void:
	var arena := Node3D.new()
	arena.name = "PhysicalRigTestArena"
	root.add_child(arena)
	var ground := StaticBody3D.new()
	ground.name = "Ground"
	var ground_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(100.0, 1.0, 100.0)
	ground_shape.shape = box
	ground.add_child(ground_shape)
	ground.position = Vector3(0.0, -0.5, 0.0)
	arena.add_child(ground)
	var actor := CharacterScene.instantiate()
	actor.name = "Character"
	actor.position = Vector3(0.0, 3.0, 0.0)
	arena.add_child(actor)
	await process_frame
	await physics_frame
	_test_structure(actor)
	await _test_idle_stability(actor)
	await _test_motion_stability(actor)
	_test_interfaces(actor)
	actor.reset_from_out_of_bounds(Vector3(2.0, 3.0, 2.0))
	_test_reset(actor)
	for _frame in range(180):
		await physics_frame
		_check_frame_stability(actor, "ResetMotion")
		_check_joint_geometry(actor, "ResetMotion")
	_test_joint_endpoints(actor)
	print("PHYSICAL RIG MAX ERRORS: torso_distance=%.3fm joint_anchor=%.3fm limb_endpoint=%.3fm" % [max_torso_distance, max_joint_anchor_error, max_limb_endpoint_error])
	actor.queue_free()
	arena.queue_free()
	await process_frame
	if failures.is_empty():
		print("PHYSICAL RIG TESTS PASSED")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)

func _test_structure(actor: Node) -> void:
	var rig := actor.get_node_or_null("PhysicalRig")
	if rig == null:
		failures.append("Structure: Character is missing PhysicalRig.")
		return
	var limbs := rig.get_children().filter(func(child: Node) -> bool: return child is RigidBody3D)
	if limbs.size() != 5 or rig.get_upper_body() == null:
		failures.append("Structure: expected four limb bodies and one upper body, got %d rigid bodies." % limbs.size())
	var joints := rig.get_children().filter(func(child: Node) -> bool: return child is PinJoint3D)
	if joints.size() != 5:
		failures.append("Structure: expected waist plus four limb PinJoint3D nodes, got %d." % joints.size())
	for joint in joints:
		if joint.node_a == NodePath() or joint.node_b == NodePath():
			failures.append("Structure: joint %s has an empty endpoint." % joint.name)
		elif joint.get_node_or_null(joint.node_a) == null or joint.get_node_or_null(joint.node_b) == null:
			failures.append("Structure: joint %s does not resolve both endpoints." % joint.name)

func _test_motion_stability(actor: Node) -> void:
	actor.set_move_direction(Vector3(1.0, 0.0, -0.4))
	actor.global_rotation.y = PI * 0.35
	actor.request_jump()
	for _frame in range(180):
		await physics_frame
		_check_frame_stability(actor, "Motion")

func _test_idle_stability(actor: Node) -> void:
	var rig := actor.get_node_or_null("PhysicalRig")
	if rig == null:
		return
	for _frame in range(600):
		await physics_frame
		_check_frame_stability(actor, "Stability")

func _check_frame_stability(actor: Node, phase: String) -> void:
	var rig := actor.get_node_or_null("PhysicalRig")
	if rig == null:
		return
	if not _vector_is_finite(actor.global_position):
		failures.append("%s: torso reached a non-finite position." % phase)
		return
	for limb in rig.get_children():
		if limb is RigidBody3D:
			if not _vector_is_finite(limb.global_position) or not _vector_is_finite(limb.linear_velocity) or not _vector_is_finite(limb.angular_velocity):
				failures.append("%s: %s reached a non-finite position or velocity." % [phase, limb.name])
				continue
			var distal_y := -0.49 if "Arm" in limb.name else -0.4
			var endpoint: Vector3 = limb.global_transform * Vector3(0.0, distal_y, 0.0)
			var torso_distance: float = endpoint.distance_to(actor.global_position)
			max_torso_distance = maxf(max_torso_distance, torso_distance)
			if torso_distance > 3.0:
				failures.append("%s: %s endpoint drifted %.3fm from the torso." % [phase, limb.name, torso_distance])

func _test_interfaces(actor: Node) -> void:
	var rig := actor.get_node_or_null("PhysicalRig")
	if rig == null:
		return
	for side in ["left", "right"]:
		var hand: RigidBody3D = rig.get_hand_body(side)
		if hand == null or not _vector_is_finite(rig.get_hand_position(side)) or rig.get_hand_position(side).distance_to(hand.global_position) > 1.0:
			failures.append("Interface: %s hand body/position is unavailable." % side)
	rig.set_hand_reaching("left", true)
	rig.set_raised(true)
	if not rig.left_hand_reaching or not rig.raised:
		failures.append("Interface: hand reaching/raised state did not change.")

func _test_reset(actor: Node) -> void:
	var rig := actor.get_node_or_null("PhysicalRig")
	if rig == null:
		return
	if actor.global_position.distance_to(Vector3(2.0, 3.0, 2.0)) > 0.2:
		failures.append("Reset: torso did not reach the requested spawn position.")
	for limb in rig.get_children():
		if limb is RigidBody3D and limb.linear_velocity.length() > 0.1:
			failures.append("Reset: %s retained excessive velocity." % limb.name)

func _vector_is_finite(value: Vector3) -> bool:
	return not (is_nan(value.x) or is_nan(value.y) or is_nan(value.z) or is_inf(value.x) or is_inf(value.y) or is_inf(value.z))

func _test_joint_endpoints(actor: Node) -> void:
	var rig := actor.get_node_or_null("PhysicalRig")
	if rig == null:
		return
	for joint in rig.get_children():
		if joint is PinJoint3D and (joint.get_node_or_null(joint.node_a) == null or joint.get_node_or_null(joint.node_b) == null):
			failures.append("Reset: joint %s lost an endpoint after reset." % joint.name)

func _check_joint_geometry(actor: Node, phase: String) -> void:
	var rig := actor.get_node_or_null("PhysicalRig")
	if rig == null:
		return
	for joint in rig.get_children():
		if not joint is PinJoint3D:
			continue
		var body_a := joint.get_node_or_null(joint.node_a) as PhysicsBody3D
		var body_b := joint.get_node_or_null(joint.node_b) as PhysicsBody3D
		if body_a == null or body_b == null:
			continue
		var anchor_a: Vector3 = body_a.global_transform * PhysicsServer3D.pin_joint_get_local_a(joint.get_rid())
		var anchor_b: Vector3 = body_b.global_transform * PhysicsServer3D.pin_joint_get_local_b(joint.get_rid())
		var error := anchor_a.distance_to(anchor_b)
		max_joint_anchor_error = maxf(max_joint_anchor_error, error)
		max_limb_endpoint_error = maxf(max_limb_endpoint_error, error)
		if error > 0.35:
			failures.append("%s: %s physics anchors separate %.3fm, exceeding 0.35m." % [phase, joint.name, error])
