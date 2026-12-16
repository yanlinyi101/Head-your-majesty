extends SceneTree

const TeamScene := preload("res://scenes/TeamMain.tscn")
const Reward := preload("res://scripts/game/delivery_throw_reward.gd")

var failures: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	set_meta("royal_stage_handoff", {"winners": {"delivery": "coral"}, "seats": []})
	var game := TeamScene.instantiate()
	root.add_child(game)
	await physics_frame
	for brain in get_nodes_in_group("bot_brains"):
		brain.set_physics_process(false)
	game.get_node("PlayerController").set_physics_process(false)
	var thrower: CharacterActor = game.player
	var target: CharacterActor = game.bot
	thrower.reset_from_out_of_bounds(Vector3(0.0, 1.27, 30.0))
	target.reset_from_out_of_bounds(Vector3(0.0, 1.27, 27.0))
	thrower.set_facing_yaw(0.0)
	target.set_facing_yaw(PI)
	game.match_controller.set_process(false)
	game.match_controller.advance_match_time(30.0)
	var rewards: Node = game.victory_rewards
	_check(not rewards.activate(thrower, "delivery") and is_zero_approx(rewards.remaining(thrower, "delivery")), "Headless input retains a ready delivery charge")
	game._wear_head(thrower)
	_check(thrower.is_carrier and not rewards.activate(thrower, "delivery") and is_zero_approx(rewards.remaining(thrower, "delivery")), "A king-head carrier keeps the crown and the charge")
	_check(thrower.is_carrier, "Rejecting a king-head throw leaves the king head worn")
	game._drop_head(thrower, Vector3.ZERO)
	thrower.get_node("Loadout").set_part("head", "cat")
	target.get_node("Loadout").set_part("head", "frog")
	var before := get_nodes_in_group("animal_heads").size()
	var key := InputEventKey.new()
	key.keycode = KEY_5
	key.physical_keycode = KEY_5
	key.pressed = true
	root.push_input(key, true)
	_check(rewards.remaining(thrower, "delivery") >= 29.99 and is_zero_approx(rewards.remaining(game.get_node("ally_1"), "delivery")), "5 spends only the thrower's personal charge")
	_check(thrower.get_node("Loadout").get_part("head") == "", "Launching consumes the worn animal head")
	_check(get_nodes_in_group("animal_heads").size() == before + 1, "The launch uses the real dropped head")
	var projectile: AnimalHead = _find_projectile()
	var muzzle := projectile.global_position
	await _frames(4)
	_check(projectile.global_position.distance_to(muzzle) > 0.2 and projectile.linear_velocity.length() > 7.0, "The dropped head moves forward under actual rigid-body physics")
	await _frames(40)
	_check(target.action_state == CharacterActor.ActionState.FALLEN, "A valid enemy impact knocks the target down")
	_check(target.get_node("Loadout").get_part("head") == "", "A valid enemy impact drops the target animal head")
	_check(is_instance_valid(projectile) and projectile.collision_mask == 1 and projectile.is_in_group("grabbable"), "The thrown head keeps normal floor collisions and can be recovered")

	# Crown wearers are valid victims. The loose crown stays in the match.
	thrower.reset_from_out_of_bounds(Vector3(8.0, 1.27, 30.0))
	target.reset_from_out_of_bounds(Vector3(8.0, 1.27, 27.0))
	thrower.set_facing_yaw(0.0)
	game._wear_head(target)
	thrower.get_node("Loadout").set_part("head", "ram")
	_check(Reward.launch(game, thrower), "A second species can be thrown")
	await _frames(40)
	_check(not target.is_carrier and game.king_head.state != HeadSystem.State.WORN, "A direct throw dislodges the enemy crown and stops wearer scoring")

	# A same-team body may physically stop the parcel, but it must never receive the reward hit.
	for head in get_nodes_in_group("animal_heads"):
		if is_instance_valid(head):
			head.queue_free()
	thrower.reset_from_out_of_bounds(Vector3(0.0, 1.27, 30.0))
	target.reset_from_out_of_bounds(Vector3(0.0, 1.27, 27.0))
	thrower.team_id = "coral"
	target.team_id = "coral"
	target.get_node("Loadout").set_part("head", "frog")
	thrower.get_node("Loadout").set_part("head", "cat")
	_check(Reward.launch(game, thrower), "A same-team throw still creates a recoverable parcel")
	await _frames(40)
	_check(target.action_state != CharacterActor.ActionState.FALLEN, "A same-team target is protected")
	_check(target.get_node("Loadout").get_part("head") == "frog", "A same-team target keeps its animal head")

	game.queue_free()
	await game.tree_exited
	for failure in failures:
		push_error(failure)
	if failures.is_empty():
		print("DELIVERY THROW PASSED: worn animal only, live rigid-body hit, crown disarm, friendly protection and recoverable projectile")
	quit(0 if failures.is_empty() else 1)

func _find_projectile() -> AnimalHead:
	for head: AnimalHead in get_nodes_in_group("animal_heads"):
		if head.has_meta("delivery_throw_projectile"):
			return head
	return null

func _frames(count: int) -> void:
	for _frame in count:
		await physics_frame

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
