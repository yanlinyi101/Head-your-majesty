class_name HeadAbilities
extends Node

const ORDINARY_REACH := 1.3
const ULTRA_REACH := 2.5
const FOOT_STRETCH_LIMIT := 2.0

var actor: CharacterActor
var held_head: HeadSystem
var foot_joint: PinJoint3D
var feedback := ""
var _feedback_time := 0.0
var _foot_body: RigidBody3D
var _held_slot := ""
var _added_exceptions: Array[CollisionObject3D] = []

func setup(actor_node: CharacterActor) -> void:
	actor = actor_node
	if not actor.severe_fall.is_connected(_on_actor_severe_fall):
		actor.severe_fall.connect(_on_actor_severe_fall)
	add_to_group("head_abilities")

func request_grab() -> bool:
	if actor == null or not is_instance_valid(actor) or not actor.can_act() or actor.is_carrier:
		return false
	if is_instance_valid(held_head):
		_set_feedback("已抓住王冠")
		return false
	var state = actor.abilities.state
	if state != null and state.active_species == "eagle":
		return _request_ultra_grab(state)
	return _request_ordinary_claw()

func physics_step(delta: float) -> void:
	if _feedback_time > 0.0:
		_feedback_time = maxf(0.0, _feedback_time - delta)
		if _feedback_time == 0.0:
			feedback = ""
	if not is_instance_valid(held_head):
		if held_head != null:
			release_carry()
		return
	if not _can_use_claws():
		release_carry()
		return
	if held_head.state != HeadSystem.State.LOOSE or not is_instance_valid(_foot_body):
		release_carry()
		return
	if _part(_held_slot) != "eagle":
		release_carry()
		return
	if actor.is_on_floor() or _foot_body.global_position.distance_to(held_head.global_position) > FOOT_STRETCH_LIMIT:
		release_carry()
		return
	held_head.loose_seconds = 0.0

func release_carry() -> void:
	var released_head := held_head
	if is_instance_valid(foot_joint):
		foot_joint.queue_free()
	foot_joint = null
	if is_instance_valid(released_head):
		if released_head.has_meta("talon_holder") and released_head.get_meta("talon_holder") == self:
			released_head.remove_meta("talon_holder")
			released_head.remove_from_group("foot_carried")
		var same_actor_hand_holds := _actor_hand_holds(released_head)
		var actor_body := actor as CollisionObject3D if is_instance_valid(actor) else null
		var upper_body := _upper_body()
		for body in _added_exceptions:
			if not is_instance_valid(body):
				continue
			if body == actor_body or body == upper_body:
				continue
			released_head.remove_collision_exception_with(body)
		if not same_actor_hand_holds:
			if is_instance_valid(actor_body):
				released_head.remove_collision_exception_with(actor_body)
			if is_instance_valid(upper_body):
				released_head.remove_collision_exception_with(upper_body)
	_added_exceptions.clear()
	held_head = null
	_foot_body = null
	_held_slot = ""

func is_carrying(head: RigidBody3D) -> bool:
	return held_head == head and is_instance_valid(held_head)

func _request_ultra_grab(state: UltraState) -> bool:
	var left := _hand("left")
	var right := _hand("right")
	var left_full := _hand_is_occupied(left)
	var right_full := _hand_is_occupied(right)
	var head := _king_head()
	var target_available := not (left_full and right_full) and _can_ultra_target(head)
	var outcome: int = state.try_eagle_grab(target_available, left_full, right_full)
	match outcome:
		UltraState.GrabOutcome.NEED_FREE_HAND:
			_set_feedback("腾出一只手再用")
			return false
		UltraState.GrabOutcome.MISSED:
			_set_feedback("抓头机会已用")
			return false
		UltraState.GrabOutcome.CHANCE_USED:
			_set_feedback("抓头机会已用")
			return false
		UltraState.GrabOutcome.GRAB_ALLOWED:
			var hand: HandGrabber = right if left_full else left
			if not _transfer_to_hand(head, hand):
				_set_feedback("抓头失败，机会已用")
				return false
			_set_feedback("抓头成功")
			return true
		_:
			return false

func request_claw(side: String) -> bool:
	if not _can_use_claws() or side not in ["left", "right"]:
		return false
	return _request_ordinary_claw("hind_" + side)

func _can_use_claws() -> bool:
	if not is_instance_valid(actor) or actor.is_carrier or not actor._gameplay_enabled:
		return false
	return actor.can_act()

func _request_ordinary_claw(requested_slot: String = "") -> bool:
	if actor.is_on_floor():
		return false
	var head := _king_head()
	if head == null or is_instance_valid(held_head):
		return false
	if _another_talon_holds(head):
		return false
	var claw := _find_claw_target(head, requested_slot)
	if claw.is_empty():
		return false
	if head.state == HeadSystem.State.WORN:
		var carrier := head.carrier_node as CharacterActor
		var game := actor.get_parent()
		if carrier == null or game == null or not game.has_method("_drop_head"):
			return false
		var push := actor.global_position - carrier.global_position
		push.y = 0.45
		game.call("_drop_head", carrier, push.normalized() * 3.0)
		return head.state == HeadSystem.State.LOOSE
	return _attach_foot_joint(head, claw.foot, claw.slot)

func _find_claw_target(head: HeadSystem, requested_slot: String = "") -> Dictionary:
	if head.has_meta("held_by_crab"):
		return {}
	if head.state == HeadSystem.State.WORN and not _is_enemy_carrier(head.carrier_node):
		return {}
	if head.state != HeadSystem.State.WORN and head.state != HeadSystem.State.LOOSE:
		return {}
	var best_foot: RigidBody3D
	var best_slot := ""
	var best_distance := INF
	for slot in ["hind_left", "hind_right"]:
		if requested_slot != "" and slot != requested_slot:
			continue
		if _part(slot) != "eagle":
			continue
		var side := "left" if slot == "hind_left" else "right"
		var foot := _foot(side)
		if foot == null:
			continue
		var point: Vector3 = foot.global_transform * Vector3(0.0, -0.4, 0.0)
		var distance := point.distance_to(head.global_position)
		if point.y <= head.global_position.y + 0.05 or distance > ORDINARY_REACH or not _line_of_sight(point, head):
			continue
		if distance < best_distance:
			best_foot = foot
			best_slot = slot
			best_distance = distance
	return {"foot": best_foot, "slot": best_slot} if best_foot != null else {}

func _attach_foot_joint(head: HeadSystem, foot: RigidBody3D, slot: String) -> bool:
	if _another_talon_holds(head):
		_set_feedback("王冠正被另一只鹰爪抓住")
		return false
	var rig := _rig()
	if rig == null:
		return false
	held_head = head
	_foot_body = foot
	_held_slot = slot
	for body in [actor as CollisionObject3D, _upper_body(), _foot("left"), _foot("right")]:
		if body == null or head.get_collision_exceptions().has(body):
			continue
		head.add_collision_exception_with(body)
		_added_exceptions.append(body)
	var joint := PinJoint3D.new()
	joint.name = "EagleTalonJoint"
	rig.add_child(joint)
	var foot_point: Vector3 = foot.global_transform * Vector3(0.0, -0.4, 0.0)
	var direction := foot_point - head.global_position
	if direction.length_squared() < 0.0001:
		direction = Vector3.UP
	var head_anchor := head.global_position + direction.normalized() * 0.45
	joint.global_position = head_anchor
	joint.node_a = joint.get_path_to(foot)
	joint.node_b = joint.get_path_to(head)
	PhysicsServer3D.pin_joint_set_local_a(joint.get_rid(), foot.to_local(foot_point))
	PhysicsServer3D.pin_joint_set_local_b(joint.get_rid(), head.to_local(head_anchor))
	foot_joint = joint
	head.add_to_group("foot_carried")
	head.set_meta("talon_holder", self)
	_set_feedback("")
	return true

func _transfer_to_hand(head: HeadSystem, hand: HandGrabber) -> bool:
	if head == null or hand == null:
		return false
	var old_transform := head.global_transform
	var old_velocity := head.linear_velocity
	var old_angular_velocity := head.angular_velocity
	if head.state == HeadSystem.State.WORN:
		var carrier := head.carrier_node as CharacterActor
		var game := actor.get_parent()
		if carrier == null or not _is_enemy_carrier(carrier) or game == null or not game.has_method("_drop_head"):
			return false
		var push := actor.global_position - carrier.global_position
		push.y = 0.45
		game.call("_drop_head", carrier, push.normalized() * 3.0)
		if head.state != HeadSystem.State.LOOSE:
			return false
	elif head.state != HeadSystem.State.LOOSE:
		return false
	var talon_holder: Variant = null
	if head.has_meta("talon_holder"):
		talon_holder = head.get_meta("talon_holder")
	if is_instance_valid(talon_holder) and talon_holder.has_method("release_carry"):
		talon_holder.release_carry()
	head.release_all_grabbers()
	var rig := _rig()
	if rig == null:
		return false
	head.freeze = false
	head.global_transform = Transform3D(head.global_basis, rig.get_hand_position(hand.side))
	PhysicsServer3D.body_set_state(head.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, head.global_transform)
	head.linear_velocity = Vector3.ZERO
	head.angular_velocity = Vector3.ZERO
	if hand.grab(head):
		return true
	head.global_transform = old_transform
	PhysicsServer3D.body_set_state(head.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, old_transform)
	head.linear_velocity = old_velocity
	head.angular_velocity = old_angular_velocity
	return false

func _can_ultra_target(head: HeadSystem) -> bool:
	if not is_instance_valid(head) or head.has_meta("held_by_crab"):
		return false
	var valid_state := head.state == HeadSystem.State.LOOSE or (head.state == HeadSystem.State.WORN and _is_enemy_carrier(head.carrier_node))
	if not valid_state:
		return false
	var origin := actor.global_position + Vector3.UP * 0.6
	return origin.distance_to(head.global_position) <= ULTRA_REACH and _line_of_sight(origin, head)

func _is_enemy_carrier(carrier_node: Node) -> bool:
	if carrier_node == null or not is_instance_valid(carrier_node) or carrier_node == actor:
		return false
	var carrier := carrier_node as CharacterActor
	if carrier == null:
		return false
	return actor.team_id == "" or carrier.team_id == "" or actor.team_id != carrier.team_id

func _another_talon_holds(head: HeadSystem) -> bool:
	if not head.has_meta("talon_holder"):
		return false
	var holder: Variant = head.get_meta("talon_holder")
	return is_instance_valid(holder) and holder != self and holder.has_method("is_carrying") and holder.is_carrying(head)

func _line_of_sight(origin: Vector3, head: HeadSystem) -> bool:
	var query := PhysicsRayQueryParameters3D.create(origin, head.global_position)
	query.collision_mask = 1
	query.exclude = _own_physics_rids(head)
	var hit := actor.get_world_3d().direct_space_state.intersect_ray(query)
	return hit.is_empty() or hit.get("collider") == head

func _own_physics_rids(head: HeadSystem) -> Array[RID]:
	var excluded: Array[RID] = [actor.get_rid()]
	var rig := _rig()
	if rig == null:
		return excluded
	for node in rig.get_children():
		if node is CollisionObject3D:
			excluded.append(node.get_rid())
	if head.state == HeadSystem.State.WORN and is_instance_valid(head.carrier_node):
		if head.carrier_node is CollisionObject3D:
			excluded.append((head.carrier_node as CollisionObject3D).get_rid())
		for node in head.carrier_node.find_children("*", "CollisionObject3D", true, false):
			excluded.append((node as CollisionObject3D).get_rid())
	return excluded

func _actor_hand_holds(head: RigidBody3D) -> bool:
	var rig := _rig()
	if rig == null:
		return false
	for side in ["left", "right"]:
		var grabber := _hand(side)
		if grabber != null and grabber.is_holding(head):
			return true
	return false

func _hand_is_occupied(hand: HandGrabber) -> bool:
	return hand != null and (hand.held_body != null or hand.hooked_surface != null)

func _hand(side: String) -> HandGrabber:
	var rig := _rig()
	return rig.get_node_or_null("%sHandGrabber" % side.capitalize()) as HandGrabber if rig != null else null

func _foot(side: String) -> RigidBody3D:
	var rig := _rig()
	return rig.get_node_or_null("%sLeg" % side.capitalize()) as RigidBody3D if rig != null else null

func _upper_body() -> CollisionObject3D:
	var rig := _rig()
	return rig.get_upper_body() as CollisionObject3D if rig != null else null

func _rig() -> PhysicalRig:
	return actor.get_node_or_null("PhysicalRig") as PhysicalRig if is_instance_valid(actor) else null

func _king_head() -> HeadSystem:
	var game := actor.get_parent() if is_instance_valid(actor) else null
	return game.get_node_or_null("KingHead") as HeadSystem if game != null else null

func _part(slot: String) -> String:
	var loadout := actor.get_node_or_null("Loadout") if is_instance_valid(actor) else null
	return str(loadout.get_part(slot)) if loadout != null else ""

func _set_feedback(message: String) -> void:
	feedback = message
	_feedback_time = 1.5 if message != "" else 0.0

func _on_actor_severe_fall(_fallen_actor: CharacterActor) -> void:
	release_carry()

func _exit_tree() -> void:
	if is_instance_valid(actor) and actor.severe_fall.is_connected(_on_actor_severe_fall):
		actor.severe_fall.disconnect(_on_actor_severe_fall)
	release_carry()
