extends SceneTree

const ArenaScene := preload("res://scenes/Arena.tscn")
const MainScene := preload("res://scenes/Main.tscn")
const CharacterActorScript := preload("res://scripts/characters/character_actor.gd")

var failures: Array[String] = []

func _initialize() -> void:
	await _check_scene_contract()
	await _check_lunge_path_blocking()
	if failures.is_empty():
		print("INTERACTIVE POST TESTS PASSED")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)

func _check_scene_contract() -> void:
	var arena := ArenaScene.instantiate()
	root.add_child(arena)
	await physics_frame
	var art := arena.get_node_or_null("RevolutionSquareArt") as Node3D
	if art == null:
		failures.append("Interactive post test requires the shared RevolutionSquareArt scene.")
	else:
		_check_post(art, "InteractivePostUpper", Vector3(8.25, 1.45, 7.2), "upper")
		_check_post(art, "InteractivePostLower", Vector3(8.05, 0.25, 25.7), "lower")
	arena.free()
	await process_frame

func _check_post(art: Node3D, node_name: String, expected: Vector3, label: String) -> void:
	var post := art.get_node_or_null(node_name) as StaticBody3D
	if post == null:
		failures.append("Missing %s interactive post body." % label)
		return
	if not post.global_position.is_equal_approx(expected):
		failures.append("%s interactive post moved to %s; expected %s." % [label, post.global_position, expected])
	if post.collision_layer & 16 == 0:
		failures.append("%s interactive post must expose the dedicated lunge blocker layer." % label)
	var visual := post.get_node_or_null("Visual") as Node3D
	if visual == null or not visual.is_visible_in_tree():
		failures.append("%s interactive post must expose a visible shared visual." % label)
	var imported_root := visual.get_node_or_null("InteractivePost") as Node3D if visual != null else null
	var sign := imported_root.get_node_or_null("Sign") as Node3D if imported_root != null else null
	var flag := imported_root.get_node_or_null("Flag") as Node3D if imported_root != null else null
	if sign == null or flag == null:
		failures.append("%s interactive post must retain separate Sign and Flag visual subtrees." % label)
	elif label == "upper" and (not sign.visible or flag.visible):
		failures.append("Upper interactive post must show only its sign subtree.")
	elif label == "lower" and (sign.visible or not flag.visible):
		failures.append("Lower interactive post must show only its flag subtree.")
	var shapes := post.find_children("*", "CollisionShape3D", true, false)
	if shapes.size() < 3:
		failures.append("%s interactive post needs separate foot, shaft, and cap collision shapes." % label)
	else:
		var foot := post.get_node("Foot").shape as BoxShape3D
		var shaft := post.get_node("Shaft").shape as BoxShape3D
		if foot.size.x >= shaft.size.x or foot.size.z >= shaft.size.z:
			failures.append("%s interactive post foot must be narrower than its shaft." % label)

func _check_lunge_path_blocking() -> void:
	var main := MainScene.instantiate()
	root.add_child(main)
	await physics_frame
	main.set_process(false)
	main.set_physics_process(false)
	var attacker: CharacterActorScript = main.get_node("Player")
	var target: CharacterActorScript = main.get_node("Bot")
	attacker.set_physics_process(false)
	target.set_physics_process(false)
	main.get_node("BotBrain").set_physics_process(false)
	main.get_node("PlayerController").set_physics_process(false)
	var blocked_hits := [0]
	target.lunge_hit.connect(func(_attacker, _target, _impact): blocked_hits[0] += 1)
	attacker.reset_from_out_of_bounds(Vector3(7.55, 2.5, 7.2))
	target.reset_from_out_of_bounds(Vector3(8.65, 2.5, 7.2))
	attacker._locked_lunge_direction = Vector3.RIGHT
	attacker._lunge_time_remaining = 0.2
	attacker._pre_move_velocity = Vector3(12.0, 0.0, 0.0)
	main._check_lunge_contacts()
	if blocked_hits[0] != 0 or attacker._lunge_targets.size() != 0:
		failures.append("A straight lunge whose segment is blocked by the upper post must not hit behind it.")

	var clear_hits := [0]
	target.lunge_hit.connect(func(_attacker, _target, _impact): clear_hits[0] += 1)
	attacker.reset_from_out_of_bounds(Vector3(7.55, 2.5, 5.5))
	target.reset_from_out_of_bounds(Vector3(8.65, 2.5, 5.5))
	attacker.clear_lunge_contacts()
	attacker._locked_lunge_direction = Vector3.RIGHT
	attacker._lunge_time_remaining = 0.2
	attacker._pre_move_velocity = Vector3(12.0, 0.0, 0.0)
	main._check_lunge_contacts()
	if clear_hits[0] != 1:
		failures.append("A straight lunge on the clear side of the post must retain its hit.")

	var over_hits := [0]
	target.lunge_hit.connect(func(_attacker, _target, _impact): over_hits[0] += 1)
	attacker.reset_from_out_of_bounds(Vector3(7.55, 4.9, 7.2))
	target.reset_from_out_of_bounds(Vector3(8.65, 4.9, 7.2))
	attacker.clear_lunge_contacts()
	attacker._locked_lunge_direction = Vector3.RIGHT
	attacker._lunge_time_remaining = 0.2
	attacker._pre_move_velocity = Vector3(12.0, 0.0, 0.0)
	main._check_lunge_contacts()
	if over_hits[0] != 1:
		failures.append("A lunge whose straight path clears the post top must retain its hit.")
	main.free()
	await process_frame

