class_name RoyalBowling
extends Node3D

const HeadScene := preload("res://scenes/AnimalHead.tscn")
const GuardVisual := preload("res://scenes/bowling/GuardVisual.tscn")
const LANE_ORIGIN := Vector3(0, 0.32, 34)
const PIN_X := 23.0
const RACK_PIN_SPACING := 1.5
const RACK_ROW_SPACING := RACK_PIN_SPACING * 0.8660254
const RACK_ROWS := 4
const ROWS := [-4.0, 0.0, 4.0]
const RESTOCK_SECONDS := 3.0
const RESET_SECONDS := 2.0
const MIN_ROLL_SPEED := 1.5

@onready var game := get_parent()
@onready var rules: MatchController = $"../MatchController"
var _pins: Array[RigidBody3D] = []
var _reset_at := INF
var _elapsed := 0.0
var _next_restock := RESTOCK_SECONDS
var _species_index := 0

func _ready() -> void:
	# Keep the square as the backdrop, with the townhouses beyond the guard lines.
	var arena := game.get_node("Arena")
	var square := arena.get_node("RevolutionSquareArt")
	for wall in ["LeftWall", "RightWall", "FrontLeftWall", "FrontRightWall", "ApronLeftWall", "ApronRightWall"]:
		arena.get_node(wall).free()
	for prop in ["Cart", "InteractivePostLower", "EaglePlatformA", "EaglePlatformB"]:
		square.get_node(prop).free()
	var visual := square.get_node("Visual")
	for prop in ["PROP_Cart", "SideWall_L", "SideWall_R", "FrontWingWall_L", "FrontWingWall_R"]:
		visual.get_node(prop).hide()
	square.widen_bowling_streets()
	for team in ["coral", "teal"]:
		for rack_row in RACK_ROWS:
			for pin_index in rack_row + 1:
				_create_guard(team, rack_row, pin_index)
	for row: float in ROWS:
		_spawn_head(_midfield(row))
	rules.match_finished.connect(_on_finished)

func get_heads() -> Array[AnimalHead]:
	var heads: Array[AnimalHead] = []
	for head: AnimalHead in get_tree().get_nodes_in_group("animal_heads"):
		if game.is_ancestor_of(head) and not head.is_queued_for_deletion():
			heads.append(head)
	return heads

func get_pins() -> Array[RigidBody3D]:
	return _pins.duplicate()

func get_rack_tip_x(team: String) -> float:
	return LANE_ORIGIN.x + (-1.0 if team == "coral" else 1.0) * PIN_X

func get_attack_target(team: String, from_position: Vector3) -> Vector3:
	var nearest := Vector3.INF
	var distance := INF
	for pin in _pins:
		if pin.get_meta("team_id") == team or pin.get_meta("knocked") or pin.collision_layer == 0:
			continue
		var offset := from_position.distance_squared_to(pin.position)
		if offset < distance:
			nearest = pin.position
			distance = offset
	return nearest

func _physics_process(delta: float) -> void:
	if rules._finished:
		return
	_elapsed += delta
	var heads := get_heads()
	for head in heads:
		# A head knocked off a character enters through the normal match code.
		if not head.has_meta("bowling_speed"):
			_prepare_ball(head)
		var speed := Vector2(head.linear_velocity.x, head.linear_velocity.z).length()
		head.set_meta("bowling_speed", speed)
		var held := is_ball_held(head)
		if held or speed < MIN_ROLL_SPEED:
			head.remove_meta("bowling_striker")
		if held:
			continue
		for actor: CharacterActor in game.actors:
			if actor.is_lunging():
				_try_strike(actor, head)
	if _elapsed + 0.000001 >= _reset_at:
		_reset_all_pins()
	_release_blocked_pins()
	if _elapsed >= _next_restock:
		_next_restock = _elapsed + RESTOCK_SECONDS
		_restock(heads)

func _try_strike(actor: CharacterActor, head: AnimalHead) -> void:
	# Use the actual ball contact, including the diving puppet's physical limbs.
	var touching := false
	for body in head.get_colliding_bodies():
		if body == actor or actor.is_ancestor_of(body):
			touching = true
			break
	if not touching or not actor.begin_lunge_contact(head):
		return
	var travel := actor.pre_move_velocity()
	travel.y = 0.0
	if travel.length_squared() < 0.01:
		travel = -actor.global_basis.z
	var shot := travel.normalized() * clampf(travel.length(), 10.0, 17.0)
	var horizontal := Vector3(head.linear_velocity.x, 0, head.linear_velocity.z)
	head.apply_central_impulse((shot - horizontal) * head.mass)
	var radius: float = head.get_node("CollisionShape3D").shape.radius
	head.angular_velocity = Vector3.UP.cross(shot) / radius
	head.set_meta("bowling_striker", actor.participant_id)
	game.impact_confirmed.emit(actor, head, shot.length())

func is_ball_held(head: AnimalHead) -> bool:
	if head.has_meta("held_by_crab") or head.has_meta("talon_holder"):
		return true
	for hand: HandGrabber in get_tree().get_nodes_in_group("hand_grabbers"):
		if hand.is_holding(head):
			return true
	return false

func _midfield(row: float) -> Vector3:
	return LANE_ORIGIN + Vector3(0, 0.86, row)

func _spawn_head(at: Vector3) -> void:
	var ball: AnimalHead = HeadScene.instantiate()
	ball.species = CharacterLoadout.SPECIES[_species_index % CharacterLoadout.SPECIES.size()]
	_species_index += 1
	add_child(ball)
	ball.set_visual(game.get_node("Player/CatVisual").get_head_mesh_for_species(ball.species))
	ball.global_position = at
	ball.drop_origin = at
	_prepare_ball(ball)

func _prepare_ball(head: AnimalHead) -> void:
	var visual := head.get_node("Visual") as MeshInstance3D
	var collider := head.get_node("CollisionShape3D") as CollisionShape3D
	var bounds := visual.mesh.get_aabb().size
	var sphere := SphereShape3D.new()
	sphere.radius = minf(bounds.x, minf(bounds.y, bounds.z)) * 0.5
	collider.position = Vector3.ZERO
	collider.shape = sphere
	head.continuous_cd = true
	head.collision_mask |= 2
	head.contact_monitor = true
	head.max_contacts_reported = 12
	head.body_entered.connect(_on_ball_contact.bind(head))
	head.set_meta("bowling_speed", 0.0)

func _restock(heads: Array[AnimalHead]) -> void:
	var loose := 0
	var stray: AnimalHead
	for head in heads:
		if not is_ball_held(head):
			loose += 1
			var offset := head.global_position - LANE_ORIGIN
			var at_rail := absf(offset.z) > 7.35 or absf(offset.x) > 24.3
			if absf(offset.z) > 10.0 or absf(offset.x) > 28.5 or (at_rail and head.linear_velocity.length() < 0.55):
				stray = head
	if stray == null and (loose >= ROWS.size() or game.get_node("AnimalHeadSpawner").count_animal_heads() >= 8):
		return
	var space := get_world_3d().direct_space_state
	var clearance := SphereShape3D.new()
	clearance.radius = 0.8
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = clearance
	for row: float in ROWS:
		var spot := _midfield(row)
		query.transform.origin = spot
		if not space.intersect_shape(query, 1).is_empty():
			continue
		if stray != null:
			stray.remove_meta("bowling_striker")
			stray.drop_origin = spot
			stray.recover_from_out_of_bounds()
		else:
			_spawn_head(spot)
		return

func _create_guard(team: String, rack_row: int, pin_index: int) -> void:
	var pin := RigidBody3D.new()
	pin.name = "%sGuard%d" % [team.capitalize(), _pins.size() + 1]
	var side := -1.0 if team == "coral" else 1.0
	var row_x := PIN_X + float(rack_row) * RACK_ROW_SPACING
	var row_z := (float(pin_index) - float(rack_row) * 0.5) * RACK_PIN_SPACING
	pin.position = LANE_ORIGIN + Vector3(side * row_x, 0.92, row_z)
	pin.rotation.y = -PI / 2.0 if team == "coral" else PI / 2.0
	pin.freeze = true
	pin.mass = 1.4
	var collider := CollisionShape3D.new()
	collider.name = "CollisionShape3D"
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.66, 1.8, 0.59)
	collider.shape = shape
	pin.add_child(collider)
	var visual := GuardVisual.instantiate()
	pin.add_child(visual)
	visual.configure(team)
	add_child(pin)
	pin.set_meta("team_id", team)
	pin.set_meta("standing_pose", pin.global_transform)
	pin.set_meta("knocked", false)
	pin.contact_monitor = true
	pin.max_contacts_reported = 8
	pin.body_entered.connect(_on_pin_contact.bind(pin))
	_pins.append(pin)

func _on_ball_contact(body: Node, head: AnimalHead) -> void:
	if rules._finished or not body is RigidBody3D or not _pins.has(body) or head.is_queued_for_deletion():
		return
	var pin := body as RigidBody3D
	if is_ball_held(head):
		return
	var speed := Vector2(head.linear_velocity.x, head.linear_velocity.z).length()
	var radius: float = head.get_node("CollisionShape3D").shape.radius
	if maxf(speed, head.get_meta("bowling_speed")) < MIN_ROLL_SPEED or head.global_position.y > LANE_ORIGIN.y + radius + 0.38:
		return
	_knock_guard(pin, head.global_position, head.get_meta("bowling_striker", ""))

func _on_pin_contact(body: Node, source: RigidBody3D) -> void:
	if rules._finished or not body is RigidBody3D or not _pins.has(body) or not source.get_meta("knocked", false):
		return
	var target := body as RigidBody3D
	var impact_speed := source.linear_velocity.length() + source.angular_velocity.length() * 0.5
	if impact_speed < 0.35:
		return
	_knock_guard(target, source.global_position, source.get_meta("bowling_striker"))

func _knock_guard(pin: RigidBody3D, impact_from: Vector3, striker_id: String) -> void:
	if pin.get_meta("knocked") or pin.collision_layer == 0:
		return
	pin.set_meta("knocked", true)
	pin.set_meta("bowling_striker", striker_id)
	_reset_at = _elapsed + RESET_SECONDS
	_tip_guard.call_deferred(pin, impact_from)
	rules.award_bowling_pin(pin.get_meta("team_id"), striker_id)

func _tip_guard(pin: RigidBody3D, ball_position: Vector3) -> void:
	var direction := pin.global_position - ball_position
	direction.y = 0.0
	if direction.is_zero_approx():
		direction = Vector3.RIGHT if pin.position.x > 0.0 else Vector3.LEFT
	pin.freeze = false
	pin.apply_impulse(direction.normalized() * 3.8, Vector3.UP * 0.7)

func _guard_space_clear(pin: RigidBody3D) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = pin.get_node("CollisionShape3D").shape
	query.transform = pin.get_meta("standing_pose")
	query.exclude = [pin.get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()

func _reset_all_pins() -> void:
	_reset_at = INF
	for pin: RigidBody3D in _pins:
		if not pin.get_meta("knocked"):
			continue
		pin.collision_layer = 0
		pin.collision_mask = 0
		pin.freeze = true
		pin.global_transform = pin.get_meta("standing_pose")
		pin.linear_velocity = Vector3.ZERO
		pin.angular_velocity = Vector3.ZERO
		pin.set_meta("knocked", false)
		pin.remove_meta("bowling_striker")

func _release_blocked_pins() -> void:
	for pin: RigidBody3D in _pins:
		if pin.collision_layer != 0 or not _guard_space_clear(pin):
			continue
		pin.collision_layer = 1
		pin.collision_mask = 1

func _on_finished(_result: Dictionary) -> void:
	set_physics_process(false)
	for ball in get_heads():
		ball.freeze = true
