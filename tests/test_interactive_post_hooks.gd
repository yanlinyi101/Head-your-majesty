extends SceneTree

const MainScene := preload("res://scenes/Main.tscn")

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var main := MainScene.instantiate()
	root.add_child(main)
	await process_frame
	main.get_node("BotBrain").set_physics_process(false)
	main.get_node("PlayerController").set_physics_process(false)
	var actor: CharacterActor = main.get_node("Player")
	actor.get_node("Loadout").equip_limb_pair("fore", "cat")
	actor.get_node("Loadout").equip_limb_pair("hind", "cat")
	actor.set_facing_yaw(-PI / 2.0)
	actor.reset_from_out_of_bounds(Vector3(7.46, 2.5, 7.6))
	var rig: PhysicalRig = actor.get_node("PhysicalRig")
	var hand: HandGrabber = rig.get_node("LeftHandGrabber")
	rig.set_hand_reaching("left", true)
	Input.action_press("grab_left")
	for _frame in range(30):
		await physics_frame
	var post := main.get_node("Arena/RevolutionSquareArt/InteractivePostUpper") as StaticBody3D
	var forward := -actor.global_basis.z
	var shoulder := actor.global_transform * Vector3(-0.36, 0.5, 0.0)
	var ray_start := shoulder - forward * 0.2 - Vector3.UP * 0.35
	var ray_end := rig.get_hand_position("left") + forward * 1.7 - Vector3.UP * 0.4
	var hook_query := PhysicsRayQueryParameters3D.create(ray_start, ray_end)
	hook_query.collision_mask = 1
	hook_query.exclude = [actor.get_rid()]
	var hook_hit := actor.get_world_3d().direct_space_state.intersect_ray(hook_query)
	print("HOOK_SAMPLE actor=", actor.global_position, " hand=", rig.get_hand_position("left"), " start=", ray_start, " end=", ray_end, " hit=", hook_hit.get("collider"))
	var hooked := hand.hooked_surface == post or hand.hook_surface()
	if not hooked or hand.hooked_surface != post:
		failures.append("Cat forepaw did not hook the upper interactive post with the real hook ray.")
	else:
		await physics_frame
		var anchor := hand.hook_position
		var before := actor.global_position
		var radial := before - anchor
		radial.y = 0.0
		var tangent := Vector3(-radial.z, 0.0, radial.x).normalized()
		actor.set_move_direction(tangent)
		for _frame in range(45):
			await physics_frame
		if hand.hooked_surface != post:
			failures.append("Held grab input released the cat's hook before the tangential turn completed.")
		var after := actor.global_position
		var angle_change := absf(wrapf(atan2(after.z - anchor.z, after.x - anchor.x) - atan2(before.z - anchor.z, before.x - anchor.x), -PI, PI))
		if angle_change < 0.05:
			failures.append("Cat remained pinned without a measurable tangential turn around the upper post.")
		var kick_before_y := actor.velocity.y
		actor.request_jump()
		await physics_frame
		if actor.velocity.y <= kick_before_y + 0.25:
			failures.append("Cat hind legs did not produce a wall-kick vertical impulse at the hooked post.")
	hand.release()
	Input.action_release("grab_left")
	actor.set_move_direction(Vector3.ZERO)
	main.free()
	await process_frame
	await _test_wall_kick()
	if failures.is_empty():
		print("INTERACTIVE POST HOOK TESTS PASSED")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)

func _test_wall_kick() -> void:
	var main := MainScene.instantiate()
	root.add_child(main)
	await process_frame
	main.get_node("BotBrain").set_physics_process(false)
	main.get_node("PlayerController").set_physics_process(false)
	var actor: CharacterActor = main.get_node("Player")
	actor.get_node("Loadout").equip_limb_pair("hind", "cat")
	actor.set_facing_yaw(-PI / 2.0)
	actor.reset_from_out_of_bounds(Vector3(7.46, 2.5, 7.2))
	actor.set_move_direction(Vector3.RIGHT)
	var wall_normal := Vector3.ZERO
	for _frame in range(20):
		await physics_frame
		for collision_index in actor.get_slide_collision_count():
			var normal := actor.get_slide_collision(collision_index).get_normal()
			if absf(normal.y) < 0.45:
				wall_normal = normal
	if wall_normal.length_squared() < 0.01:
		failures.append("Wall-kick fixture did not establish a real side collision against the upper post.")
	else:
		actor.request_jump()
		await physics_frame
		if actor.is_on_floor():
			failures.append("Wall-kick fixture did not leave the floor before the second jump input.")
		var prior_y := actor.velocity.y
		actor.request_jump()
		await physics_frame
		var horizontal_velocity := Vector3(actor.velocity.x, 0.0, actor.velocity.z)
		if not actor.get("_wall_kick_contact_used"):
			failures.append("Cat hind legs did not consume the real upper-post wall contact for a kick.")
		if actor.velocity.y <= prior_y + 0.25:
			failures.append("Cat hind-leg wall kick did not increase vertical velocity from %.3f to %.3f." % [prior_y, actor.velocity.y])
		if horizontal_velocity.dot(wall_normal) <= 0.25:
			failures.append("Cat hind-leg wall kick did not launch outward along wall normal %s (velocity %s)." % [wall_normal, horizontal_velocity])
		print("WALL_KICK_SAMPLE normal=", wall_normal, " velocity=", horizontal_velocity, " vertical=", actor.velocity.y, " used=", actor.get("_wall_kick_contact_used"))
	main.free()
	await process_frame

