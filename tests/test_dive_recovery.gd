extends SceneTree

const MainScene := preload("res://scenes/Main.tscn")

var failures: Array[String] = []

func _initialize() -> void:
	await _test_lunge_and_recovery()
	await _test_fallen_releases_and_blocks_grabs()
	await _test_hit_once_and_carrier_drop()
	await _test_reset_clears_dive_state()
	if failures.is_empty():
		print("DIVE RECOVERY TESTS PASSED")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)

func _test_lunge_and_recovery() -> void:
	var main := MainScene.instantiate()
	root.add_child(main)
	await process_frame
	var actor = main.get_node("Player")
	main.get_node("BotBrain").set_physics_process(false)
	var rig = actor.get_node("PhysicalRig")
	var max_joint_error := 0.0
	for _i in range(90):
		await physics_frame
		max_joint_error = maxf(max_joint_error, _max_joint_anchor_error(rig))
	actor.set_move_direction(Vector3.ZERO)
	var start_position: Vector3 = actor.global_position
	actor.request_lunge()
	await physics_frame
	if str(actor.get("action_state")) != "1":
		failures.append("Dive: Shift did not enter DIVING action state.")
	var launch_direction := Vector3(actor.velocity.x, 0.0, actor.velocity.z).normalized()
	if launch_direction.length() < 0.9:
		failures.append("Dive: launch did not create forward horizontal momentum.")
	var peak_height: float = actor.global_position.y
	for _i in range(10):
		await physics_frame
		peak_height = maxf(peak_height, actor.global_position.y)
		max_joint_error = maxf(max_joint_error, _max_joint_anchor_error(rig))
	if actor.global_basis.y.dot(Vector3.UP) > 0.96:
		failures.append("Dive: gradual pitch did not become visible during the launch.")
	if peak_height < start_position.y + 0.12:
		failures.append("Dive: launched actor did not leave the ground.")
	if Vector2(actor.global_position.x - start_position.x, actor.global_position.z - start_position.z).length() < 0.5:
		failures.append("Dive: torso collision did not translate through the arena.")
	for _i in range(120):
		await physics_frame
		max_joint_error = maxf(max_joint_error, _max_joint_anchor_error(rig))
		if str(actor.get("action_state")) == "2":
			break
	if str(actor.get("action_state")) != "2":
		failures.append("Dive: landing did not enter FALLEN state.")
	if actor.can_interact():
		failures.append("Dive: fallen actor still allows interaction.")
	for _i in range(120):
		if actor.action_state == 3:
			break
		await physics_frame
		max_joint_error = maxf(max_joint_error, _max_joint_anchor_error(rig))
	if str(actor.get("action_state")) != "3":
		failures.append("Dive: stable fallen actor did not enter GETTING_UP.")
	var first_getup_tilt := acos(clampf(actor.global_basis.y.dot(Vector3.UP), -1.0, 1.0))
	for _i in range(15):
		await physics_frame
		max_joint_error = maxf(max_joint_error, _max_joint_anchor_error(rig))
	var later_getup_tilt := acos(clampf(actor.global_basis.y.dot(Vector3.UP), -1.0, 1.0))
	if later_getup_tilt >= first_getup_tilt or later_getup_tilt <= 0.03:
		failures.append("Dive: getting up did not show a gradual torso recovery pose.")
	for _i in range(120):
		await physics_frame
		max_joint_error = maxf(max_joint_error, _max_joint_anchor_error(rig))
		if actor.action_state == 0:
			break
	if str(actor.get("action_state")) != "0":
		failures.append("Dive: actor did not recover to STANDING within three seconds.")
	if actor.global_position.distance_to(main.spawn_positions.get(actor, start_position)) < 0.5:
		failures.append("Dive: recovery appeared to come from an out-of-bounds spawn reset.")
	if max_joint_error > 0.35:
		failures.append("Dive: limb joint anchor separated %.2fm during the full action (limit 0.35m)." % max_joint_error)
	print("DIVE PHYSICS max_joint_anchor_error=%.4fm" % max_joint_error)
	main.free()
	await process_frame

func _test_fallen_releases_and_blocks_grabs() -> void:
	var main := MainScene.instantiate()
	root.add_child(main)
	await process_frame
	var actor = main.get_node("Player")
	main.get_node("BotBrain").set_physics_process(false)
	var rig = actor.get_node("PhysicalRig")
	var block: RigidBody3D = main.get_node("CarryBlockA")
	for _i in range(90):
		await physics_frame
	block.global_position = rig.get_hand_position("left") + Vector3(0, 0, -0.1)
	Input.action_press("grab_left")
	for _i in range(12):
		await physics_frame
	var left = rig.get_node("LeftHandGrabber")
	if left.held_body != block:
		failures.append("Dive: fixture could not establish a real held block.")
	actor.request_lunge()
	for _i in range(120):
		await physics_frame
		if str(actor.get("action_state")) == "2":
			break
	if left.held_body != null:
		failures.append("Dive: entering FALLEN did not release the held object.")
	if left.grab(block):
		failures.append("Dive: direct grab succeeded while fallen.")
	if actor.get("action_state") == 2 and rig.left_hand_reaching:
		failures.append("Dive: fallen actor still presents an active reaching hand.")
	Input.action_release("grab_left")
	main.free()
	await process_frame

func _test_hit_once_and_carrier_drop() -> void:
	var main := MainScene.instantiate()
	root.add_child(main)
	await process_frame
	var attacker = main.get_node("Player")
	var target = main.get_node("Bot")
	main.get_node("BotBrain").set_physics_process(false)
	attacker.global_position = Vector3(-0.5, 2.5, 3.0)
	target.global_position = Vector3(0.5, 2.5, 3.0)
	for _i in range(60):
		await physics_frame
	attacker.set_move_direction(Vector3.ZERO)
	target.set_move_direction(Vector3.ZERO)
	attacker.global_position = Vector3(-0.5, 2.5, 3.0)
	target.global_position = Vector3(0.5, 2.5, 3.0)
	attacker.velocity = Vector3.ZERO
	target.velocity = Vector3.ZERO
	main._wear_head(target)
	if not target.is_carrier:
		failures.append("Dive: could not establish a standing carrier before impact test.")
	attacker.action_state = 1
	attacker._lunge_time_remaining = 0.2
	attacker.velocity = Vector3(12, 0, 0)
	attacker._pre_move_velocity = attacker.velocity
	attacker._locked_lunge_direction = Vector3.RIGHT
	target.action_state = 1
	target._lunge_time_remaining = 0.2
	target._action_time = 0.2
	target.basis = Basis(Vector3.UP, target._yaw) * Basis(Vector3.RIGHT, -0.7)
	target.velocity = Vector3(0, 0, -12)
	target._pre_move_velocity = target.velocity
	var hits := [0]
	target.lunge_hit.connect(func(_source, _victim, _impact): hits[0] += 1)
	if attacker.global_position.distance_to(target.global_position) > 1.2 or not attacker.is_lunging():
		failures.append("Dive: hit fixture did not overlap an active lunge.")
	main._check_lunge_contacts()
	var impact_velocity: Vector3 = target.velocity
	main._check_lunge_contacts()
	if hits[0] != 1:
		failures.append("Dive: one lunge applied %d hits to the same target." % hits[0])
	if target.action_state != 2 or target.is_lunging():
		failures.append("Dive: impact did not interrupt the target's active dive and knock it down.")
	if target.velocity != impact_velocity:
		failures.append("Dive: duplicate contact reapplied knockback momentum.")
	if target.is_carrier or main.get_node("KingHead").state == 2:
		failures.append("Dive: severe hit did not drop the carried head.")
	var score_before := int(main.get_node("MatchController").scores.get(target.participant_id, 0))
	main.get_node("MatchController").advance_match_time(2.0)
	if int(main.get_node("MatchController").scores.get(target.participant_id, 0)) != score_before:
		failures.append("Dive: fallen carrier kept scoring after the knockdown.")
	main.free()
	await process_frame

func _test_reset_clears_dive_state() -> void:
	var main := MainScene.instantiate()
	root.add_child(main)
	await process_frame
	var actor = main.get_node("Player")
	main.get_node("BotBrain").set_physics_process(false)
	actor.action_state = 2
	actor.velocity = Vector3(8, -4, 2)
	actor._lunge_time_remaining = 0.2
	actor.reset_from_out_of_bounds(main.spawn_positions.get(actor, Vector3.ZERO))
	if actor.action_state != 0 or actor.velocity != Vector3.ZERO or actor.is_lunging():
		failures.append("Dive: out-of-bounds reset did not clear the action state and impact velocity.")
	main.free()
	await process_frame

func _max_joint_anchor_error(rig: Node) -> float:
	var largest := 0.0
	for joint in rig.get_children():
		if not joint is PinJoint3D:
			continue
		var body_a := joint.get_node_or_null(joint.node_a) as PhysicsBody3D
		var body_b := joint.get_node_or_null(joint.node_b) as PhysicsBody3D
		if body_a == null or body_b == null:
			continue
		var anchor_a: Vector3 = body_a.global_transform * PhysicsServer3D.pin_joint_get_local_a(joint.get_rid())
		var anchor_b: Vector3 = body_b.global_transform * PhysicsServer3D.pin_joint_get_local_b(joint.get_rid())
		largest = maxf(largest, anchor_a.distance_to(anchor_b))
	return largest
