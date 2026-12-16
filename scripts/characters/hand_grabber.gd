class_name HandGrabber
extends Node

signal grip_secured
signal grip_released

const HEAD_SHELL_REACH := 0.27

@export_enum("left", "right") var side := "left"
@export var grab_radius := 0.72
@export var max_stretch := 2.0

var held_body: RigidBody3D
var hooked_surface: StaticBody3D
var hook_position := Vector3.ZERO
var _joint: PinJoint3D
var _collision_actor: CollisionObject3D
var _target_actor: CharacterActor
var _target_root_local_grab_point := Vector3.ZERO
var _holder_root_local_support_point := Vector3.ZERO
var _blocked_until_release := false
var _was_pressed := false

@onready var rig = get_parent()

func _ready() -> void:
	add_to_group("hand_grabbers")
	var loadout := rig.get_parent().get_node_or_null("Loadout") as CharacterLoadout if rig != null else null
	if loadout != null and not loadout.slot_changed.is_connected(_on_slot_changed):
		loadout.slot_changed.connect(_on_slot_changed)

func _physics_process(_delta: float) -> void:
	if rig == null:
		return
	var actor := rig.get_parent() as Node
	if actor != null and actor.has_method("can_interact") and not actor.can_interact():
		release(true)
		_was_pressed = false
		_rig_reaching(false)
		return
	if actor != null and actor.get("is_bot") == true:
		_blocked_until_release = false
		return
	var controller := _controller_for_actor(actor)
	if controller != null and not bool(controller.get("input_active")):
		return
	var action := "grab_left" if side == "left" else "grab_right"
	var pressed := bool(controller.call("is_grab_pressed", action)) if controller != null and controller.has_method("is_grab_pressed") else Input.is_action_pressed(action)
	if controller != null and controller.has_method("is_grab_suppressed") and controller.is_grab_suppressed(action):
		_was_pressed = false
		rig.set_hand_reaching(side, held_body != null)
		return
	if not pressed:
		_blocked_until_release = false
	rig.set_hand_reaching(side, pressed or held_body != null or hooked_surface != null)
	if pressed and not _blocked_until_release and held_body == null:
		if hooked_surface == null and not grab():
			hook_surface()
	if _was_pressed and not pressed:
		release()
	_was_pressed = pressed
	if held_body != null:
		if _target_actor != null and (not is_instance_valid(_target_actor) or _target_actor.is_queued_for_deletion() or not _target_actor.can_interact()):
			release(true)
		elif not is_instance_valid(held_body) or rig.get_hand_position(side).distance_to(held_body.global_position) > max_stretch:
			release(true)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		# Online focus loss is handled by the local controller only.
		if is_instance_valid(rig) and rig.get_parent().has_meta(&"online_seat"):
			return
		release()

func _exit_tree() -> void:
	release()

func grab(body: RigidBody3D = null) -> bool:
	# Input-driven callers leave body null; explicit callers are still range checked.
	if _blocked_until_release or held_body != null or hooked_surface != null or _joint != null or rig == null:
		return false
	var actor := rig.get_parent() as Node
	if actor != null and actor.has_method("can_interact") and not actor.can_interact():
		return false
	if body == null:
		body = _find_candidate()
	if body == null or not is_instance_valid(body) or not _is_valid_candidate(body):
		return false
	if body.is_in_group("worn") or body.is_in_group("equipped"):
		return false
	if body.has_method("can_be_grabbed") and not body.can_be_grabbed():
		return false
	held_body = body
	_target_actor = _player_actor_for_body(body)
	_collision_actor = rig.get_parent() as CollisionObject3D
	if _collision_actor != null:
		body.add_collision_exception_with(_collision_actor)
	var upper_body := rig.get_upper_body() as CollisionObject3D
	if upper_body != null:
		body.add_collision_exception_with(upper_body)
	_joint = PinJoint3D.new()
	_joint.name = "%sGrabJoint" % side.capitalize()
	rig.add_child(_joint)
	_joint.global_position = _get_grab_anchor(body)
	if _target_actor != null:
		_target_root_local_grab_point = _target_actor.to_local(_joint.global_position)
	var holder_root := rig.get_parent() as CharacterActor
	if holder_root != null:
		_holder_root_local_support_point = holder_root.to_local(rig.get_hand_position(side))
	_joint.node_a = _joint.get_path_to(rig.get_hand_body(side))
	_joint.node_b = _joint.get_path_to(body)
	var hand_body: RigidBody3D = rig.get_hand_body(side)
	var local_a: Vector3 = hand_body.to_local(rig.get_hand_position(side))
	var local_b: Vector3 = body.to_local(_joint.global_position)
	call_deferred("_set_pin_anchors", _joint, local_a, local_b)
	grip_secured.emit()
	return true

func hook_surface() -> bool:
	if rig == null or held_body != null or hooked_surface != null or _joint != null:
		return false
	var actor := rig.get_parent() as CharacterActor
	if actor == null or not actor.can_interact():
		return false
	var slot := "fore_left" if side == "left" else "fore_right"
	var loadout := actor.get_node_or_null("Loadout")
	if loadout == null or loadout.get_part(slot) != "cat":
		return false
	var hand_body: RigidBody3D = rig.get_hand_body(side)
	var upper_body: RigidBody3D = rig.get_upper_body()
	if hand_body == null or upper_body == null:
		return false
	var side_sign := -1.0 if side == "left" else 1.0
	var forward := -actor.global_basis.z
	var shoulder: Vector3 = actor.global_transform * Vector3(side_sign * 0.36, 0.5, 0.0)
	var ray_start := shoulder - forward * 0.2 - Vector3.UP * 0.35
	var ray_end: Vector3 = rig.get_hand_position(side) + forward * 1.7 - Vector3.UP * 0.4
	var query := PhysicsRayQueryParameters3D.create(ray_start, ray_end)
	query.collision_mask = 1
	query.exclude = _own_rids()
	var hit := actor.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return false
	var surface := hit.get("collider") as StaticBody3D
	var normal: Vector3 = hit.get("normal", Vector3.ZERO)
	if surface == null or absf(normal.y) > 0.65:
		return false
	var anchor: Vector3 = hit.get("position", Vector3.ZERO)
	if ray_start.distance_to(anchor) > 1.8:
		return false
	_joint = PinJoint3D.new()
	_joint.name = "%sSurfaceHookJoint" % side.capitalize()
	rig.add_child(_joint)
	_joint.global_position = anchor
	_joint.node_a = _joint.get_path_to(hand_body)
	_joint.node_b = _joint.get_path_to(surface)
	var local_hand: Vector3 = hand_body.to_local(rig.get_hand_position(side))
	var local_surface: Vector3 = surface.to_local(anchor)
	call_deferred("_set_pin_anchors", _joint, local_hand, local_surface)
	hooked_surface = surface
	hook_position = anchor
	grip_secured.emit()
	return true

func _set_pin_anchors(joint: PinJoint3D, local_a: Vector3, local_b: Vector3) -> void:
	if not is_instance_valid(joint):
		return
	var server := PhysicsServer3D
	server.pin_joint_set_local_a(joint.get_rid(), local_a)
	server.pin_joint_set_local_b(joint.get_rid(), local_b)

func _get_grab_anchor(body: RigidBody3D) -> Vector3:
	var hand_position: Vector3 = rig.get_hand_position(side)
	if body is AnimalHead:
		var hit := _first_grab_hit(body, hand_position)
		if hit.get("collider") == body:
			return hit.position
		return hand_position
	for node in body.find_children("*", "CollisionShape3D", true, false):
		var collision := node as CollisionShape3D
		if collision == null or collision.shape == null:
			continue
		if collision.shape is SphereShape3D:
			var center: Vector3 = collision.global_transform.origin
			var direction: Vector3 = hand_position - center
			if direction.length_squared() < 0.000001:
				direction = Vector3.UP
			return center + direction.normalized() * (collision.shape as SphereShape3D).radius
		if collision.shape is BoxShape3D:
			var half := (collision.shape as BoxShape3D).size * 0.5
			var local_hand: Vector3 = collision.global_transform.affine_inverse() * hand_position
			var local_anchor := Vector3(
				clampf(local_hand.x, -half.x, half.x),
				clampf(local_hand.y, -half.y, half.y),
				clampf(local_hand.z, -half.z, half.z)
			)
			return collision.global_transform * local_anchor
		if collision.shape is CapsuleShape3D:
			var capsule := collision.shape as CapsuleShape3D
			var local_hand: Vector3 = collision.global_transform.affine_inverse() * hand_position
			var half_cylinder := maxf(0.0, capsule.height * 0.5 - capsule.radius)
			var surface_center := Vector3(0.0, clampf(local_hand.y, -half_cylinder, half_cylinder), 0.0)
			var local_direction := local_hand - surface_center
			if local_direction.length_squared() < 0.000001:
				local_direction = Vector3.UP
			return collision.global_transform * (surface_center + local_direction.normalized() * capsule.radius)
	return hand_position

func _is_valid_candidate(body: RigidBody3D) -> bool:
	if body.is_queued_for_deletion():
		return false
	var player_actor := _player_actor_for_body(body)
	if body.has_meta("held_by_crab") or (player_actor != null and player_actor.has_meta("held_by_crab")):
		return false
	if player_actor == rig.get_parent():
		return false
	if player_actor != null and not player_actor.can_interact():
		return false
	if player_actor == null and not body.is_in_group("grabbable"):
		return false
	if body.is_in_group("worn") or body.is_in_group("equipped"):
		return false
	if body.has_method("can_be_grabbed") and not body.can_be_grabbed():
		return false
	var shared_by_other_hand := false
	for sibling in rig.get_children():
		if sibling != self and sibling.has_method("is_holding") and sibling.is_holding(body):
			shared_by_other_hand = true
			break
	var range_limit := grab_radius
	if body is HeadSystem:
		# The palm grips the shell, even when the centre is beyond arm's reach.
		range_limit = body.shell_radius() + HEAD_SHELL_REACH
	# The first pin can shift a shared body toward that hand; allow the second hand to reach it.
	if shared_by_other_hand:
		range_limit += 0.35
	return _can_reach(body, range_limit)

func release(block_until_release := false) -> void:
	var released_body := held_body
	var had_hold := is_instance_valid(released_body) or is_instance_valid(hooked_surface)
	if is_instance_valid(_joint):
		_joint.queue_free()
	_joint = null
	held_body = null
	_target_actor = null
	_target_root_local_grab_point = Vector3.ZERO
	_holder_root_local_support_point = Vector3.ZERO
	hooked_surface = null
	hook_position = Vector3.ZERO
	if is_instance_valid(released_body) and _collision_actor != null:
		var another_hand_holds := false
		var same_actor_talon_holds := false
		for other_grabber in rig.get_children():
			if other_grabber != self and other_grabber.has_method("is_holding") and other_grabber.is_holding(released_body):
				another_hand_holds = true
				break
		if released_body.has_meta("talon_holder"):
			var talon_holder: Variant = released_body.get_meta("talon_holder")
			var actor := rig.get_parent()
			same_actor_talon_holds = is_instance_valid(talon_holder) and talon_holder.get("actor") == actor and talon_holder.has_method("is_carrying") and talon_holder.is_carrying(released_body)
		if not another_hand_holds and not same_actor_talon_holds:
			released_body.remove_collision_exception_with(_collision_actor)
			var upper_body := rig.get_upper_body() as CollisionObject3D
			if upper_body != null:
				released_body.remove_collision_exception_with(upper_body)
	_collision_actor = null
	_blocked_until_release = block_until_release
	if had_hold:
		grip_released.emit()

func is_holding(body: RigidBody3D) -> bool:
	return held_body == body

func get_player_target_actor() -> CharacterActor:
	return _target_actor if is_instance_valid(_target_actor) else null

func get_player_pull_acceleration(target: CharacterActor) -> Vector3:
	if target == null or target != _target_actor or not is_instance_valid(held_body) or rig == null:
		return Vector3.ZERO
	var target_anchor := target.global_transform * _target_root_local_grab_point
	var holder_root := rig.get_parent() as CharacterActor
	var support_point: Vector3 = rig.get_hand_position(side)
	if holder_root != null:
		support_point = holder_root.global_transform * _holder_root_local_support_point
	var offset: Vector3 = support_point - target_anchor
	offset.y = 0.0
	if offset.length_squared() < 0.0009:
		return Vector3.ZERO
	return offset.normalized() * minf(offset.length() * 35.0, 32.0)

func _rig_reaching(reaching: bool) -> void:
	if rig != null and rig.has_method("set_hand_reaching"):
		rig.set_hand_reaching(side, reaching)

func _find_candidate() -> RigidBody3D:
	var space: PhysicsDirectSpaceState3D = (rig as Node3D).get_world_3d().direct_space_state
	var shape := SphereShape3D.new()
	shape.radius = grab_radius
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY, rig.get_hand_position(side))
	query.collision_mask = 3
	var excluded: Array[RID] = []
	for node in [rig.get_parent()] + rig.get_children():
		if node is CollisionObject3D:
			excluded.append(node.get_rid())
	query.exclude = excluded
	var hits: Array[Dictionary] = space.intersect_shape(query, 16)
	var best: RigidBody3D
	var best_distance := INF
	for hit in hits:
		var candidate := hit.get("collider") as RigidBody3D
		if candidate == null or not is_instance_valid(candidate) or not _is_valid_candidate(candidate):
			continue
		var distance: float = rig.get_hand_position(side).distance_to(candidate.global_position)
		if distance >= best_distance:
			continue
		best = candidate
		best_distance = distance
	return best

func _can_reach(candidate: RigidBody3D, center_limit: float) -> bool:
	var from: Vector3 = rig.get_hand_position(side)
	var center_in_reach := from.distance_squared_to(candidate.global_position) <= center_limit * center_limit
	if not center_in_reach and not candidate is AnimalHead:
		return false
	var hit := _first_grab_hit(candidate, from)
	if hit.is_empty():
		return center_in_reach
	if hit.collider != candidate:
		return false
	# An irregular animal head can touch the palm while its centre is out of reach.
	return center_in_reach or from.distance_squared_to(hit.position) <= HEAD_SHELL_REACH * HEAD_SHELL_REACH

func raised_animal_touches_crown(crown: Vector3) -> bool:
	if not rig.raised or not held_body is AnimalHead or rig.get_hand_position(side).distance_to(crown) > 0.35:
		return false
	var hit := _first_grab_hit(held_body, crown)
	return hit.get("collider") == held_body and crown.distance_squared_to(hit.position) <= HEAD_SHELL_REACH * HEAD_SHELL_REACH

func _first_grab_hit(candidate: RigidBody3D, from: Vector3) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(from, candidate.global_position)
	ray.hit_from_inside = candidate is AnimalHead
	var excluded := _own_rids()
	var target_actor := _player_actor_for_body(candidate)
	if target_actor != null:
		excluded.append(target_actor.get_rid())
		var target_rig := target_actor.get_node_or_null("PhysicalRig")
		if target_rig != null:
			for node in target_rig.get_children():
				if node is CollisionObject3D and node != candidate:
					excluded.append(node.get_rid())
	ray.exclude = excluded
	return (rig as Node3D).get_world_3d().direct_space_state.intersect_ray(ray)

func _own_rids() -> Array[RID]:
	var excluded: Array[RID] = []
	for node in [rig.get_parent()] + rig.get_children():
		if node is CollisionObject3D:
			excluded.append(node.get_rid())
	return excluded

func _controller_for_actor(actor: Node) -> Node:
	for controller in rig.get_tree().get_nodes_in_group("player_controller"):
		if controller.get("actor") == actor:
			return controller
	return null

func _on_slot_changed(changed_slot: String, _old_species: String, _new_species: String) -> void:
	var fore_slot := "fore_left" if side == "left" else "fore_right"
	if changed_slot == fore_slot:
		release(true)

func _player_actor_for_body(body: RigidBody3D) -> CharacterActor:
	if body == null or body.name != "UpperBody":
		return null
	var target_rig := body.get_parent() as PhysicalRig
	if target_rig == null or target_rig.get_upper_body() != body:
		return null
	return target_rig.get_parent() as CharacterActor
