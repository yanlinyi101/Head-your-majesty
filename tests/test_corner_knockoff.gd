extends SceneTree

const MainScene := preload("res://scenes/Main.tscn")
const CharacterActorScript := preload("res://scripts/characters/character_actor.gd")
const HeadSystem := preload("res://scripts/game/head_system.gd")
const Tuning := preload("res://scripts/util/tuning.gd")

var failures: Array[String] = []

func _initialize() -> void:
	await _test_real_lunge_fixture("open", Vector3(0.0, 2.5, 3.0), Vector3(0.0, 2.5, 1.2))
	await _test_real_lunge_fixture("back_wall", Vector3(0.0, 2.5, -11.0), Vector3(0.0, 2.5, -14.55))
	await _test_real_lunge_fixture("back_right_corner", Vector3(14.55, 2.5, -11.0), Vector3(14.55, 2.5, -14.55))
	await _test_real_lunge_rejects_same_speed_and_side_scrape()
	await _test_carrier_speed_multiplier()
	if failures.is_empty():
		print("CORNER KNOCKOFF TESTS PASSED")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)

func _test_real_lunge_fixture(label: String, attacker_position: Vector3, target_position: Vector3) -> void:
	var main := MainScene.instantiate()
	root.add_child(main)
	await _settle_main(main)
	var attacker: CharacterActorScript = main.get_node("Player")
	var target: CharacterActorScript = main.get_node("Bot")
	var head: HeadSystem = main.get_node("KingHead")
	main.get_node("BotBrain").set_physics_process(false)
	attacker.reset_from_out_of_bounds(attacker_position)
	target.reset_from_out_of_bounds(target_position)
	attacker.set_facing_yaw(0.0)
	attacker.set_move_direction(Vector3.ZERO)
	target.set_move_direction(Vector3.ZERO)
	for _frame in range(4):
		await physics_frame
	if label != "open" and not target.is_on_wall():
		failures.append("%s fixture did not establish a real root/wall contact before the lunge." % label)
	main._wear_head(target)
	if not target.is_carrier or head.state != HeadSystem.State.WORN:
		failures.append("%s fixture could not establish a worn crown." % label)
	else:
		var prior_loose := get_nodes_in_group("animal_heads")
		target.lunge_hit.connect(func(_attacker, _target, _impact):
			for animal in get_nodes_in_group("animal_heads"):
				if not prior_loose.has(animal) and (animal.global_position.x >= 15.0 or animal.global_position.z <= -15.0):
					failures.append("%s attacker's animal head spawned beyond the arena wall at %s." % [label, animal.global_position])
		)
		attacker.request_lunge()
		await physics_frame
		var arrow := attacker.get_node_or_null("LungeDirectionMarker") as Label3D
		if arrow == null or arrow.global_basis.x.dot(attacker._locked_lunge_direction) < 0.99:
			failures.append("%s floor arrow did not match the direction of the lunge." % label)
		if attacker.pre_move_velocity().dot(Vector3.FORWARD) < 11.0:
			failures.append("%s fixture did not produce the expected real 12 m/s lunge sample: %s." % [label, attacker.pre_move_velocity()])
		for _frame in range(24):
			await physics_frame
		print("CORNER_SAMPLE label=%s wall=%s pre=%s post=%s target_state=%d head_state=%d head_pos=%s" % [label, target.is_on_wall(), attacker.pre_move_velocity(), attacker.velocity, target.action_state, head.state, head.global_position])
		if target.action_state != CharacterActorScript.ActionState.FALLEN:
			failures.append("%s direct lunge did not knock down the carrier." % label)
		if head.state == HeadSystem.State.WORN or target.is_carrier:
			failures.append("%s direct lunge did not drop the crown." % label)
		if not main.has_node("CrownChips"):
			failures.append("%s crown ejection produced no visible wood chips." % label)
		if label != "open" and _head_overlaps_static(head):
			failures.append("%s crown shape still overlaps a static wall at %s." % [label, head.global_position])
	main.free()
	await process_frame

func _test_real_lunge_rejects_same_speed_and_side_scrape() -> void:
	await _test_same_speed_pursuit()
	await _test_side_scrape()

func _test_same_speed_pursuit() -> void:
	var main := MainScene.instantiate()
	root.add_child(main)
	await _settle_main(main)
	var attacker: CharacterActorScript = main.get_node("Player")
	var target: CharacterActorScript = main.get_node("Bot")
	main.get_node("BotBrain").set_physics_process(false)
	main.get_node("PlayerController").set_physics_process(false)
	attacker.reset_from_out_of_bounds(Vector3(0.0, 2.5, 3.4))
	target.reset_from_out_of_bounds(Vector3(0.0, 2.5, 2.4))
	attacker.set_facing_yaw(0.0)
	target.set_facing_yaw(0.0)
	attacker.set_move_direction(Vector3.ZERO)
	target.set_move_direction(Vector3.ZERO)
	for _frame in range(4):
		await physics_frame
	main._wear_head(target)
	target.set_move_direction(Vector3.FORWARD)
	target.request_lunge()
	attacker.request_lunge()
	var contact_seen := false
	for _frame in range(12):
		await physics_frame
		contact_seen = contact_seen or attacker.global_position.distance_to(target.global_position) <= 1.2
	if not contact_seen or attacker._lunge_targets.size() != 0:
		failures.append("Same-speed pursuit did not provide a real non-closing contact sample.")
	print("NONCLOSING_SAMPLE kind=same_speed contact=%s contact_count=%d attacker_pre=%s target_pre=%s target_state=%d" % [contact_seen, attacker._lunge_targets.size(), attacker.pre_move_velocity(), target.pre_move_velocity(), target.action_state])
	if target.action_state == CharacterActorScript.ActionState.FALLEN or attacker.get_node("Loadout").get_part("head") != "cat":
		failures.append("Non-closing pursuit should leave the target upright and the attacker's cat head in place.")
	if target.is_carrier or main.get_node("KingHead").state != HeadSystem.State.LOOSE:
		failures.append("The target's own lunge should release the crown even during non-closing pursuit.")
	main.free()
	await process_frame

func _test_side_scrape() -> void:
	var main := MainScene.instantiate()
	root.add_child(main)
	await _settle_main(main)
	var attacker: CharacterActorScript = main.get_node("Player")
	var target: CharacterActorScript = main.get_node("Bot")
	main.get_node("BotBrain").set_physics_process(false)
	attacker.reset_from_out_of_bounds(Vector3(-0.9, 2.5, 3.0))
	target.reset_from_out_of_bounds(Vector3(0.0, 2.5, 3.0))
	attacker.set_facing_yaw(0.0)
	attacker.set_move_direction(Vector3.ZERO)
	target.set_move_direction(Vector3.ZERO)
	for _frame in range(4):
		await physics_frame
	attacker.request_lunge()
	var contact_seen := false
	for _frame in range(12):
		await physics_frame
		contact_seen = contact_seen or attacker.global_position.distance_to(target.global_position) <= 1.2
	if not contact_seen or attacker._lunge_targets.size() != 0:
		failures.append("Side scrape did not provide a real tangential contact sample.")
	print("NONCLOSING_SAMPLE kind=side_scrape contact=%s contact_count=%d attacker_pre=%s target_pre=%s target_state=%d" % [contact_seen, attacker._lunge_targets.size(), attacker.pre_move_velocity(), target.pre_move_velocity(), target.action_state])
	if target.action_state == CharacterActorScript.ActionState.FALLEN:
		failures.append("A real lateral side scrape incorrectly knocked down the target.")
	if main.has_node("CrownChips"):
		failures.append("A side scrape emitted crown chips without knocking off a crown.")
	main.free()
	await process_frame

func _test_carrier_speed_multiplier() -> void:
	var main := MainScene.instantiate()
	root.add_child(main)
	await _settle_main(main)
	var player: CharacterActorScript = main.get_node("Player")
	var bot: CharacterActorScript = main.get_node("Bot")
	main.get_node("BotBrain").set_physics_process(false)
	main.get_node("PlayerController").set_physics_process(false)
	player.reset_from_out_of_bounds(Vector3(-5.0, 2.5, 5.0))
	bot.reset_from_out_of_bounds(Vector3(5.0, 2.5, 5.0))
	player.set_move_direction(Vector3.RIGHT)
	bot.set_move_direction(Vector3.RIGHT)
	bot.set_carrier_enabled(true)
	for _frame in range(45):
		await physics_frame
	var player_speed := Vector2(player.velocity.x, player.velocity.z).length()
	var bot_speed := Vector2(bot.velocity.x, bot.velocity.z).length()
	if not is_equal_approx(player_speed, Tuning.PLAYER_MOVE_SPEED):
		failures.append("Real uncrowned player speed was %.3f, expected %.3f." % [player_speed, Tuning.PLAYER_MOVE_SPEED])
	if not is_equal_approx(bot_speed, Tuning.BOT_MOVE_SPEED * 0.72):
		failures.append("Real crowned BOT speed was %.3f, expected %.3f." % [bot_speed, Tuning.BOT_MOVE_SPEED * 0.72])
	bot.set_carrier_enabled(false)
	for _frame in range(45):
		await physics_frame
	var restored_speed := Vector2(bot.velocity.x, bot.velocity.z).length()
	print("SPEED_SAMPLE player=%.3f crowned_bot=%.3f restored_bot=%.3f" % [player_speed, bot_speed, restored_speed])
	if not is_equal_approx(restored_speed, Tuning.BOT_MOVE_SPEED):
		failures.append("Real uncrowned BOT speed was %.3f, expected %.3f." % [restored_speed, Tuning.BOT_MOVE_SPEED])
	main.free()
	await process_frame

func _head_overlaps_static(head: HeadSystem) -> bool:
	var shape_node := head.get_node("CollisionShape3D") as CollisionShape3D
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape_node.shape
	query.transform = head.global_transform
	query.collision_mask = head.collision_mask
	query.exclude = [head.get_rid()]
	for hit in head.get_world_3d().direct_space_state.intersect_shape(query, 16):
		if hit.get("collider") is StaticBody3D:
			return true
	return false

func _settle_main(main: Node) -> void:
	await process_frame
	for _frame in range(60):
		await physics_frame
