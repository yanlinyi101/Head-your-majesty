class_name RamCrabAbilities
extends Node

signal skill_hit(attacker: CharacterActor, target: CharacterActor, speed: float)
signal contact_blocked(attacker: CharacterActor, defender: CharacterActor)

const RAM_SWEEP_RADIUS := 2.25
const RAM_KICK_RADIUS := 1.55
const RAM_SWEEP_COOLDOWN := 0.7
const RAM_KICK_COOLDOWN := 1.4
const RAM_CHARGE_SPEED := 16.0
const RAM_CHARGE_ACCELERATION := 34.0
const RAM_RELEASE_SECONDS := 1.0
const RAM_STUN_SECONDS := 0.5
const CRAB_GUARD_SECONDS := 0.45
const CRAB_STRAFE_SECONDS := 0.12
const CRAB_STRAFE_DISTANCE := 1.15
const CRAB_STRAFE_COOLDOWN := 0.55
const CRAB_GRAB_RADIUS := 2.5
const CRAB_LIFT_SECONDS := 0.4
const CRAB_THROW_SPEED := 13.0

var actor: CharacterActor
var loadout: CharacterLoadout
var ultra_species := ""
var _charge_direction := Vector3.ZERO
var _charge_speed := 0.0
var _brake_rate := 0.0
var _stun_remaining := 0.0
var _sweep_cooldown := 0.0
var _kick_cooldown := 0.0
var _crab_guard_side := ""
var _crab_guard_remaining := 0.0
var _strafe_cooldown := 0.0
var _strafe_remaining := 0.0
var _finish_strafe := false
var _strafe_direction := Vector3.ZERO
var _lift_remaining := 0.0
var _held := {}

func setup(wearer: CharacterActor) -> void:
	actor = wearer
	loadout = actor.get_node_or_null("Loadout")

func fore_action(side: String) -> bool:
	if loadout == null or not actor.can_act():
		return false
	match loadout.get_part("fore_" + side):
		"ram":
			if _sweep_cooldown > 0.0:
				return false
			_sweep_cooldown = RAM_SWEEP_COOLDOWN
			_strike(_forward(), RAM_SWEEP_RADIUS, 105.0, 9.0)
		"crab":
			_crab_guard_side = side
			_crab_guard_remaining = CRAB_GUARD_SECONDS
		_: return false
	return true

func hind_action() -> bool:
	if loadout == null or not actor.can_act() or _kick_cooldown > 0.0 or loadout.get_part("hind_left") != "ram":
		return false
	_kick_cooldown = RAM_KICK_COOLDOWN
	_strike(-_forward(), RAM_KICK_RADIUS, 75.0, 10.5)
	return true

func strafe(side: String) -> bool:
	if loadout == null or not actor.can_act() or _strafe_cooldown > 0.0 or loadout.get_part("hind_" + side) != "crab":
		return false
	_strafe_direction = _forward().cross(Vector3.UP) * (1.0 if side == "right" else -1.0)
	_strafe_cooldown = CRAB_STRAFE_COOLDOWN
	_strafe_remaining = CRAB_STRAFE_SECONDS
	return true

func block_contact(attacker: CharacterActor) -> bool:
	if _crab_guard_remaining <= 0.0 or loadout.get_part("fore_" + _crab_guard_side) != "crab" or not actor.can_act():
		return false
	var lateral := (attacker.global_position - actor.global_position).dot(_forward().cross(Vector3.UP))
	if (_crab_guard_side == "right" and lateral < 0.0) or (_crab_guard_side == "left" and lateral > 0.0):
		return false
	_crab_guard_remaining = 0.0
	contact_blocked.emit(attacker, actor)
	return true

func on_ultra_started(species: String) -> void:
	ultra_species = species
	actor.wants_jump = false
	actor.wants_lunge = false
	if species == "ram":
		_charge_direction = _forward()
		_charge_speed = maxf(CharacterActor.Tuning.PLAYER_MOVE_SPEED, actor.velocity.dot(_charge_direction))
		_charge_speed = minf(_charge_speed, RAM_CHARGE_SPEED)
		_brake_rate = 0.0
	elif species == "crab":
		var right := _forward().cross(Vector3.UP)
		for side: String in ["left", "right"]:
			var outward := right if side == "right" else -right
			var nearby := _targets(outward, CRAB_GRAB_RADIUS, 115.0)
			if nearby.is_empty():
				continue
			var target: PhysicsBody3D = nearby[0]
			target.set_meta("held_by_crab", self)
			_held[side] = target
			if target is CharacterActor:
				target.get_node("PhysicalRig").release_all_hands()
				target._release_incoming_grabs()
				target.abilities.mark_external_motion()
			else:
				target.freeze = true
				target.linear_velocity = Vector3.ZERO
				target.angular_velocity = Vector3.ZERO
		_lift_remaining = CRAB_LIFT_SECONDS

func movement_override(delta: float, forward_held: bool) -> bool:
	if _stun_remaining > 0.0:
		actor.velocity.x = 0.0
		actor.velocity.z = 0.0
		return true
	if ultra_species == "ram":
		if _brake_rate == 0.0 and forward_held:
			_charge_speed = move_toward(_charge_speed, RAM_CHARGE_SPEED, RAM_CHARGE_ACCELERATION * delta)
		elif _charge_speed > 0.0:
			if _brake_rate == 0.0:
				_brake_rate = _charge_speed / RAM_RELEASE_SECONDS
			_charge_speed = move_toward(_charge_speed, 0.0, _brake_rate * delta)
			if _charge_speed <= 0.0001:
				_charge_speed = 0.0
				actor.abilities.state.end_active_effect()
				end_ultra()
		actor.velocity.x = _charge_direction.x * _charge_speed
		actor.velocity.z = _charge_direction.z * _charge_speed
		return true
	if _strafe_remaining > 0.0:
		var fraction := minf(delta, _strafe_remaining) / delta
		var step := _strafe_direction * (CRAB_STRAFE_DISTANCE / CRAB_STRAFE_SECONDS) * fraction
		actor.velocity.x = step.x
		actor.velocity.z = step.z
		_strafe_remaining = maxf(0.0, _strafe_remaining - delta)
		_finish_strafe = is_zero_approx(_strafe_remaining)
		return true
	return false

func physics_step(delta: float) -> void:
	_sweep_cooldown = maxf(0.0, _sweep_cooldown - delta)
	_kick_cooldown = maxf(0.0, _kick_cooldown - delta)
	_strafe_cooldown = maxf(0.0, _strafe_cooldown - delta)
	_crab_guard_remaining = maxf(0.0, _crab_guard_remaining - delta)
	_stun_remaining = maxf(0.0, _stun_remaining - delta)
	if ultra_species != "" and (actor.abilities.state.active_species != ultra_species or actor.action_state != CharacterActor.ActionState.STANDING):
		actor.abilities.state.end_active_effect()
		end_ultra()
	if ultra_species == "crab" and _lift_remaining > 0.0:
		_lift_remaining = maxf(0.0, _lift_remaining - delta)
		for side: String in _held.keys():
			var target = _held[side]
			if not is_instance_valid(target):
				_held.erase(side)
				continue
			var anchor := actor.global_position + Vector3.UP * 1.3 + _forward().cross(Vector3.UP) * (1.1 if side == "right" else -1.1)
			var motion: Vector3 = (anchor - target.global_position).limit_length(9.0 * delta)
			target.move_and_collide(motion)
		if _lift_remaining == 0.0:
			_release_targets(true)
			actor.abilities.state.end_active_effect()
			end_ultra()

func after_move() -> void:
	if _finish_strafe:
		actor.velocity.x = 0.0
		actor.velocity.z = 0.0
		_finish_strafe = false
	if ultra_species != "ram" or _charge_speed <= 0.0:
		return
	for i in actor.get_slide_collision_count():
		var collision := actor.get_slide_collision(i)
		if collision.get_collider() is StaticBody3D and absf(collision.get_normal().y) < 0.65 and _charge_direction.dot(collision.get_normal()) < -0.25:
			actor.velocity.x = 0.0
			actor.velocity.z = 0.0
			_stun_remaining = RAM_STUN_SECONDS
			actor.abilities.state.end_active_effect()
			end_ultra()
			return
		var victim := collision.get_collider() as CharacterActor
		if victim != null and not _is_ally(victim) and victim.action_state == CharacterActor.ActionState.STANDING:
			_knock_back(victim, _charge_direction * _charge_speed + Vector3.UP * 2.5)

func blocks_actions() -> bool:
	return _stun_remaining > 0.0 or ultra_species == "ram" or _lift_remaining > 0.0 or actor.has_meta("held_by_crab")

func end_ultra() -> void:
	_release_targets(false)
	_lift_remaining = 0.0
	ultra_species = ""
	_charge_speed = 0.0
	_brake_rate = 0.0

func reset() -> void:
	if actor.has_meta("held_by_crab"):
		var holder = actor.get_meta("held_by_crab")
		if is_instance_valid(holder):
			holder.release_target(actor)
	end_ultra()
	_stun_remaining = 0.0
	_sweep_cooldown = 0.0
	_kick_cooldown = 0.0
	_crab_guard_remaining = 0.0
	_strafe_cooldown = 0.0
	_strafe_remaining = 0.0
	_finish_strafe = false

func release_target(target: PhysicsBody3D) -> void:
	var side = _held.find_key(target)
	if side != null:
		_held.erase(side)
		target.remove_meta("held_by_crab")
		if target is RigidBody3D:
			target.freeze = false
			target.sleeping = false

func _release_targets(throw_forward: bool) -> void:
	for side: String in _held.keys():
		var target = _held[side]
		if not is_instance_valid(target):
			_held.erase(side)
			continue
		release_target(target)
		if throw_forward:
			var velocity := _forward() * CRAB_THROW_SPEED + Vector3.UP * 4.0
			if target is CharacterActor:
				var game := actor.get_parent()
				if target.is_carrier:
					game._drop_head(target, velocity * 0.5)
				elif target.get_node("Loadout").get_part("head") != "":
					game._drop_equipped_animal_head(target)
				_knock_back(target, velocity)
			else:
				target.linear_velocity = velocity

func _strike(direction: Vector3, radius: float, angle: float, speed: float) -> void:
	for target in _targets(direction, radius, angle):
		var velocity := direction * speed + Vector3.UP * 3.0
		if target is CharacterActor:
			if not target.abilities.ram_crab.block_contact(actor):
				_knock_back(target, velocity)
		else:
			target.apply_central_impulse(velocity * target.mass)

func _knock_back(victim: CharacterActor, velocity: Vector3) -> void:
	victim.abilities.mark_external_motion()
	victim.velocity = velocity
	victim._enter_fallen()
	skill_hit.emit(actor, victim, Vector2(velocity.x, velocity.z).length())

func _targets(direction: Vector3, radius: float, angle: float) -> Array[PhysicsBody3D]:
	var candidates: Array = actor.get_tree().get_nodes_in_group("grabbable")
	for child in actor.get_parent().get_children():
		if child is CharacterActor and child != actor and not _is_ally(child):
			candidates.append(child)
	var targets: Array[PhysicsBody3D] = []
	var cone_limit := cos(deg_to_rad(angle * 0.5))
	for target in candidates:
		if not target is PhysicsBody3D or not actor.get_parent().is_ancestor_of(target) or target.is_queued_for_deletion() or target.has_meta("held_by_crab"):
			continue
		if target is RigidBody3D:
			if target.freeze or target.has_meta("talon_holder") or target.is_in_group("worn"):
				continue
			if actor.get_tree().get_nodes_in_group("hand_grabbers").any(func(h): return h.is_holding(target)):
				continue
		var offset: Vector3 = target.global_position - actor.global_position
		if offset.length_squared() > radius * radius:
			continue
		offset.y = 0.0
		if direction.dot(offset.normalized()) < cone_limit:
			continue
		var ray := PhysicsRayQueryParameters3D.create(actor.global_position, target.global_position, 1, [actor.get_rid(), target.get_rid()])
		if actor.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			targets.append(target)
	targets.sort_custom(func(a, b): return actor.global_position.distance_squared_to(a.global_position) < actor.global_position.distance_squared_to(b.global_position))
	return targets

func _forward() -> Vector3:
	return Basis(Vector3.UP, actor._yaw) * Vector3.FORWARD

func _is_ally(other: CharacterActor) -> bool:
	return actor.team_id != "" and other.team_id == actor.team_id

func limb_pose_offset(slot: String, side: String) -> Vector3:
	var x := 1.0 if side == "right" else -1.0
	if slot == "fore":
		if _lift_remaining > 0.0 and _held.has(side):
			return Vector3(x * 0.35, 0.95, -0.20)
		if _crab_guard_remaining > 0.0 and _crab_guard_side == side:
			return Vector3(x * 0.32, 0.65, -0.25)
		if _sweep_cooldown > RAM_SWEEP_COOLDOWN - 0.25:
			var progress := (RAM_SWEEP_COOLDOWN - _sweep_cooldown) / 0.25
			return Vector3(x * 0.7 * progress, 0.25, -0.65 * sin(PI * progress))
	elif _kick_cooldown > RAM_KICK_COOLDOWN - 0.3:
		return Vector3(0.0, 0.18, sin(PI * (RAM_KICK_COOLDOWN - _kick_cooldown) / 0.3) * 0.8)
	return Vector3.ZERO

func _exit_tree() -> void:
	_release_targets(false)
