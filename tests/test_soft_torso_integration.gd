extends SceneTree

const CharacterScene := preload("res://scenes/Character.tscn")
const MainScene := preload("res://scenes/Main.tscn")

var failures: Array[String] = []
var largest_anchor_gap := 0.0
var startup_peak := 0.0
var forward_overshoot := 0.0

func _initialize() -> void:
	await _test_moving_turning_and_stop()
	await _test_small_contact_and_reset()
	await _test_worn_head_tracks_crown()
	if failures.is_empty():
		print("SOFT TORSO INTEGRATION TESTS PASSED")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)

func _test_moving_turning_and_stop() -> void:
	var arena := _make_arena()
	var actor := CharacterScene.instantiate() as CharacterActor
	actor.position.y = 2.0
	arena.add_child(actor)
	await process_frame
	for _frame in range(90): await physics_frame
	var rig = actor.get_node("PhysicalRig")
	var upper: RigidBody3D = rig.get_upper_body()
	_check(upper != null, "Character rig exposes an upper rigid body.")
	if upper == null:
		arena.free()
		return
	_check_anchor_joints(actor, rig, "Idle")
	actor.set_facing_yaw(PI * 0.5)
	actor.set_move_direction(Vector3.LEFT)
	for _frame in range(15):
		await physics_frame
		startup_peak = maxf(startup_peak, _lean(actor, upper))
	_check(startup_peak >= deg_to_rad(3.0), "Forward acceleration at 90-degree yaw leans the upper body backward by at least 3 degrees (%.2f)." % rad_to_deg(startup_peak))
	var minimum_lean := 0.0
	for frame in range(240):
		if frame == 100:
			actor.set_facing_yaw(PI * 0.72)
		await physics_frame
		_check_anchor_joints(actor, rig, "MovingTurn")
		minimum_lean = minf(minimum_lean, _lean(actor, upper))
	_check(actor.velocity.x < -5.0, "Actor remains in forward motion during the torso overshoot window.")
	forward_overshoot = minimum_lean
	_check(forward_overshoot <= -deg_to_rad(1.0), "Upper body passes forward through upright while still walking (%.2f degrees)." % rad_to_deg(forward_overshoot))
	for _frame in range(240): await physics_frame
	_check(absf(_lean(actor, upper)) <= deg_to_rad(5.0), "Moving torso returns within 5 degrees while walking after 8 seconds.")
	actor.set_move_direction(Vector3.ZERO)
	var stop_peak := 0.0
	for _frame in range(180):
		await physics_frame
		stop_peak = maxf(stop_peak, absf(_lean(actor, upper)))
	_check(absf(_lean(actor, upper)) <= deg_to_rad(5.0), "Stopped torso settles within 5 degrees after 3 seconds.")
	_check(actor.global_position.is_finite() and upper.linear_velocity.is_finite() and upper.angular_velocity.is_finite(), "Ten seconds of moving and turning keep physical state finite.")
	print("SOFT TORSO INTEGRATION anchors_max=%.3fm startup=%.2fdeg moving_overshoot=%.2fdeg stop_peak=%.2fdeg" % [largest_anchor_gap, rad_to_deg(startup_peak), rad_to_deg(forward_overshoot), rad_to_deg(stop_peak)])
	actor.queue_free()
	arena.queue_free()
	await process_frame

func _test_small_contact_and_reset() -> void:
	var arena := _make_arena()
	var actor := CharacterScene.instantiate() as CharacterActor
	actor.position.y = 2.0
	arena.add_child(actor)
	await process_frame
	for _frame in range(90): await physics_frame
	var rig = actor.get_node("PhysicalRig")
	var upper: RigidBody3D = rig.get_upper_body()
	var impact := RigidBody3D.new()
	impact.mass = 1.0
	impact.collision_layer = 1
	impact.collision_mask = 2
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.3
	shape.shape = sphere
	impact.add_child(shape)
	impact.gravity_scale = 0.0
	arena.add_child(impact)
	upper.contact_monitor = true
	upper.max_contacts_reported = 4
	var baseline := _lean(actor, upper)
	impact.global_position = upper.global_position + Vector3(0.0, -0.15, 1.2)
	impact.linear_velocity = Vector3(0.0, 0.0, -4.0)
	var peak := 0.0
	var contacted := false
	for _frame in range(45):
		await physics_frame
		contacted = contacted or upper.get_contact_count() > 0
		peak = maxf(peak, absf(_lean(actor, upper) - baseline))
	_check(contacted, "Lightweight rigid body physically contacts the upper torso.")
	_check(peak >= deg_to_rad(1.0), "Light contact creates at least one degree of measurable torso sway (%.2f)." % rad_to_deg(peak))
	_check(actor.action_state == CharacterActor.ActionState.STANDING, "Light upper torso contact leaves the character standing.")
	for _frame in range(240): await physics_frame
	_check(absf(_lean(actor, upper)) <= deg_to_rad(5.0), "Torso recovers within 4 seconds after light contact.")
	if is_instance_valid(impact): impact.queue_free()
	await physics_frame
	actor.reset_from_out_of_bounds(Vector3(1.0, 2.0, 1.0))
	_check(actor.global_position.distance_to(Vector3(1.0, 2.0, 1.0)) < 0.1, "Reset immediately places the gameplay root at its requested spawn.")
	for _frame in range(60): await physics_frame
	_check(actor.action_state == CharacterActor.ActionState.STANDING and absf(_lean(actor, upper)) <= deg_to_rad(5.0), "Out-of-bounds reset restores an upright standing body.")
	actor.disable_actions()
	var frozen_pose := upper.global_transform
	_check(upper.freeze, "Match end freezes the upper rigid body.")
	for _frame in range(30): await physics_frame
	_check(upper.global_transform.origin.distance_to(frozen_pose.origin) < 0.02 and upper.global_basis.y.distance_to(frozen_pose.basis.y) < 0.02, "Frozen upper body keeps its pose for half a second.")
	actor.queue_free()
	arena.queue_free()
	await process_frame

func _test_worn_head_tracks_crown() -> void:
	var main := MainScene.instantiate()
	root.add_child(main)
	await process_frame
	main.get_node("BotBrain").set_physics_process(false)
	main.get_node("Bot").set_physics_process(false)
	main.get_node("PlayerController").set_physics_process(false)
	for _frame in range(90): await physics_frame
	var actor = main.get_node("Player")
	var head = main.get_node("KingHead")
	main._wear_head(actor)
	_check(head.carrier_id == actor.participant_id, "Controlled Main fixture assigns the worn head to the player.")
	var rig = actor.get_node("PhysicalRig")
	var upper: RigidBody3D = rig.get_upper_body()
	upper.apply_impulse(Vector3(0.0, 0.0, 1.0), Vector3(0.0, 0.4, 0.0))
	var sway_seen := false
	var max_head_error := 0.0
	for _frame in range(90):
		await physics_frame
		var crown_error: float = head.global_position.distance_to(rig.get_crown_position())
		if crown_error > max_head_error:
			max_head_error = crown_error
		sway_seen = sway_seen or absf(_lean(actor, upper)) >= deg_to_rad(1.0)
	_check(sway_seen, "Crown-follow fixture produces visible upper body sway.")
	_check(head.state == 2, "Main fixture keeps the head worn during torso sway.")
	_check(max_head_error <= 0.15, "Worn head follows the moving crown (max error %.3fm)." % max_head_error)
	main.free()
	await process_frame

func _check_anchor_joints(actor: Node3D, rig: Node, phase: String) -> void:
	for joint_name in ["WaistJoint", "LeftArmJoint", "RightArmJoint"]:
		var joint := rig.get_node_or_null(joint_name) as PinJoint3D
		if joint == null:
			failures.append("%s: required physical pin %s is missing." % [phase, joint_name])
			continue
		var body_a := joint.get_node_or_null(joint.node_a) as PhysicsBody3D
		var body_b := joint.get_node_or_null(joint.node_b) as PhysicsBody3D
		if body_a == null or body_b == null:
			failures.append("%s: %s does not resolve both pin bodies." % [phase, joint_name])
			continue
		var local_a: Vector3 = PhysicsServer3D.pin_joint_get_local_a(joint.get_rid())
		var local_b: Vector3 = PhysicsServer3D.pin_joint_get_local_b(joint.get_rid())
		var anchor_a: Vector3 = body_a.global_transform * local_a
		var anchor_b: Vector3 = body_b.global_transform * local_b
		var gap := anchor_a.distance_to(anchor_b)
		largest_anchor_gap = maxf(largest_anchor_gap, gap)
		if gap >= 0.35:
			failures.append("%s: %s actual physics anchors separated %.3fm (limit <0.35m)." % [phase, joint_name, gap])

func _make_arena() -> Node3D:
	var arena := Node3D.new()
	root.add_child(arena)
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var floor_shape := BoxShape3D.new()
	floor_shape.size = Vector3(100.0, 1.0, 100.0)
	shape.shape = floor_shape
	ground.add_child(shape)
	ground.position.y = -0.5
	arena.add_child(ground)
	return arena

func _lean(actor: Node3D, upper: Node3D) -> float:
	var relative := actor.global_basis.inverse() * upper.global_basis
	return atan2(relative.y.z, relative.y.y)

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
