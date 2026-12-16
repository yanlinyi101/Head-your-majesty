class_name DeliveryThrowReward
extends Node

const Tuning := preload("res://scripts/util/tuning.gd")

const THROW_SPEED := 18.0
const THROW_LIFT := 3.0
const MAX_FLIGHT_SECONDS := 1.35

var _game: Node
var _thrower: CharacterActor
var _projectile: AnimalHead
var _age := 0.0
var _active := true
var _incoming_velocity := Vector3.ZERO

static func launch(game: Node, thrower: CharacterActor) -> bool:
	if game == null or thrower == null or not is_instance_valid(game) or not is_instance_valid(thrower):
		return false
	var loadout := thrower.get_node_or_null("Loadout") as CharacterLoadout
	if thrower.is_carrier or loadout == null or loadout.get_part("head") == "":
		return false
	# The reward only authorizes throwing the animal head worn by the thrower.
	# The king head is intentionally not consumed here.
	var dropped := game.call("_drop_equipped_animal_head", thrower) as AnimalHead
	if dropped == null or not is_instance_valid(dropped):
		return false
	var monitor := new()
	game.add_child(monitor)
	monitor._configure(game, thrower, dropped)
	return true

func _configure(game: Node, thrower: CharacterActor, projectile: AnimalHead) -> void:
	_game = game
	_thrower = thrower
	_projectile = projectile
	_projectile.set_meta("delivery_throw_projectile", true)
	_projectile.contact_monitor = true
	_projectile.max_contacts_reported = 8
	_projectile.continuous_cd = true
	_projectile.add_collision_exception_with(thrower)
	var rig := thrower.get_node_or_null("PhysicalRig") as PhysicalRig
	if rig != null:
		for child in rig.get_children():
			if child is PhysicsBody3D:
				_projectile.add_collision_exception_with(child)
	var direction := -thrower.global_basis.z
	direction.y = 0.0
	if direction.length_squared() < 0.001:
		direction = Vector3.FORWARD
	direction = direction.normalized()
	_projectile.global_position = thrower.global_position + Vector3.UP * 0.35
	_incoming_velocity = direction * THROW_SPEED + Vector3.UP * THROW_LIFT
	_projectile.linear_velocity = _incoming_velocity
	_projectile.angular_velocity = Vector3.ZERO
	_projectile.sleeping = false
	_projectile.body_entered.connect(_on_body_entered)

func _physics_process(delta: float) -> void:
	if not _active or _projectile == null or not is_instance_valid(_projectile):
		queue_free()
		return
	_age += delta
	if _age >= MAX_FLIGHT_SECONDS or _game.match_controller._finished or _projectile.is_claimed():
		_stop_monitoring()
	else:
		_incoming_velocity = _projectile.linear_velocity

func _on_body_entered(body: Node) -> void:
	if not _active or body == null or not is_instance_valid(_projectile) or _game.match_controller._finished:
		return
	if _projectile.is_claimed():
		_stop_monitoring()
		return
	var target := _actor_from_body(body)
	if target == null:
		# A wall, floor, or other parcel ends the attack. The physical head remains
		# on its normal collision layer and can still be picked up.
		_stop_monitoring()
		return
	if target == _thrower:
		return
	if _thrower.team_id != "" and target.team_id == _thrower.team_id:
		_stop_monitoring()
		return
	var heading := Vector3(_incoming_velocity.x, 0.0, _incoming_velocity.z).normalized()
	var impact := (_incoming_velocity - target.pre_move_velocity()).dot(heading)
	if impact < Tuning.KNOCKDOWN_IMPACT_THRESHOLD:
		_stop_monitoring()
		return
	# Detaching a worn head creates a physics body. Finish the hit after Jolt's contact callback.
	_apply_hit.call_deferred(target, impact)
	_stop_monitoring()

func _apply_hit(target: CharacterActor, impact: float) -> void:
	if not is_instance_valid(target) or _game.match_controller._finished:
		return
	target.receive_lunge(_thrower, impact)
	if impact >= Tuning.KNOCKOFF_IMPACT_THRESHOLD and target.get_node("Loadout").get_part("head") != "":
		_game._drop_equipped_animal_head(target)

func _actor_from_body(body: Node) -> CharacterActor:
	if body is HeadSystem and body.state == HeadSystem.State.WORN:
		return body.carrier_node as CharacterActor
	var node: Node = body
	while node != null:
		if node is CharacterActor:
			return node as CharacterActor
		node = node.get_parent()
	return null

func _stop_monitoring() -> void:
	_active = false
	if is_instance_valid(_projectile):
		_projectile.remove_meta("delivery_throw_projectile")
		_projectile.remove_collision_exception_with(_thrower)
		for body in _thrower.get_node("PhysicalRig").get_children():
			if body is PhysicsBody3D:
				_projectile.remove_collision_exception_with(body)
	queue_free()
