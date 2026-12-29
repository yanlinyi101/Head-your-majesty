class_name FrogAbilities
extends Node

signal tongue_shown(start: Vector3, end: Vector3)

const BRACE_WINDOW := 0.35
const BRACED_FALL_SECONDS := 0.25
const JUMP_FORWARD_SPEED := 11.0
const JUMP_UP_SPEED := 4.4
const TONGUE_USES := 2

var actor: CharacterActor
var rig: PhysicalRig
var loadout: CharacterLoadout
var tongue_uses_remaining := 0
var _jump_requested := false
var _brace_remaining := 0.0
var _braced_landing := false
var _was_grounded := false

func setup(wearer: CharacterActor) -> void:
	actor = wearer
	rig = actor.get_node_or_null("PhysicalRig")
	loadout = actor.get_node_or_null("Loadout")

func activate_ultra() -> void:
	tongue_uses_remaining = TONGUE_USES

func end_ultra() -> void:
	tongue_uses_remaining = 0

func reset() -> void:
	end_ultra()
	_jump_requested = false
	_brace_remaining = 0.0
	_braced_landing = false
	_was_grounded = false

func request_jump() -> bool:
	if loadout == null or loadout.get_part("hind_left") != "frog" or not actor.is_on_floor():
		return false
	_jump_requested = true
	return true

func movement_override() -> bool:
	if not _jump_requested:
		return false
	_jump_requested = false
	var direction := Basis(Vector3.UP, actor._yaw) * Vector3.FORWARD
	actor.velocity = direction * JUMP_FORWARD_SPEED + Vector3.UP * JUMP_UP_SPEED
	return true

func request_forelimb() -> bool:
	if loadout == null or not actor._gameplay_enabled or actor.has_meta("held_by_crab") or actor.is_on_floor() or loadout.get_part("fore_left") != "frog":
		return false
	if actor.action_state == CharacterActor.ActionState.GETTING_UP or actor.abilities.ram_crab.blocks_actions():
		return false
	_brace_remaining = BRACE_WINDOW
	return true

func after_move() -> void:
	var grounded := actor.is_on_floor()
	if _brace_remaining > 0.0 and grounded and not _was_grounded and actor.action_state == CharacterActor.ActionState.FALLEN and loadout.get_part("fore_left") == "frog":
		_braced_landing = true
		_brace_remaining = 0.0
	elif not grounded or actor.action_state != CharacterActor.ActionState.FALLEN:
		_braced_landing = false
	_brace_remaining = maxf(0.0, _brace_remaining - actor.get_physics_process_delta_time())
	_was_grounded = grounded

func stable_fall_seconds() -> float:
	return BRACED_FALL_SECONDS if _braced_landing else CharacterActor.Tuning.FALLEN_SECONDS

func tongue_range() -> float:
	var bounds := AABB()
	var found := false
	for floor_shape: CollisionShape3D in get_tree().get_nodes_in_group("arena_floor"):
		if not actor.get_parent().is_ancestor_of(floor_shape):
			continue
		var size := (floor_shape.shape as BoxShape3D).size
		var box: AABB = floor_shape.global_transform * AABB(-size * 0.5, size)
		bounds = bounds.merge(box) if found else box
		found = true
	return maxf(bounds.size.x, bounds.size.z) * 0.25

func request_tongue() -> bool:
	if rig == null or loadout == null or tongue_uses_remaining == 0 or actor.abilities.state.active_species != "frog" or not actor.can_act():
		return false
	var hand := _free_hand()
	if hand == null:
		return false
	tongue_uses_remaining -= 1
	var origin := rig.get_crown_position() - Vector3.UP * 0.2
	var camera := actor.get_node_or_null("CameraPivot/CameraSpringArm/Camera3D") as Camera3D
	var forward := Basis(Vector3.UP, actor._yaw) * Vector3.FORWARD
	var sight_origin := origin
	if camera != null and not actor.is_bot:
		forward = -camera.global_basis.z
		sight_origin = camera.global_position
	var reach := tongue_range()
	var target := _target(origin, sight_origin, forward, reach)
	var end := _head_position(target) if target != null else origin + forward * reach
	_show_tongue(origin, end)
	if target == null:
		return true
	var game := actor.get_parent()
	var body := target as RigidBody3D
	if target is CharacterActor:
		body = game._drop_equipped_animal_head(target)
	elif body is HeadSystem and body.state == HeadSystem.State.WORN:
		game._drop_head(body.carrier_node, Vector3.ZERO)
	if not is_instance_valid(body):
		return true
	for grabber: HandGrabber in get_tree().get_nodes_in_group("hand_grabbers"):
		if grabber.is_holding(body):
			grabber.release(true)
	var full_set := loadout.get_part("head") == "frog" and loadout.get_part("fore_left") == "frog" and loadout.get_part("fore_right") == "frog" and loadout.get_part("hind_left") == "frog" and loadout.get_part("hind_right") == "frog"
	var in_front := actor.global_position + Basis(Vector3.UP, actor._yaw) * Vector3.FORWARD * 1.05 + Vector3.UP * 0.15
	var ray := PhysicsRayQueryParameters3D.create(actor.global_position, in_front, 1, [actor.get_rid(), body.get_rid()])
	var wall := actor.get_world_3d().direct_space_state.intersect_ray(ray)
	if not wall.is_empty():
		in_front = actor.global_position.lerp(wall.position, 0.35)
	body.linear_velocity = Vector3.ZERO
	body.angular_velocity = Vector3.ZERO
	body.sleeping = false
	if full_set:
		_place_body(body, rig.get_hand_position(hand.side))
		if hand.grab(body):
			return true
	_place_body(body, in_front)
	return true

func _place_body(body: RigidBody3D, point: Vector3) -> void:
	body.global_position = point
	PhysicsServer3D.body_set_state(body.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, body.global_transform)

func _free_hand() -> HandGrabber:
	for side in ["LeftHandGrabber", "RightHandGrabber"]:
		var hand := rig.get_node(side) as HandGrabber
		if hand.held_body == null and hand.hooked_surface == null and not hand._blocked_until_release:
			return hand
	return null

func _target(origin: Vector3, sight: Vector3, forward: Vector3, reach: float) -> Node3D:
	var game := actor.get_parent()
	var candidates: Array = get_tree().get_nodes_in_group("animal_heads")
	var king := game.get_node_or_null("KingHead") as HeadSystem
	if king != null and king.state != HeadSystem.State.DROPPING:
		candidates.append(king)
	for child in game.get_children():
		if child is CharacterActor and not child.is_carrier and child.get_node("Loadout").get_part("head") != "":
			candidates.append(child)
	var best: Node3D
	var best_alignment := cos(deg_to_rad(24.0))
	var best_distance := INF
	var hands := get_tree().get_nodes_in_group("hand_grabbers")
	for candidate: Node3D in candidates:
		if not game.is_ancestor_of(candidate) or candidate.is_queued_for_deletion() or candidate.has_meta("talon_holder") or candidate.has_meta("held_by_crab"):
			continue
		var wearer := candidate as CharacterActor
		if candidate is HeadSystem and candidate.state == HeadSystem.State.WORN:
			wearer = candidate.carrier_node as CharacterActor
		if wearer != null and (_protected(wearer) or wearer.has_meta("held_by_crab")):
			continue
		var excluded: Array[RID] = [actor.get_rid(), candidate.get_rid()]
		if wearer != null:
			excluded.append(wearer.get_rid())
		var protected := false
		if candidate is RigidBody3D:
			for grabber: HandGrabber in hands:
				if grabber.is_holding(candidate):
					var holder := grabber.rig.get_parent() as CharacterActor
					if _protected(holder):
						protected = true
						break
					excluded.append(holder.get_rid())
		if protected:
			continue
		var point := _head_position(candidate)
		var distance := origin.distance_to(point)
		var alignment := forward.dot(sight.direction_to(point))
		if distance > reach or alignment < best_alignment or (is_equal_approx(alignment, best_alignment) and distance >= best_distance):
			continue
		var ray := PhysicsRayQueryParameters3D.create(origin, point, 1, excluded)
		if not actor.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			continue
		best_alignment = alignment
		best_distance = distance
		best = candidate
	return best

func _head_position(candidate: Node3D) -> Vector3:
	if candidate is CharacterActor:
		return candidate.get_node("PhysicalRig").get_crown_position()
	if candidate is HeadSystem and candidate.state == HeadSystem.State.WORN:
		return candidate.carrier_node.get_node("PhysicalRig").get_crown_position()
	return candidate.global_position

func _protected(holder: CharacterActor) -> bool:
	return holder == actor or (actor.team_id != "" and actor.team_id == holder.team_id)

func _show_tongue(start: Vector3, end: Vector3) -> void:
	var length := start.distance_to(end)
	if length < 0.01:
		return
	tongue_shown.emit(start, end)
	var line := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.035
	mesh.bottom_radius = 0.055
	mesh.height = length
	mesh.radial_segments = 8
	mesh.rings = 0
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("ed6c8a")
	mesh.material = material
	line.mesh = mesh
	add_child(line)
	line.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, start.direction_to(end))), (start + end) * 0.5)
	line.create_tween().tween_callback(line.queue_free).set_delay(0.15)
