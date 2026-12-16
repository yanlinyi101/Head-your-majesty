class_name CharacterAbilities
extends Node

const UltraStateScript := preload("res://scripts/game/ultra_state.gd")
const Tuning := preload("res://scripts/util/tuning.gd")
const HeadAbilitiesScript := preload("res://scripts/characters/head_abilities.gd")
const FrogScript := preload("res://scripts/characters/frog_abilities.gd")
const RamCrabScript := preload("res://scripts/characters/ram_crab_abilities.gd")

const CAT_SPEED_MULTIPLIER := 1.5
const CAT_HOOK_TRAVEL_METERS := 0.75
const CAT_HOOK_SPEED_MULTIPLIER := 1.3
const CAT_HOOK_RELEASE_SECONDS := 2.0
const ULTRA_ENERGY_PER_METER := 2.0
const EXTERNAL_MOTION_LOCK_SECONDS := 0.5
const EAGLE_DIVE_SPEED := Tuning.PLAYER_MOVE_SPEED * 3.0
const EAGLE_DIVE_ACCELERATION := (EAGLE_DIVE_SPEED - Tuning.PLAYER_MOVE_SPEED) / 0.35
const EAGLE_DIVE_TURN_SPEED := PI

var actor: CharacterBody3D
var state: UltraState
var _flight_direction := Vector3.ZERO
var _eagle_dive_active := false
var _flight_speed_transition := false
var _flight_speed := 0.0
var _last_flight_direction := Vector3.FORWARD
var _extra_jump_used := false
var _external_motion_lock := 0.0
var _hook_travel := 0.0
var _hook_boost_remaining := 0.0
var _single_wing_glide_remaining := 1.2
var head_abilities: HeadAbilities
var frog = FrogScript.new()
var ram_crab = RamCrabScript.new()
var forward_held := false

func setup(actor_node: CharacterBody3D) -> void:
	actor = actor_node
	state = UltraStateScript.new()
	head_abilities = HeadAbilitiesScript.new()
	head_abilities.name = "HeadAbilities"
	add_child(head_abilities)
	head_abilities.setup(actor_node)
	for part in [frog, ram_crab]:
		add_child(part)
		part.setup(actor_node)
	var loadout := actor.get_node_or_null("Loadout") as CharacterLoadout
	if loadout != null:
		loadout.slot_changed.connect(_on_slot_changed)

func _on_slot_changed(slot: String, old_species: String, _new_species: String) -> void:
	if slot.begins_with("fore_") and old_species == "cat":
		var loadout := actor.get_node("Loadout") as CharacterLoadout
		if loadout.get_part("fore_left") != "cat" and loadout.get_part("fore_right") != "cat":
			_clear_hook_boost()

func is_active() -> bool:
	return state != null and state.active_species != ""

func has_stored_ultra() -> bool:
	return state != null and state.stored_species != ""

func active_seconds_remaining() -> float:
	if state.active_species == "crab":
		return ram_crab._lift_remaining
	return state.active_time_remaining

func get_energy() -> float:
	return state.energy if state != null else 0.0

func can_charge_ultra() -> bool:
	if state == null or actor == null:
		return false
	var loadout := actor.get_node_or_null("Loadout")
	if loadout == null or not loadout.has_method("get_part"):
		return false
	return state.can_charge_head(str(loadout.get_part("head")))

func is_eagle_flight_active() -> bool:
	return is_active() and state.active_species == "eagle"

func is_cat_speed_active() -> bool:
	return is_active() and state.active_species == "cat"

func walk_speed_multiplier() -> float:
	if is_cat_speed_active():
		return CAT_SPEED_MULTIPLIER
	return 1.0 if is_zero_approx(_hook_boost_remaining) else CAT_HOOK_SPEED_MULTIPLIER

func request_ultra() -> bool:
	if actor == null or not actor.can_act() or actor.has_meta(&"ultra_wheel_spinning"):
		return false
	if not state.release():
		return false
	if state.active_species == "frog":
		frog.activate_ultra()
	elif state.active_species in ["ram", "crab"]:
		ram_crab.on_ultra_started(state.active_species)
	return true

func add_rune_energy(amount: float) -> bool:
	if actor == null or amount <= 0.0 or not can_charge_ultra():
		return false
	var old_energy := state.energy
	var old_stored := state.stored_species
	state.add_energy(amount, _get_parts())
	return state.energy > old_energy or (old_stored == "" and state.stored_species != "")

func set_flight_direction(direction: Vector3) -> void:
	_flight_direction = direction.normalized() if direction.length_squared() > 0.0001 else Vector3.ZERO

func toggle_eagle_dive() -> bool:
	if not is_eagle_flight_active() or not actor.can_act() or actor.is_on_floor() or actor.is_carrier:
		return false
	_eagle_dive_active = not _eagle_dive_active
	_flight_speed_transition = true
	_flight_speed = minf(actor.velocity.length(), EAGLE_DIVE_SPEED)
	if actor.velocity.length_squared() > 0.0001:
		_last_flight_direction = actor.velocity.normalized()
	return true

func clear_eagle_dive() -> void:
	_eagle_dive_active = false
	_flight_speed_transition = false
	_flight_speed = 0.0

func get_flight_velocity(delta: float = 0.0) -> Vector3:
	if not _flight_speed_transition:
		return _flight_direction * Tuning.PLAYER_MOVE_SPEED
	var direction := _flight_direction
	var target_speed := Tuning.PLAYER_MOVE_SPEED if direction != Vector3.ZERO else 0.0
	if _eagle_dive_active:
		target_speed = EAGLE_DIVE_SPEED
		direction.y = minf(direction.y, 0.0)
		if direction.length_squared() < 0.0001:
			direction = Basis(Vector3.UP, actor._yaw) * Vector3.FORWARD
	elif direction == Vector3.ZERO:
		direction = _last_flight_direction
	direction = direction.normalized()
	var target_direction := direction
	if _flight_speed > 0.01:
		var previous := _last_flight_direction
		if _eagle_dive_active:
			previous.y = minf(previous.y, 0.0)
		if previous.length_squared() > 0.0001:
			previous = previous.normalized()
			var angle := previous.angle_to(direction)
			if angle > 0.001:
				var turn := minf(angle, EAGLE_DIVE_TURN_SPEED * delta)
				if previous.dot(direction) < -0.9999:
					# Opposite horizontal vectors need a stable axis; slerp cannot choose one.
					direction = previous.rotated(Vector3.UP, turn)
				else:
					direction = previous.slerp(direction, turn / angle).normalized()
				if _eagle_dive_active:
					direction.y = minf(direction.y, 0.0)
				direction = direction.normalized()
	_last_flight_direction = direction
	_flight_speed = move_toward(_flight_speed, target_speed, EAGLE_DIVE_ACCELERATION * delta)
	if not _eagle_dive_active and is_equal_approx(_flight_speed, target_speed) and direction.dot(target_direction) > 0.9999:
		_flight_speed_transition = false
	return direction * _flight_speed

func try_extra_jump() -> bool:
	if not is_cat_speed_active() or _extra_jump_used:
		return false
	_extra_jump_used = true
	return true

func consume_single_wing_glide_time(delta: float) -> bool:
	if _single_wing_glide_remaining <= 0.0:
		return false
	_single_wing_glide_remaining = maxf(0.0, _single_wing_glide_remaining - delta)
	return true

func begin_physics_step(delta: float) -> void:
	var previous := state.active_species
	state.tick(delta)
	if previous != "" and state.active_species == "":
		_end_part_ultra(previous)
	ram_crab.physics_step(delta)
	if not is_eagle_flight_active() or not actor.can_act() or actor.is_on_floor():
		clear_eagle_dive()
	_external_motion_lock = maxf(0.0, _external_motion_lock - delta)
	if actor.is_on_floor():
		_extra_jump_used = false
		_single_wing_glide_remaining = 1.2

func finish_physics_step(delta: float, start_position: Vector3, controlled_direction: Vector3, max_speed: float, walking_with_hook: bool) -> void:
	if head_abilities != null:
		head_abilities.physics_step(delta)
	var displacement: Vector3 = actor.global_position - start_position
	var distance := clampf(displacement.dot(controlled_direction.normalized()), 0.0, max_speed * delta)
	if _external_motion_lock > 0.0:
		distance = 0.0
	if walking_with_hook:
		_hook_travel = minf(_hook_travel + distance, CAT_HOOK_TRAVEL_METERS)
	else:
		_hook_travel = 0.0
	if _hook_travel >= CAT_HOOK_TRAVEL_METERS:
		_hook_boost_remaining = CAT_HOOK_RELEASE_SECONDS
	else:
		_hook_boost_remaining = maxf(0.0, _hook_boost_remaining - delta)
	if distance > 0.0 and not actor.is_carrier and not state.crowned and state.stored_species == "":
		state.add_energy(distance * ULTRA_ENERGY_PER_METER, _get_parts())

func _clear_hook_boost() -> void:
	_hook_travel = 0.0
	_hook_boost_remaining = 0.0

func mark_external_motion() -> void:
	_external_motion_lock = EXTERNAL_MOTION_LOCK_SECONDS

func reset_motion() -> void:
	forward_held = false
	frog.reset()
	ram_crab.reset()
	_clear_hook_boost()
	clear_eagle_dive()
	if head_abilities != null:
		head_abilities.release_carry()
	state.end_active_effect()
	_extra_jump_used = false
	_single_wing_glide_remaining = 1.2
	_flight_direction = Vector3.ZERO
	_external_motion_lock = 0.0

func freeze_actions() -> void:
	forward_held = false
	frog.reset()
	ram_crab.reset()
	_clear_hook_boost()
	clear_eagle_dive()
	if head_abilities != null:
		head_abilities.release_carry()
	state.end_active_effect()
	_extra_jump_used = false
	_single_wing_glide_remaining = 1.2
	_flight_direction = Vector3.ZERO

func set_crowned(value: bool) -> void:
	var previous := state.active_species
	state.set_crowned(value)
	if value:
		_end_part_ultra(previous)
		clear_eagle_dive()
		if head_abilities != null:
			head_abilities.release_carry()
		_flight_direction = Vector3.ZERO

func _end_part_ultra(species: String) -> void:
	if species == "frog":
		frog.end_ultra()
	elif species in ["ram", "crab"]:
		ram_crab.end_ultra()

func request_fore_skill(side: String) -> bool:
	if frog.request_forelimb():
		return true
	return ram_crab.fore_action(side)

func request_head_grab() -> bool:
	if state.active_species == "frog":
		return frog.request_tongue()
	if state.active_species != "eagle" and actor.get_node("Loadout").get_part("hind_left") == "ram":
		return ram_crab.hind_action()
	return head_abilities != null and head_abilities.request_grab()

func _get_parts() -> Dictionary:
	var loadout := actor.get_node_or_null("Loadout")
	if loadout != null and loadout.has_method("get_parts"):
		return loadout.get_parts()
	return {}
