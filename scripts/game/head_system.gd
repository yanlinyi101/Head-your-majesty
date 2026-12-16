class_name HeadSystem
extends RigidBody3D

signal landed
signal worn(carrier_id: String)
signal loosened(previous_carrier_id: String)
signal reset_to_center

const Tuning := preload("res://scripts/util/tuning.gd")

enum State { DROPPING, LOOSE, WORN }

@export var drop_origin := Vector3(0, 5, 0)
@export var attach_offset := Vector3(0, 1.25, 0)

var state := State.DROPPING
var carrier_id := ""
var carrier_node: Node3D = null
var loose_seconds := 0.0
var _bot_pickups: Dictionary[CharacterActor, float] = {}

func _ready() -> void:
	add_to_group("grabbable")
	contact_monitor = true
	max_contacts_reported = 4
	body_entered.connect(_on_body_entered)
	reset_to_drop()

func _on_body_entered(body: Node) -> void:
	if body is StaticBody3D:
		mark_landed()

func _physics_process(delta: float) -> void:
	if state != State.WORN and global_position.y < Tuning.ACTOR_OUT_OF_BOUNDS_Y:
		reset_to_drop()
	elif state == State.WORN and carrier_node != null:
		var rig := carrier_node.get_node_or_null("PhysicalRig")
		if rig != null and rig.has_method("get_crown_position"):
			global_position = rig.get_crown_position()
			var upper := rig.get_upper_body() as Node3D
			if upper != null:
				global_basis = upper.global_basis
		else:
			global_position = carrier_node.global_position + attach_offset
		linear_velocity = Vector3.ZERO
		angular_velocity = Vector3.ZERO
	elif state == State.LOOSE:
		if is_grabbed():
			return
		loose_seconds += delta
		if loose_seconds >= Tuning.HEAD_RESET_SECONDS or global_position.y < Tuning.HEAD_OUT_OF_BOUNDS_Y:
			reset_to_drop()

func mark_landed() -> void:
	if state == State.DROPPING:
		state = State.LOOSE
		loose_seconds = 0.0
		landed.emit()

func attach_to_carrier(new_carrier_id: String, new_carrier_node: Node3D) -> void:
	if state == State.WORN:
		return
	if new_carrier_node.has_method("can_interact") and not new_carrier_node.can_interact():
		return
	release_all_grabbers()
	state = State.WORN
	remove_from_group("grabbable")
	add_to_group("worn")
	carrier_id = new_carrier_id
	carrier_node = new_carrier_node
	if carrier_node is CollisionObject3D:
		add_collision_exception_with(carrier_node)
	var carrier_rig := carrier_node.get_node_or_null("PhysicalRig")
	if carrier_rig != null and carrier_rig.get_upper_body() != null:
		add_collision_exception_with(carrier_rig.get_upper_body())
	freeze = true
	loose_seconds = 0.0
	worn.emit(carrier_id)

func detach_from_carrier(push_velocity: Vector3) -> void:
	var previous := carrier_id
	var can_resolve_drop := is_inside_tree() and is_instance_valid(carrier_node) and carrier_node.is_inside_tree()
	var previous_carrier_origin := global_position if is_inside_tree() else Vector3.ZERO
	if can_resolve_drop:
		previous_carrier_origin = carrier_node.global_position
	var previous_rig: Node = carrier_node.get_node_or_null("PhysicalRig") if is_instance_valid(carrier_node) else null
	var previous_carrier_rid: RID = carrier_node.get_rid() if carrier_node is CollisionObject3D else RID()
	var previous_upper_rid: RID = previous_rig.get_upper_body().get_rid() if previous_rig != null and previous_rig.get_upper_body() != null else RID()
	if carrier_node is CollisionObject3D:
		remove_collision_exception_with(carrier_node)
	if previous_rig != null and previous_rig.get_upper_body() != null:
		remove_collision_exception_with(previous_rig.get_upper_body())
	state = State.LOOSE
	remove_from_group("worn")
	add_to_group("grabbable")
	carrier_id = ""
	carrier_node = null
	var safe_push_velocity := push_velocity
	if can_resolve_drop:
		var drop_origin_position := global_position
		var safe_drop_position := _find_safe_drop_position(drop_origin_position, push_velocity, [previous_carrier_rid, previous_upper_rid], previous_carrier_origin)
		var interior_offset := safe_drop_position - drop_origin_position
		var horizontal_interior_offset := interior_offset
		horizontal_interior_offset.y = 0.0
		if horizontal_interior_offset.length_squared() > 0.0001:
			safe_push_velocity.x = 0.0
			safe_push_velocity.z = 0.0
		global_position = safe_drop_position
	freeze = false
	linear_velocity = safe_push_velocity.limit_length(Tuning.HEAD_MAX_ROLL_SPEED)
	loose_seconds = 0.0
	loosened.emit(previous)

func _find_safe_drop_position(origin: Vector3, preferred_velocity: Vector3, excluded: Array[RID], reference_origin: Vector3) -> Vector3:
	var shape_node := get_node_or_null("CollisionShape3D") as CollisionShape3D
	if shape_node == null or shape_node.shape == null or get_world_3d() == null:
		return origin
	var query_shape: Shape3D = shape_node.shape
	if shape_node.shape is SphereShape3D:
		var clearance_shape := SphereShape3D.new()
		clearance_shape.radius = (shape_node.shape as SphereShape3D).radius + 0.12
		query_shape = clearance_shape
	var preferred := preferred_velocity
	preferred.y = 0.0
	preferred = preferred.normalized() if preferred.length_squared() > 0.0001 else Vector3.ZERO
	var directions: Array[Vector3] = [
		-preferred, Vector3.BACK, Vector3.FORWARD, Vector3.LEFT, Vector3.RIGHT,
		(Vector3.BACK + Vector3.LEFT).normalized(), (Vector3.BACK + Vector3.RIGHT).normalized(),
		(Vector3.FORWARD + Vector3.LEFT).normalized(), (Vector3.FORWARD + Vector3.RIGHT).normalized()
	]
	# At a boxed-in corner the nearest free space can be above a crate.
	for direction in directions.duplicate():
		if direction != Vector3.ZERO:
			directions.append((direction + Vector3.UP).normalized())
	var distances := [0.0, 0.35, 0.75, 1.15, 1.8, 2.4, 3.4]
	var path_exclusions: Array[RID] = [get_rid()]
	path_exclusions.append_array(excluded)
	# Loose heads can obstruct a landing spot but do not form an arena wall.
	for animal in get_tree().get_nodes_in_group("animal_heads"):
		path_exclusions.append(animal.get_rid())
	for direction in directions:
		for distance in distances:
			var candidate: Vector3 = origin + direction * distance + Vector3.UP * (0.18 if distance == 0.0 else 0.0)
			var query := PhysicsShapeQueryParameters3D.new()
			query.shape = query_shape
			query.transform = Transform3D(Basis.IDENTITY, candidate)
			query.collision_mask = collision_mask
			query.exclude = [get_rid()] + excluded
			if not get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
				continue
			var path_query := PhysicsRayQueryParameters3D.create(reference_origin, candidate)
			path_query.collision_mask = collision_mask
			path_query.exclude = path_exclusions
			var path_hit := get_world_3d().direct_space_state.intersect_ray(path_query)
			if not path_hit.is_empty():
				continue
			return candidate
	return origin

func reset_to_drop() -> void:
	if carrier_node is CollisionObject3D:
		remove_collision_exception_with(carrier_node)
	var previous_rig: Node = carrier_node.get_node_or_null("PhysicalRig") if is_instance_valid(carrier_node) else null
	if previous_rig != null and previous_rig.get_upper_body() != null:
		remove_collision_exception_with(previous_rig.get_upper_body())
	release_all_grabbers()
	state = State.DROPPING
	remove_from_group("worn")
	add_to_group("grabbable")
	carrier_id = ""
	carrier_node = null
	freeze = false
	global_position = drop_origin
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	loose_seconds = 0.0
	reset_to_center.emit()

func can_pick_up(actor: Node3D) -> bool:
	return (not actor.has_method("can_interact") or actor.can_interact()) and can_be_grabbed() and not is_grabbed() and global_position.distance_to(actor.global_position) <= Tuning.HEAD_PICKUP_RADIUS

func request_bot_pickup(actor: CharacterActor) -> void:
	if not actor.is_bot or not can_pick_up(actor):
		return
	if _bot_pickups.is_empty():
		_resolve_bot_pickups.call_deferred()
	# Measure on approach, before an early-running brain can get an extra movement step.
	_bot_pickups[actor] = global_position.distance_squared_to(actor.global_position)

func _resolve_bot_pickups() -> void:
	var nearest := INF
	var tied: Array[CharacterActor] = []
	for actor in _bot_pickups:
		# A human may have grabbed the head or taken over this seat during the frame.
		if not is_instance_valid(actor) or not actor.is_bot or not can_pick_up(actor):
			continue
		var distance := _bot_pickups[actor]
		if distance < nearest:
			nearest = distance
			tied.clear()
		if distance == nearest:
			tied.append(actor)
	_bot_pickups.clear()
	if tied.is_empty():
		return
	tied.sort_custom(func(a, b): return a.participant_id < b.participant_id)
	var winner: CharacterActor = tied.pick_random() if tied.size() > 1 else tied[0]
	attach_to_carrier(winner.participant_id, winner)

func can_be_grabbed() -> bool:
	return state == State.LOOSE and not has_meta("held_by_crab")

func shell_radius() -> float:
	return (($CollisionShape3D as CollisionShape3D).shape as SphereShape3D).radius

func is_grabbed() -> bool:
	if has_meta("held_by_crab"):
		return true
	if not is_inside_tree():
		return false
	var talon_holder: Variant = get_meta("talon_holder") if has_meta("talon_holder") else null
	if is_instance_valid(talon_holder) and talon_holder.has_method("is_carrying") and talon_holder.is_carrying(self):
		return true
	for grabber in get_tree().get_nodes_in_group("hand_grabbers"):
		if grabber != null and grabber.has_method("is_holding") and grabber.is_holding(self):
			return true
	return false

func release_all_grabbers() -> void:
	if not is_inside_tree():
		return
	var talon_holder: Variant = get_meta("talon_holder") if has_meta("talon_holder") else null
	if is_instance_valid(talon_holder) and talon_holder.has_method("release_carry"):
		talon_holder.release_carry()
	for grabber in get_tree().get_nodes_in_group("hand_grabbers"):
		if grabber != null and grabber.has_method("is_holding") and grabber.is_holding(self):
			grabber.release()
