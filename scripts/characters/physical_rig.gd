class_name PhysicalRig
extends Node3D

const LIMB_NAMES := ["LeftArm", "RightArm", "LeftLeg", "RightLeg"]

@export var limb_mass := 1.2
@export var pose_strength := 220.0
@export var pose_damping := 12.0
@export var max_torque := 220.0
@export var torso_stiffness := 180.0
@export var torso_damping := 6.0
@export var torso_max_torque := 180.0

var left_hand_reaching := false
var right_hand_reaching := false
var raised := false
var gliding := false
var _limbs: Dictionary = {}
var _upper_body: RigidBody3D
var _rest_local_poses: Dictionary = {}
var _gait_time := 0.0
var _reset_freeze_frames := 0
var _frozen_for_match_end := false

func _ready() -> void:
	_build_rig()
	reset_pose()
	_reset_freeze_frames = 0
	if _upper_body != null:
		_upper_body.freeze = false
		_upper_body.sleeping = false
	for limb in _limbs.values():
		limb.freeze = false
		limb.sleeping = false

func _physics_process(delta: float) -> void:
	if _frozen_for_match_end:
		return
	var torso := get_parent() as CharacterBody3D
	if torso == null:
		return
	if _reset_freeze_frames > 0:
		if _upper_body != null:
			_upper_body.freeze = true
			_upper_body.global_transform = torso.global_transform * _upper_body_rest_pose()
			PhysicsServer3D.body_set_state(_upper_body.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, _upper_body.global_transform)
			_upper_body.linear_velocity = Vector3.ZERO
			_upper_body.angular_velocity = Vector3.ZERO
		for limb in _limbs.values():
			limb.freeze = true
			limb.global_transform = torso.global_transform * _rest_local_poses[limb.name.to_snake_case()]
			PhysicsServer3D.body_set_state(limb.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, limb.global_transform)
			limb.linear_velocity = Vector3.ZERO
			limb.angular_velocity = Vector3.ZERO
		_reset_freeze_frames -= 1
		if _reset_freeze_frames == 0:
			if _upper_body != null:
				_upper_body.freeze = false
				_upper_body.sleeping = false
			for limb in _limbs.values():
				limb.freeze = false
				limb.sleeping = false
		return
	_gait_time += delta
	_update_torso(torso, delta)
	var actor := torso as CharacterActor
	var pose_scale := 1.0
	if actor != null:
		if actor.action_state == CharacterActor.ActionState.FALLEN:
			# Keep a light pose constraint while fallen so limb joints do not drift
			# away from the ragdoll torso during the recovery transition.
			pose_scale = 0.22
		elif actor.action_state == CharacterActor.ActionState.DIVING and not actor.is_eagle_air_pose_active():
			pose_scale = 0.35
		elif actor.action_state == CharacterActor.ActionState.GETTING_UP:
			pose_scale = clampf(actor.action_progress(), 0.15, 1.0)
	var saved_strength := pose_strength
	pose_strength *= pose_scale
	for side in ["left", "right"]:
		_apply_pose(_limbs.get("%s_arm" % side), _arm_target(torso, side))
	for side in ["left", "right"]:
		_apply_pose(_limbs.get("%s_leg" % side), _leg_target(torso, side))
	pose_strength = saved_strength

func get_hand_body(side: String) -> RigidBody3D:
	return _limbs.get("%s_arm" % side.to_lower()) as RigidBody3D

func get_upper_body() -> RigidBody3D:
	return _upper_body

func get_crown_position() -> Vector3:
	if _upper_body == null:
		return (get_parent() as Node3D).global_position + Vector3.UP * 1.25
	return _upper_body.global_transform * Vector3(0.0, 0.9, 0.0)

func get_hand_position(side: String) -> Vector3:
	var hand := get_hand_body(side)
	if hand == null:
		return Vector3.ZERO
	var capsule_length := 0.98
	return hand.global_position - hand.global_transform.basis.y.normalized() * (capsule_length * 0.5)


func set_hand_reaching(side: String, reaching: bool) -> void:
	side = side.to_lower()
	if side == "left":
		left_hand_reaching = reaching
	elif side == "right":
		right_hand_reaching = reaching

func set_raised(enabled: bool) -> void:
	raised = enabled

func set_gliding(enabled: bool) -> void:
	gliding = enabled

func release_all_hands() -> void:
	set_raised(false)
	for grabber in get_children():
		if grabber.has_method("release"):
			grabber.release(true)

func freeze_limb_bodies() -> void:
	_frozen_for_match_end = true
	release_all_hands()
	for limb in _limbs.values():
		limb.linear_velocity = Vector3.ZERO
		limb.angular_velocity = Vector3.ZERO
		limb.freeze = true
	if _upper_body != null:
		_upper_body.linear_velocity = Vector3.ZERO
		_upper_body.angular_velocity = Vector3.ZERO
		_upper_body.freeze = true

func reset_pose() -> void:
	_frozen_for_match_end = false
	var torso := get_parent() as CharacterBody3D
	if torso == null:
		return
	for grabber in get_children():
		if grabber.has_method("release"):
			grabber.release(true)
	left_hand_reaching = false
	right_hand_reaching = false
	raised = false
	gliding = false
	_gait_time = 0.0
	if _upper_body != null:
		_upper_body.freeze = true
		_upper_body.global_transform = torso.global_transform * _upper_body_rest_pose()
		PhysicsServer3D.body_set_state(_upper_body.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, _upper_body.global_transform)
		_upper_body.linear_velocity = Vector3.ZERO
		_upper_body.angular_velocity = Vector3.ZERO
		_upper_body.sleeping = true
	for key in _rest_local_poses:
		var limb: RigidBody3D = _limbs[key]
		limb.freeze = true
		limb.global_transform = torso.global_transform * _rest_local_poses[key]
		PhysicsServer3D.body_set_state(limb.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, limb.global_transform)
		limb.linear_velocity = Vector3.ZERO
		limb.angular_velocity = Vector3.ZERO
		limb.sleeping = true
	_reset_freeze_frames = 2

func _build_rig() -> void:
	if not _limbs.is_empty():
		return
	var torso := get_parent() as CharacterBody3D
	if torso == null:
		return
	_upper_body = _make_upper_body()
	add_child(_upper_body)
	_upper_body.global_transform = torso.global_transform * _upper_body_rest_pose()
	var waist := PinJoint3D.new()
	waist.name = "WaistJoint"
	waist.node_a = NodePath("../..")
	waist.node_b = NodePath("../UpperBody")
	add_child(waist)
	waist.global_position = torso.global_transform * Vector3(0.0, -0.1, 0.0)
	PhysicsServer3D.pin_joint_set_local_a(waist.get_rid(), torso.to_local(waist.global_position))
	PhysicsServer3D.pin_joint_set_local_b(waist.get_rid(), _upper_body.to_local(waist.global_position))
	_upper_body.add_collision_exception_with(torso)
	for i in LIMB_NAMES.size():
		var name: String = LIMB_NAMES[i]
		var limb := RigidBody3D.new()
		limb.name = name
		limb.mass = limb_mass
		limb.collision_layer = 2
		limb.collision_mask = 1
		limb.top_level = true
		limb.continuous_cd = true
		var collision := CollisionShape3D.new()
		var capsule := CapsuleShape3D.new()
		capsule.radius = 0.16 if "Arm" in name else 0.19
		capsule.height = 0.98 if "Arm" in name else 0.8
		collision.shape = capsule
		limb.add_child(collision)
		add_child(limb)
		var key := name.to_snake_case()
		_limbs[key] = limb
		var local := _rest_local_pose(name)
		limb.global_transform = torso.global_transform * local
		_rest_local_poses[key] = local
		var joint := PinJoint3D.new()
		joint.name = "%sJoint" % name
		joint.node_a = NodePath("../UpperBody" if "Arm" in name else "../..")
		joint.node_b = NodePath("../%s" % name)
		joint.position = _joint_local_pose(name).origin
		add_child(joint)
		var anchor := joint.global_position
		var body_a: PhysicsBody3D = _upper_body if "Arm" in name else torso
		var local_a := body_a.to_local(anchor)
		var local_b := limb.to_local(anchor)
		PhysicsServer3D.pin_joint_set_local_a(joint.get_rid(), local_a)
		PhysicsServer3D.pin_joint_set_local_b(joint.get_rid(), local_b)
		limb.add_collision_exception_with(torso)
		limb.add_collision_exception_with(_upper_body)
		for other in _limbs.values():
			limb.add_collision_exception_with(other)

func _make_upper_body() -> RigidBody3D:
	var body := RigidBody3D.new()
	body.name = "UpperBody"
	body.top_level = true
	body.mass = 2.8
	body.collision_layer = 2
	body.collision_mask = 3
	body.continuous_cd = true
	var collision := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.34
	capsule.height = 1.05
	collision.shape = capsule
	collision.position.y = -0.15
	body.add_child(collision)
	return body

func _upper_body_rest_pose() -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(0.0, 0.42, 0.0))

func _update_torso(root_body: CharacterBody3D, _delta: float) -> void:
	if _upper_body == null or not is_instance_valid(_upper_body):
		return
	var relative := root_body.global_basis.inverse() * _upper_body.global_basis
	var rotation := relative.get_rotation_quaternion().normalized()
	if rotation.w < 0.0:
		rotation = Quaternion(-rotation.x, -rotation.y, -rotation.z, -rotation.w)
	var rotation_error := rotation.get_axis() * rotation.get_angle()
	var local_angular_velocity := root_body.global_basis.inverse() * _upper_body.angular_velocity
	var actor := root_body as CharacterActor
	var stiffness := torso_stiffness
	var damping := torso_damping
	if actor != null and actor.is_eagle_air_pose_active():
		local_angular_velocity.x -= actor._eagle_pitch_velocity
		# The horizontal torso and spread arms put their full weight on the waist.
		stiffness *= 2.0
		damping *= 2.0
	var local_torque := -rotation_error * stiffness - local_angular_velocity * damping
	_upper_body.apply_torque((root_body.global_basis * local_torque).limit_length(torso_max_torque))

func _rest_local_pose(name: String) -> Transform3D:
	var x := -1.0 if name.begins_with("Left") else 1.0
	if "Arm" in name:
		return Transform3D(Basis.IDENTITY, Vector3(x * 0.42, 0.02, 0.0))
	return Transform3D(Basis.IDENTITY, Vector3(x * 0.24, -0.5, 0.0))

func _joint_local_pose(name: String) -> Transform3D:
	var x := -1.0 if name.begins_with("Left") else 1.0
	if "Arm" in name:
		return Transform3D(Basis.IDENTITY, Vector3(x * 0.42, 0.45, 0.0))
	return Transform3D(Basis.IDENTITY, Vector3(x * 0.24, -0.1, 0.0))

func _arm_target(torso: CharacterBody3D, side: String) -> Vector3:
	var x := -1.0 if side == "left" else 1.0
	var torso_transform := torso.global_transform
	if _upper_body != null:
		torso_transform = _upper_body.global_transform
	var actor := torso as CharacterActor
	if actor != null and actor.action_state == CharacterActor.ActionState.FALLEN:
		return torso_transform * Vector3(x * 0.72, -0.92, 0.35)
	var reaching := left_hand_reaching if side == "left" else right_hand_reaching
	if gliding and not reaching and _has_eagle_wing(side):
		return torso_transform * Vector3(x * 0.9, -0.28, -0.05)
	var idle_y := -0.89 if not (left_hand_reaching if side == "left" else right_hand_reaching) else -0.37
	var local := Vector3(x * (0.42 if not raised else 0.25), idle_y if not raised else 0.88, -0.05 if raised else (-0.75 if (left_hand_reaching if side == "left" else right_hand_reaching) else 0.0))
	if actor != null and actor.abilities != null:
		local += actor.abilities.ram_crab.limb_pose_offset("fore", side)
	return torso_transform * local

func _leg_target(torso: CharacterBody3D, side: String) -> Vector3:
	var x := -1.0 if side == "left" else 1.0
	var actor := torso as CharacterActor
	if actor != null and actor.action_state == CharacterActor.ActionState.FALLEN:
		return torso.global_transform * Vector3(x * 0.48, -0.25, 0.25)
	if actor != null and actor.is_eagle_air_pose_active():
		return torso.global_transform * Vector3(x * 0.24, -0.9, 0.02)
	var horizontal_speed := Vector2(torso.velocity.x, torso.velocity.z).length()
	var stride := sin(_gait_time * 7.0) * 0.10 * horizontal_speed
	if side == "right":
		stride = -stride
	var local := Vector3(x * 0.24, -0.9, 0.02 + stride)
	if actor != null and actor.abilities != null:
		local += actor.abilities.ram_crab.limb_pose_offset("hind", side)
	return torso.global_transform * local

func _apply_pose(limb: RigidBody3D, target: Vector3) -> void:
	if limb == null:
		return
	var direction := target - limb.global_position
	if direction.length_squared() < 0.0001:
		return
	var desired_axis := -direction.normalized()
	var torque := limb.global_transform.basis.y.normalized().cross(desired_axis) * pose_strength
	torque -= limb.angular_velocity * pose_damping
	limb.apply_torque(torque.limit_length(max_torque))

func _has_eagle_wing(side: String) -> bool:
	var actor := get_parent() as CharacterActor
	var loadout := actor.get_node_or_null("Loadout") if actor != null else null
	return loadout != null and loadout.get_part("fore_%s" % side) == "eagle"
