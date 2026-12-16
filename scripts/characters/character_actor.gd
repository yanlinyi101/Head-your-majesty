class_name CharacterActor
extends CharacterBody3D

signal lunge_hit(attacker: CharacterActor, target: CharacterActor, impact: float)
signal lunge_started(actor: CharacterActor)
signal lunge_blocked(actor: CharacterActor)
signal severe_fall(actor: CharacterActor)

enum ActionState { STANDING, DIVING, FALLEN, GETTING_UP }

const Tuning := preload("res://scripts/util/tuning.gd")
const CharacterAbilitiesScript := preload("res://scripts/characters/character_abilities.gd")

@export var participant_id := "actor"
@export var is_bot := false
@export var team_id := ""

var desired_direction := Vector3.ZERO
var wants_jump := false
var wants_lunge := false
var is_carrier := false
var falling_from_lunge := false
var stability_multiplier := 1.0
var action_state := ActionState.STANDING
var _locked_lunge_direction := Vector3.ZERO
var _action_time := 0.0
var _fall_elapsed := 0.0
var _fall_tilt_progress := 1.0
var _fall_tilt_start := 0.0
var _yaw := 0.0
var _external_fall_signaled := false
var _lunge_targets: Dictionary = {}
var _gameplay_enabled := true
var _airborne_time := 0.0
var _air_lunge_used := false
var _wall_kick_contact_used := false
var _wall_kick_cooldown := 0.0
var _jump_held := false
var _eagle_air_active := false
var _eagle_air_pitch := 0.0
var _eagle_pitch_velocity := 0.0
var _eagle_landing := false
var _eagle_yaw_settling := false
var _pre_move_velocity := Vector3.ZERO

var _lunge_time_remaining := 0.0
var _lunge_cooldown_remaining := 0.0
var _fall_knockoff_cooldown := 0.0
var _skip_physics_step := false
var _bowling_roll_active := false
var _bowling_roll_game: Node
var _bowling_roll_direction := Vector3.ZERO
var _bowling_roll_start := Vector3.ZERO
var _bowling_roll_distance := 0.0
var _bowling_roll_speed := 8.0
var _bowling_roll_angle := 0.0
var _get_up_start := Basis.IDENTITY
var _bowling_roll_hit_targets: Dictionary = {}
var abilities: Node
var _flight_direction := Vector3.ZERO

func _ready() -> void:
	abilities = Node.new()
	abilities.name = "Abilities"
	abilities.set_script(CharacterAbilitiesScript)
	abilities.setup(self)
	add_child(abilities)

func _physics_process(delta: float) -> void:
	if _skip_physics_step:
		_skip_physics_step = false
		return
	abilities.begin_physics_step(delta)
	if has_meta("held_by_crab"):
		velocity = Vector3.ZERO
		wants_lunge = false
		wants_jump = false
		return
	if _bowling_roll_active:
		_physics_process_bowling_roll(delta)
		return
	_lunge_cooldown_remaining = maxf(0.0, _lunge_cooldown_remaining - delta)
	_fall_knockoff_cooldown = maxf(0.0, _fall_knockoff_cooldown - delta)
	_wall_kick_cooldown = maxf(0.0, _wall_kick_cooldown - delta)
	if is_on_floor():
		_airborne_time = 0.0
		_air_lunge_used = false
		_wall_kick_contact_used = false
	else:
		_airborne_time += delta
		if not is_on_wall():
			_wall_kick_contact_used = false
	var gliding := _apply_glide(delta) if _jump_held else false
	var eagle_flight: bool = abilities.is_eagle_flight_active() and action_state == ActionState.STANDING
	if not eagle_flight:
		_apply_gravity(delta)
	_update_action(delta)
	var controlled_direction := Vector3.ZERO
	var controlled_speed := 0.0
	if action_state == ActionState.STANDING:
		var walk_speed := Tuning.BOT_MOVE_SPEED if is_bot else Tuning.PLAYER_MOVE_SPEED
		walk_speed *= abilities.walk_speed_multiplier()
		if is_carrier:
			walk_speed *= Tuning.CARRIER_SPEED_MULTIPLIER
		var movement_overridden := _call_part_movement_override(delta)
		if not movement_overridden:
			_apply_movement(delta, walk_speed)
		_apply_jump()
		_apply_lunge(delta)
		if eagle_flight and action_state == ActionState.STANDING:
			velocity = abilities.get_flight_velocity(delta)
			controlled_direction = velocity.normalized()
			controlled_speed = velocity.length()
		elif action_state == ActionState.DIVING and is_lunging():
			controlled_direction = _locked_lunge_direction
			controlled_speed = Tuning.LUNGE_FORCE
		elif desired_direction.length() > 0.01:
			controlled_direction = desired_direction
			controlled_speed = walk_speed
	else:
		wants_jump = false
		wants_lunge = false
		if action_state == ActionState.DIVING:
			_lunge_time_remaining = maxf(0.0, _lunge_time_remaining - delta)
			var dive_progress := clampf(1.0 - _lunge_time_remaining / Tuning.LUNGE_DURATION, 0.0, 1.0)
			basis = Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, -Tuning.LUNGE_TILT * dive_progress)
			if _lunge_time_remaining > 0.0:
				velocity.x = _locked_lunge_direction.x * Tuning.LUNGE_FORCE
				velocity.z = _locked_lunge_direction.z * Tuning.LUNGE_FORCE
			else:
				velocity.x = move_toward(velocity.x, 0.0, Tuning.PLAYER_ACCELERATION * delta * 3.0)
				velocity.z = move_toward(velocity.z, 0.0, Tuning.PLAYER_ACCELERATION * delta * 3.0)
		elif action_state == ActionState.FALLEN or action_state == ActionState.GETTING_UP:
			velocity.x = move_toward(velocity.x, 0.0, Tuning.PLAYER_ACCELERATION * delta * 1.25)
			velocity.z = move_toward(velocity.z, 0.0, Tuning.PLAYER_ACCELERATION * delta * 1.25)
		if action_state == ActionState.DIVING and is_lunging():
			controlled_direction = _locked_lunge_direction
			controlled_speed = Tuning.LUNGE_FORCE
	_update_eagle_air_pose(delta, gliding, eagle_flight)
	var hook := _get_surface_hook()
	_apply_hook_radial_constraint(hook)
	_detect_severe_fall()
	if eagle_flight:
		_limit_eagle_flight_at_wall(delta)
	_apply_incoming_grab_forces(delta)
	var start_position: Vector3 = global_position
	_pre_move_velocity = velocity
	move_and_slide()
	abilities.ram_crab.after_move()
	_apply_hook_radial_constraint(hook)
	if is_on_floor():
		abilities.clear_eagle_dive()
	if _eagle_air_active and is_on_floor():
		if _has_eagle_hind():
			if absf(_eagle_air_pitch) < 0.01:
				_finish_eagle_landing()
			else:
				# Unexpected edge contact must not snap a still-pitched body upright.
				action_state = ActionState.STANDING
				_action_time = 0.0
				_lunge_time_remaining = 0.0
		else:
			_enter_fallen()
	elif action_state == ActionState.DIVING and is_on_floor() and _action_time <= 0.0:
		_enter_fallen()
	elif action_state == ActionState.STANDING and is_on_floor() and _pre_move_velocity.y < -12.0:
		_enter_fallen()
	elif action_state == ActionState.FALLEN:
		if _is_action_grounded() and Vector2(velocity.x, velocity.z).length() <= Tuning.FALLEN_STABLE_SPEED:
			_fall_elapsed += delta
			if _fall_elapsed >= abilities.frog.stable_fall_seconds():
				_get_up_start = basis
				action_state = ActionState.GETTING_UP
				_action_time = 0.0
		else:
			_fall_elapsed = 0.0
	elif action_state == ActionState.GETTING_UP:
		_action_time += delta
		if _action_time >= Tuning.GETTING_UP_SECONDS:
			action_state = ActionState.STANDING
			basis = Basis(Vector3.UP, _yaw)
			velocity.y = 0.0
			_external_fall_signaled = false
	abilities.frog.after_move()
	var walking_with_hook := hook != null and can_act() and not eagle_flight
	abilities.finish_physics_step(delta, start_position, controlled_direction, controlled_speed, walking_with_hook)

func _limit_eagle_flight_at_wall(delta: float) -> void:
	var rig := get_node_or_null("PhysicalRig") as PhysicalRig
	if rig == null:
		return
	var upper := rig.get_upper_body()
	var contact := KinematicCollision3D.new()
	# The horizontal chest reaches a wall before the pelvis movement capsule.
	# Sweep from the supported waist position, including the rigid body's one-step lag.
	var waist := get_node("PhysicalRig/WaistJoint") as PinJoint3D
	var supported_pose := upper.global_transform
	supported_pose.origin += global_transform * PhysicsServer3D.pin_joint_get_local_a(waist.get_rid()) - upper.global_transform * PhysicsServer3D.pin_joint_get_local_b(waist.get_rid())
	if not upper.test_move(supported_pose, velocity * delta, contact):
		return
	var normal := contact.get_normal()
	if absf(normal.y) > 0.5:
		return
	var impact := -velocity.dot(normal)
	velocity = contact.get_travel() / delta
	if impact > Tuning.PLAYER_MOVE_SPEED * 1.5:
		velocity = velocity.slide(normal)
		_enter_fallen()

func set_move_direction(world_direction: Vector3) -> void:
	desired_direction = world_direction
	desired_direction.y = 0.0
	desired_direction = desired_direction.normalized()

func request_jump() -> void:
	if can_act():
		if abilities.frog.request_jump():
			return
		wants_jump = true

func set_jump_held(held: bool) -> void:
	_jump_held = held
	var rig := get_node_or_null("PhysicalRig")
	if not held and rig != null and rig.has_method("set_gliding"):
		rig.set_gliding(false)

func request_animal_dive() -> bool:
	if abilities.is_eagle_flight_active():
		return abilities.toggle_eagle_dive()
	# Ordinary Eagle-head dives were retired; keep this entry point for old
	# controllers, while normal lunge remains available through request_lunge().
	return false

func request_lunge() -> void:
	if not can_act():
		return
	if _both_hands_occupied():
		lunge_blocked.emit(self)
		return
	wants_lunge = true

func request_ultra() -> bool:
	return abilities.request_ultra()

func request_head_grab() -> bool:
	return abilities.request_head_grab()

func add_rune_energy(amount: float) -> bool:
	return abilities.add_rune_energy(amount)

func is_ultra_active() -> bool:
	return abilities.is_active()

func has_stored_ultra() -> bool:
	return abilities.has_stored_ultra()

func get_ultra_energy() -> float:
	return abilities.get_energy()

func set_flight_direction(direction: Vector3) -> void:
	_flight_direction = direction.normalized() if direction.length_squared() > 0.0001 else Vector3.ZERO
	abilities.set_flight_direction(_flight_direction)

func can_act() -> bool:
	return _gameplay_enabled and action_state == ActionState.STANDING and not has_meta("photo_frozen") and not abilities.ram_crab.blocks_actions()

func can_interact() -> bool:
	return can_act()

func disable_actions() -> void:
	_release_incoming_grabs()
	var frozen_basis := basis
	_pre_move_velocity = Vector3.ZERO
	_gameplay_enabled = false
	set_jump_held(false)
	_clear_eagle_air_pose()
	basis = frozen_basis
	abilities.freeze_actions()
	set_physics_process(false)
	wants_jump = false
	wants_lunge = false
	_air_lunge_used = false
	desired_direction = Vector3.ZERO
	_lunge_time_remaining = 0.0
	velocity.x = 0.0
	velocity.z = 0.0
	velocity.y = 0.0
	clear_lunge_contacts()
	var rig := get_node_or_null("PhysicalRig")
	if rig != null and rig.has_method("freeze_limb_bodies"):
		rig.freeze_limb_bodies()

func set_facing_yaw(yaw: float) -> void:
	if abilities != null and abilities.ram_crab.ultra_species == "ram":
		return
	if action_state == ActionState.STANDING:
		if abilities.is_eagle_flight_active() or is_eagle_air_pose_active():
			_eagle_yaw_settling = true
		if _eagle_yaw_settling:
			_yaw = rotate_toward(_yaw, yaw, CharacterAbilitiesScript.EAGLE_DIVE_TURN_SPEED * get_physics_process_delta_time())
			_eagle_yaw_settling = absf(angle_difference(_yaw, yaw)) > 0.001
		else:
			_yaw = yaw
		basis = Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, _eagle_air_pitch)

func begin_lunge_contact(target: Node3D) -> bool:
	var id := target.get_instance_id()
	if _lunge_targets.has(id):
		return false
	_lunge_targets[id] = true
	return true

func clear_lunge_contacts() -> void:
	_lunge_targets.clear()

func action_progress() -> float:
	return clampf(_action_time / Tuning.GETTING_UP_SECONDS, 0.0, 1.0)

func set_carrier_enabled(enabled: bool) -> void:
	is_carrier = enabled
	stability_multiplier = Tuning.CARRIER_STABILITY_MULTIPLIER if enabled else 1.0
	abilities.set_crowned(enabled)
	if enabled:
		set_jump_held(false)
		if _eagle_air_active:
			_clear_eagle_air_pose()
			basis = Basis(Vector3.UP, _yaw)

func reset_from_out_of_bounds(spawn_position: Vector3) -> void:
	_restore_bowling_collision_pose()
	_bowling_roll_active = false
	_bowling_roll_game = null
	_bowling_roll_hit_targets.clear()
	_release_incoming_grabs()
	abilities.reset_motion()
	global_position = spawn_position
	velocity = Vector3.ZERO
	_pre_move_velocity = Vector3.ZERO
	desired_direction = Vector3.ZERO
	wants_jump = false
	wants_lunge = false
	_lunge_time_remaining = 0.0
	_lunge_cooldown_remaining = 0.0
	_fall_knockoff_cooldown = 0.0
	_airborne_time = 0.0
	_air_lunge_used = false
	_wall_kick_contact_used = false
	_wall_kick_cooldown = 0.0
	_clear_eagle_air_pose()
	set_jump_held(false)
	action_state = ActionState.STANDING
	_action_time = 0.0
	_fall_elapsed = 0.0
	_lunge_targets.clear()
	_external_fall_signaled = false
	_gameplay_enabled = true
	basis = Basis(Vector3.UP, _yaw)
	var rig := get_node_or_null("PhysicalRig")
	if rig != null:
		rig.reset_pose()
	_skip_physics_step = true

func receive_lunge(attacker: CharacterActor, impact: float) -> void:
	abilities.mark_external_motion()
	var should_fall := impact >= Tuning.KNOCKDOWN_IMPACT_THRESHOLD * stability_multiplier
	var away := global_position - attacker.global_position
	away.y = 0.0
	if away.length() < 0.01:
		away = -global_transform.basis.z
	velocity += away.normalized() * impact
	if should_fall:
		_fall_elapsed = 0.0
	if should_fall and (action_state == ActionState.STANDING or action_state == ActionState.DIVING or action_state == ActionState.GETTING_UP):
		falling_from_lunge = true
		_enter_fallen()
	lunge_hit.emit(attacker, self, impact)
	falling_from_lunge = false

func begin_bowling_roll(game: Node, direction: Vector3, distance: float = 6.0) -> bool:
	if _bowling_roll_active:
		return false
	var horizontal := direction
	horizontal.y = 0.0
	if horizontal.length_squared() < 0.0001:
		return false
	_bowling_roll_game = game
	_bowling_roll_direction = horizontal.normalized()
	_bowling_roll_start = global_position
	_bowling_roll_distance = maxf(0.1, distance)
	_bowling_roll_angle = 0.0
	_bowling_roll_hit_targets.clear()
	_bowling_roll_active = true
	velocity = _bowling_roll_direction * _bowling_roll_speed
	_action_time = 0.0
	_fall_elapsed = 0.0
	_external_fall_signaled = true
	_clear_eagle_air_pose()
	set_jump_held(false)
	wants_jump = false
	wants_lunge = false
	_yaw = atan2(-_bowling_roll_direction.x, -_bowling_roll_direction.z)
	_fall_tilt_progress = 1.0
	action_state = ActionState.FALLEN
	basis = _bowling_roll_basis()
	_set_bowling_collision_pose()
	var rig := get_node_or_null("PhysicalRig")
	if rig != null and rig.has_method("release_all_hands"):
		rig.release_all_hands()
	return true

func is_bowling_roll_active() -> bool:
	return _bowling_roll_active

func bowling_roll_direction() -> Vector3:
	return _bowling_roll_direction

func _physics_process_bowling_roll(delta: float) -> void:
	wants_jump = false
	wants_lunge = false
	_action_time += delta
	_apply_gravity(delta)
	_pre_move_velocity = velocity
	var before := global_position
	move_and_slide()
	var travelled := (global_position - _bowling_roll_start).dot(_bowling_roll_direction)
	_bowling_roll_angle += maxf(0.0, (global_position - before).dot(_bowling_roll_direction)) / 0.55
	basis = _bowling_roll_basis()
	_set_bowling_collision_pose()
	for collision_index in get_slide_collision_count():
		var collision := get_slide_collision(collision_index)
		var other := collision.get_collider() as CharacterActor
		if other == null or other == self:
			continue
		var id := other.get_instance_id()
		if _bowling_roll_hit_targets.has(id):
			continue
		var contact_normal := collision.get_normal()
		var impact := maxf(0.0, (_pre_move_velocity - other.pre_move_velocity()).dot(-contact_normal))
		_bowling_roll_hit_targets[id] = true
		var threshold := Tuning.KNOCKDOWN_IMPACT_THRESHOLD * other.stability_multiplier
		if impact >= threshold:
			other.receive_lunge(self, impact)
			if is_instance_valid(_bowling_roll_game):
				if other.is_carrier and _bowling_roll_game.has_method("_drop_head"):
					_bowling_roll_game.call("_drop_head", other, _pre_move_velocity)
				elif str(other.get_node("Loadout").get_part("head")) != "" and _bowling_roll_game.has_method("_drop_equipped_animal_head"):
					_bowling_roll_game.call("_drop_equipped_animal_head", other)
	var blocked := false
	for collision_index in get_slide_collision_count():
		var collision := get_slide_collision(collision_index)
		if _collision_belongs_to_actor(collision.get_collider()):
			continue
		var normal := collision.get_normal()
		if absf(normal.y) < 0.5 and _bowling_roll_direction.dot(-normal) > 0.15:
			blocked = true
			break
	if blocked:
		velocity = Vector3.ZERO
	else:
		velocity.x = _bowling_roll_direction.x * _bowling_roll_speed
		velocity.z = _bowling_roll_direction.z * _bowling_roll_speed
	if travelled >= _bowling_roll_distance - 0.02 or blocked or (before.distance_to(global_position) < 0.0001 and _action_time > 0.15):
		_finish_bowling_roll()
	abilities.finish_physics_step(delta, before, _bowling_roll_direction, _bowling_roll_speed if not blocked else 0.0, false)

func _collision_belongs_to_actor(body: Object) -> bool:
	var node := body as Node
	while node != null:
		if node is CharacterActor:
			return true
		node = node.get_parent()
	return false

func _bowling_roll_basis() -> Basis:
	var facing := Transform3D().looking_at(_bowling_roll_direction, Vector3.UP).basis
	# First lay the body on its side; then spin around its length axis. This
	# keeps the shoulders-to-hips silhouette horizontal throughout the roll.
	var lying := facing * Basis(Vector3.FORWARD, PI * 0.5)
	return lying * Basis(Vector3.UP, -_bowling_roll_angle)

func _finish_bowling_roll() -> void:
	if not _bowling_roll_active:
		return
	_bowling_roll_active = false
	velocity = Vector3.ZERO
	_restore_bowling_collision_pose()
	if is_instance_valid(_bowling_roll_game):
		var loadout := get_node_or_null("Loadout")
		if is_carrier and _bowling_roll_game.has_method("_drop_head"):
			_bowling_roll_game.call("_drop_head", self, Vector3.ZERO)
		elif loadout != null and str(loadout.get_part("head")) != "" and _bowling_roll_game.has_method("_drop_equipped_animal_head"):
			_bowling_roll_game.call("_drop_equipped_animal_head", self)
	_bowling_roll_game = null
	_get_up_start = basis
	action_state = ActionState.GETTING_UP
	_action_time = 0.0
	_fall_elapsed = 0.0

func _set_bowling_collision_pose() -> void:
	var body_shape := get_node_or_null("CollisionShape3D") as CollisionShape3D
	if body_shape == null:
		return
	var facing := Transform3D().looking_at(_bowling_roll_direction, Vector3.UP).basis
	var local_to_upright := (_bowling_roll_basis()).inverse() * facing
	body_shape.basis = local_to_upright
	body_shape.position = local_to_upright * Vector3(0.0, -0.45, 0.0)

func _restore_bowling_collision_pose() -> void:
	var body_shape := get_node_or_null("CollisionShape3D") as CollisionShape3D
	if body_shape == null:
		return
	body_shape.basis = Basis.IDENTITY
	body_shape.position = Vector3(0.0, -0.45, 0.0)

func _apply_gravity(delta: float) -> void:
	if not is_on_floor():
		velocity += get_gravity() * delta

func _apply_movement(delta: float, speed: float) -> void:
	var target_velocity := desired_direction * speed
	velocity.x = move_toward(velocity.x, target_velocity.x, Tuning.PLAYER_ACCELERATION * delta)
	velocity.z = move_toward(velocity.z, target_velocity.z, Tuning.PLAYER_ACCELERATION * delta)
	if is_bot and desired_direction.length() > 0.01:
		var target_basis := Transform3D().looking_at(-desired_direction, Vector3.UP).basis
		_yaw = lerp_angle(_yaw, atan2(-target_basis.z.x, -target_basis.z.z), clampf(Tuning.PLAYER_TURN_SPEED * delta, 0.0, 1.0))
		basis = Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, _eagle_air_pitch)

func _apply_jump() -> void:
	if wants_jump:
		if is_on_floor():
			velocity.y = Tuning.JUMP_VELOCITY * (1.15 if _has_cat_hind() else 1.0)
		elif _try_wall_kick():
			pass
		elif abilities.try_extra_jump():
			velocity.y = Tuning.JUMP_VELOCITY * (1.15 if _has_cat_hind() else 1.0)
	wants_jump = false

func _try_wall_kick() -> bool:
	if not _has_cat_hind() or not is_on_wall() or _wall_kick_contact_used or _wall_kick_cooldown > 0.0:
		return false
	var wall_normal := Vector3.ZERO
	for collision_index in get_slide_collision_count():
		var collision := get_slide_collision(collision_index)
		if absf(collision.get_normal().y) < 0.45:
			wall_normal = collision.get_normal()
			break
	if wall_normal.length_squared() < 0.01:
		return false
	wall_normal.y = 0.0
	wall_normal = wall_normal.normalized()
	velocity.x = wall_normal.x * 5.0
	velocity.z = wall_normal.z * 5.0
	velocity.y = Tuning.JUMP_VELOCITY * 1.35
	_wall_kick_contact_used = true
	_wall_kick_cooldown = 0.3
	return true

func _apply_glide(delta: float) -> bool:
	var wings := _eagle_fore_count()
	var gliding := action_state == ActionState.STANDING and not is_on_floor() and velocity.y < 0.0 and wings > 0
	if gliding and wings == 1:
		gliding = abilities.consume_single_wing_glide_time(delta)
		if gliding:
			velocity.y = maxf(velocity.y, -2.7)
	elif gliding and wings >= 2:
		velocity.y = maxf(velocity.y, -1.5)
	return gliding

func _apply_lunge(delta: float) -> void:
	var on_floor := is_on_floor()
	if _both_hands_occupied():
		wants_lunge = false
		return
	if wants_lunge and _lunge_cooldown_remaining <= 0.0 and (on_floor or not _air_lunge_used):
		action_state = ActionState.DIVING
		_locked_lunge_direction = Basis(Vector3.UP, _yaw) * Vector3.FORWARD
		_clear_eagle_air_pose()
		velocity.x = _locked_lunge_direction.x * Tuning.LUNGE_FORCE
		velocity.z = _locked_lunge_direction.z * Tuning.LUNGE_FORCE
		_lunge_targets.clear()
		_lunge_time_remaining = Tuning.LUNGE_DURATION
		_action_time = Tuning.LUNGE_DURATION
		if on_floor:
			velocity.y = maxf(velocity.y, Tuning.LUNGE_LIFT)
		_air_lunge_used = true
		_lunge_cooldown_remaining = Tuning.LUNGE_COOLDOWN
		lunge_started.emit(self)
	wants_lunge = false
	if _lunge_time_remaining > 0.0:
		_lunge_time_remaining -= delta
		_action_time = _lunge_time_remaining

func _both_hands_occupied() -> bool:
	var rig := get_node_or_null("PhysicalRig") as PhysicalRig
	if rig == null:
		return false
	var left := rig.get_node_or_null("LeftHandGrabber") as HandGrabber
	var right := rig.get_node_or_null("RightHandGrabber") as HandGrabber
	return (left != null and (is_instance_valid(left.held_body) or is_instance_valid(left.hooked_surface))) and (right != null and (is_instance_valid(right.held_body) or is_instance_valid(right.hooked_surface)))

func _apply_incoming_grab_forces(delta: float) -> void:
	if not _gameplay_enabled:
		return
	var pull_acceleration := Vector3.ZERO
	for grabber in get_tree().get_nodes_in_group("hand_grabbers"):
		if grabber.has_method("get_player_target_actor") and grabber.get_player_target_actor() == self:
			pull_acceleration += grabber.get_player_pull_acceleration(self)
	if pull_acceleration.length_squared() < 0.0001:
		return
	pull_acceleration = pull_acceleration.limit_length(42.0)
	var horizontal := Vector2(velocity.x, velocity.z) + Vector2(pull_acceleration.x, pull_acceleration.z) * delta
	horizontal = horizontal.limit_length(8.0)
	velocity.x = horizontal.x
	velocity.z = horizontal.y
	abilities.mark_external_motion()

func _release_incoming_grabs() -> void:
	for grabber in get_tree().get_nodes_in_group("hand_grabbers"):
		if grabber.has_method("get_player_target_actor") and grabber.get_player_target_actor() == self:
			grabber.release(true)

func _update_action(delta: float) -> void:
	if action_state == ActionState.DIVING:
		_action_time = maxf(0.0, _action_time - delta)
	elif action_state == ActionState.FALLEN:
		_fall_tilt_progress = minf(1.0, _fall_tilt_progress + delta / Tuning.FALL_TILT_RAMP_SECONDS)
		var fallen_angle := lerpf(_fall_tilt_start, -Tuning.FALLEN_TILT, _fall_tilt_progress)
		basis = Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, fallen_angle)
	elif action_state == ActionState.GETTING_UP:
		var t := clampf(_action_time / Tuning.GETTING_UP_SECONDS, 0.0, 1.0)
		basis = _get_up_start.slerp(Basis(Vector3.UP, _yaw), t)

func _is_action_grounded() -> bool:
	if is_on_floor():
		return true
	var body_shape := get_node_or_null("CollisionShape3D") as CollisionShape3D
	if body_shape == null or not body_shape.shape is CapsuleShape3D:
		return false
	var capsule := body_shape.shape as CapsuleShape3D
	var half_stem := maxf(0.0, capsule.height * 0.5 - capsule.radius)
	var vertical_projection := absf(global_basis.y.dot(Vector3.UP))
	var reach := capsule.radius + half_stem * vertical_projection + 0.2
	var ray_origin: Vector3 = body_shape.global_position
	var query := PhysicsRayQueryParameters3D.create(ray_origin, ray_origin - Vector3.UP * reach)
	query.exclude = [get_rid()]
	query.collision_mask = collision_mask
	return not get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func _enter_fallen() -> void:
	_release_incoming_grabs()
	abilities.clear_eagle_dive()
	if action_state == ActionState.FALLEN:
		return
	var was_active := action_state != ActionState.FALLEN
	var yaw_removed_basis := Basis(Vector3.UP, -_yaw) * global_basis
	_fall_tilt_start = atan2(-yaw_removed_basis.z.y, yaw_removed_basis.y.y)
	_fall_tilt_progress = 0.0
	action_state = ActionState.FALLEN
	_action_time = 0.0
	_fall_elapsed = 0.0
	_lunge_time_remaining = 0.0
	_clear_eagle_air_pose()
	set_jump_held(false)
	wants_jump = false
	wants_lunge = false
	var rig := get_node_or_null("PhysicalRig")
	if rig != null and rig.has_method("release_all_hands"):
		rig.release_all_hands()
	if was_active and not _external_fall_signaled:
		_external_fall_signaled = true
		severe_fall.emit(self)

func _detect_severe_fall() -> void:
	if _eagle_air_active or _fall_knockoff_cooldown > 0.0 or action_state != ActionState.STANDING:
		return
	var up_dot := global_transform.basis.y.normalized().dot(Vector3.UP)
	var tilt_threshold := Tuning.FALL_KNOCKOFF_TILT_DOT + (0.08 if is_carrier else 0.0)
	if up_dot < tilt_threshold:
		_fall_knockoff_cooldown = Tuning.FALL_KNOCKOFF_COOLDOWN
		_enter_fallen()

func is_lunging() -> bool:
	return _lunge_time_remaining > 0.0

func current_impact_strength() -> float:
	return Vector2(velocity.x, velocity.z).length()

func pre_move_velocity() -> Vector3:
	return _pre_move_velocity

func _get_loadout_part(slot: String) -> String:
	var loadout := get_node_or_null("Loadout")
	if loadout != null and loadout.has_method("get_part"):
		return str(loadout.get_part(slot))
	return ""

func _call_part_movement_override(delta: float) -> bool:
	if abilities.ram_crab.movement_override(delta, abilities.forward_held):
		return true
	return abilities.frog.movement_override()

func _has_cat_hind() -> bool:
	return _get_loadout_part("hind_left") == "cat" or _get_loadout_part("hind_right") == "cat"

func _has_eagle_hind() -> bool:
	return _get_loadout_part("hind_left") == "eagle" or _get_loadout_part("hind_right") == "eagle"

func _eagle_fore_count() -> int:
	var count := 0
	for slot in ["fore_left", "fore_right"]:
		if _get_loadout_part(slot) == "eagle":
			count += 1
	return count

func _finish_eagle_landing() -> void:
	_clear_eagle_air_pose()
	action_state = ActionState.STANDING
	_action_time = 0.0
	_lunge_time_remaining = 0.0
	velocity.y = 0.0
	basis = Basis(Vector3.UP, _yaw)

func is_eagle_air_pose_active() -> bool:
	return _eagle_air_active

func _clear_eagle_air_pose() -> void:
	_eagle_air_active = false
	_eagle_air_pitch = 0.0
	_eagle_pitch_velocity = 0.0
	_eagle_landing = false
	var rig := get_node_or_null("PhysicalRig")
	if rig != null:
		rig.set_gliding(false)

func _update_eagle_air_pose(delta: float, gliding: bool, eagle_flight: bool) -> void:
	var rig := get_node_or_null("PhysicalRig")
	if rig != null:
		rig.set_gliding(gliding or (eagle_flight and not is_on_floor()))
	if action_state != ActionState.STANDING:
		return
	if not is_on_floor() and (gliding or eagle_flight):
		_eagle_air_active = true
	if not _eagle_air_active:
		return
	_eagle_landing = _has_eagle_hind() and (is_on_floor() or _eagle_ground_approaching(gliding, eagle_flight))
	var target_pitch := 0.0 if _eagle_landing else -PI * 0.5
	var previous_pitch := _eagle_air_pitch
	_eagle_air_pitch = move_toward(_eagle_air_pitch, target_pitch, 3.4 * delta)
	_eagle_pitch_velocity = (_eagle_air_pitch - previous_pitch) / delta
	basis = Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, _eagle_air_pitch)

func _eagle_ground_approaching(gliding: bool, eagle_flight: bool) -> bool:
	if velocity.y >= -0.01:
		return false
	var shape := get_node_or_null("CollisionShape3D") as CollisionShape3D
	if shape == null or not shape.shape is CapsuleShape3D:
		return false
	var capsule := shape.shape as CapsuleShape3D
	var upright_clearance := capsule.height * 0.5 - shape.position.y
	# Allow the physical torso to follow the root before the capsule reaches ground.
	var horizon := 0.75
	var gravity := 0.0 if gliding or eagle_flight else absf(get_gravity().y)
	var fall_distance := -velocity.y * horizon + 0.5 * gravity * horizon * horizon
	var horizontal_velocity := Vector3(velocity.x, 0.0, velocity.z)
	var origin := global_position + Vector3.UP * 0.1
	var query := PhysicsRayQueryParameters3D.create(origin, origin - Vector3.UP * (upright_clearance + fall_distance + 0.1))
	var excluded: Array[RID] = [get_rid()]
	var rig := get_node_or_null("PhysicalRig")
	if rig != null:
		for child in rig.get_children():
			if child is CollisionObject3D:
				excluded.append(child.get_rid())
			elif child is HandGrabber and is_instance_valid(child.held_body):
				excluded.append(child.held_body.get_rid())
	var carried_head: RigidBody3D = abilities.head_abilities.held_head
	if is_instance_valid(carried_head):
		excluded.append(carried_head.get_rid())
	query.exclude = excluded
	query.collision_mask = collision_mask
	var side := Basis(Vector3.UP, _yaw) * Vector3.RIGHT * capsule.radius
	var forward := Basis(Vector3.UP, _yaw) * Vector3.FORWARD * capsule.radius
	# Sample the flight path at capsule-width intervals so short platforms are visible.
	var samples := maxi(1, ceili(horizontal_velocity.length() * horizon / (capsule.radius * 2.0)))
	for sample in samples + 1:
		query.from = origin + horizontal_velocity * horizon * float(sample) / samples
		query.to = query.from - Vector3.UP * (upright_clearance + fall_distance + 0.1)
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if hit.is_empty() or (hit.normal as Vector3).dot(Vector3.UP) < cos(floor_max_angle):
			continue
		var distance := maxf(0.0, global_position.y - (hit.position as Vector3).y - upright_clearance)
		var time_to_floor := distance / -velocity.y
		if gravity > 0.0:
			time_to_floor = (sqrt(velocity.y * velocity.y + 2.0 * gravity * distance) + velocity.y) / gravity
		if time_to_floor > horizon:
			continue
		# Validate the predicted contact footprint, rather than landing on a ledge behind us.
		for offset in [Vector3.ZERO, side, -side, forward, -forward]:
			query.from = origin + horizontal_velocity * time_to_floor + offset
			query.to = query.from - Vector3.UP * (upright_clearance + fall_distance + 0.1)
			var edge_hit := get_world_3d().direct_space_state.intersect_ray(query)
			if not edge_hit.is_empty() and (edge_hit.normal as Vector3).dot(Vector3.UP) >= cos(floor_max_angle):
				return true
	return false

func _get_surface_hook() -> HandGrabber:
	var rig := get_node_or_null("PhysicalRig")
	if rig != null:
		for grabber in rig.get_children():
			if grabber is HandGrabber and is_instance_valid(grabber.hooked_surface):
				return grabber
	return null

func _apply_hook_radial_constraint(hook: HandGrabber) -> void:
	if hook == null:
		return
	var offset := global_position - hook.hook_position
	offset.y = 0.0
	if offset.length_squared() < 0.001:
		return
	var radial := offset.normalized()
	var outward_speed := velocity.dot(radial)
	if outward_speed > 0.0:
		velocity -= radial * outward_speed
