extends SceneTree

const Practice := preload("res://scenes/AbilityPlaytest.tscn")

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	await _run_pillar_turn("left", 3)
	await _run_pillar_turn("left", 45)
	await _run_pillar_turn("right", 45)
	await _test_two_paws()
	await _test_team_post()
	# The dummy audio driver releases the last fixture's streams in real time.
	OS.delay_msec(300)
	await process_frame
	await process_frame
	for failure in failures:
		push_error(failure)
	print("CAT HOOK BOOST TESTS PASSED" if failures.is_empty() else "CAT HOOK BOOST TESTS FAILED")
	quit(0 if failures.is_empty() else 1)

func _run_pillar_turn(side: String, moving_ticks: int) -> void:
	var game := Practice.instantiate()
	root.add_child(game)
	await process_frame
	game.get_node("PlayerController").set_physics_process(false)
	var actor: CharacterActor = game.player
	var other_side := "right" if side == "left" else "left"
	actor.get_node("Loadout").set_part("fore_" + other_side, "eagle")
	var pillar := game.get_node("AbilityTestArena/HookPillar") as StaticBody3D
	var hand := actor.get_node("PhysicalRig/" + side.capitalize() + "HandGrabber") as HandGrabber
	var x_offset := 0.4 if side == "left" else -0.4
	actor.set_facing_yaw(0.0)
	actor.reset_from_out_of_bounds(pillar.global_position + Vector3(x_offset, -1.1, 1.5))
	for tick in 30:
		await physics_frame
	Input.action_press("grab_" + side)
	for tick in 45:
		await physics_frame
	if hand.hooked_surface != pillar:
		failures.append("%s forepaw failed to latch the practice pillar" % side)
	else:
		var path := 0.0
		for tick in moving_ticks:
			var before := actor.global_position
			var radial := before - hand.hook_position
			var tangent := Vector3(radial.z, 0.0, -radial.x)
			actor.set_move_direction(tangent if side == "left" else -tangent)
			await physics_frame
			var step := actor.global_position - before
			path += Vector2(step.x, step.z).length()
		Input.action_release("grab_" + side)
		var exit_direction := Vector3.BACK if actor.global_position.z >= pillar.global_position.z else Vector3.FORWARD
		actor.set_move_direction(exit_direction)
		await physics_frame
		if hand.hooked_surface != null:
			failures.append("%s forepaw remained attached after release" % side)
		var speeds: Array[float] = []
		for tick in 135:
			var before := actor.global_position
			await physics_frame
			if tick in [59, 119, 120, 134]:
				speeds.append((actor.global_position - before).dot(exit_direction) * Engine.physics_ticks_per_second)
		var expected := 7.8 if moving_ticks == 45 else 6.0
		print("PILLAR RUN side=%s path=%.3fm release speeds at 1.00/2.00/2.02/2.25s=%s" % [side, path, speeds])
		if (path >= 0.75) != (moving_ticks == 45):
			failures.append("Unexpected pillar path length %.3f" % path)
		var first_deceleration := move_toward(expected, 6.0, Tuning.PLAYER_ACCELERATION / Engine.physics_ticks_per_second)
		if absf(speeds[0] - expected) > 0.04 or absf(speeds[1] - expected) > 0.04 or absf(speeds[2] - first_deceleration) > 0.04 or absf(speeds[3] - 6.0) > 0.04:
			failures.append("Wrong post-release speeds for %s over %.3fm: %s" % [side, path, speeds])
	Input.action_release("grab_" + side)
	game.free()
	await process_frame

func _test_two_paws() -> void:
	var game := Practice.instantiate()
	root.add_child(game)
	await process_frame
	game.get_node("PlayerController").set_physics_process(false)
	var actor: CharacterActor = game.player
	var pillar := game.get_node("AbilityTestArena/HookPillar") as StaticBody3D
	var left := actor.get_node("PhysicalRig/LeftHandGrabber") as HandGrabber
	var right := actor.get_node("PhysicalRig/RightHandGrabber") as HandGrabber
	actor.set_facing_yaw(0.0)
	actor.reset_from_out_of_bounds(pillar.global_position + Vector3(0.0, -1.1, 1.5))
	actor.set_carrier_enabled(true)
	for tick in 30:
		await physics_frame
	Input.action_press("grab_left")
	Input.action_press("grab_right")
	for tick in 30:
		await physics_frame
	if left.hooked_surface != pillar or right.hooked_surface != pillar:
		failures.append("Two-paw fixture did not hook the pillar with both hands")
	else:
		for tick in 60:
			var radial := actor.global_position - left.hook_position
			actor.set_move_direction(Vector3(radial.z, 0.0, -radial.x))
			await physics_frame
		Input.action_release("grab_left")
		actor.set_move_direction(Vector3.ZERO)
		for tick in 135:
			await physics_frame
		if right.hooked_surface != pillar or left.hooked_surface != null or not is_equal_approx(actor.abilities.walk_speed_multiplier(), 1.3):
			failures.append("One remaining hooked paw should retain a single boost while crowned")
		Input.action_release("grab_right")
		await physics_frame
		actor.set_carrier_enabled(false)
		actor.add_rune_energy(100.0)
		var wheel = instance_from_id(actor.get_meta(&"ultra_wheel_spinning"))
		wheel._process(wheel.SPIN)
		if not actor.request_ultra() or not is_equal_approx(actor.abilities.walk_speed_multiplier(), 1.5):
			failures.append("Cat Ultra should use its own higher walking speed")
		actor.reset_from_out_of_bounds(Vector3.ZERO)
		if actor.abilities.walk_speed_multiplier() != 1.0:
			failures.append("Respawn retained a hook or Ultra boost")
	Input.action_release("grab_left")
	Input.action_release("grab_right")
	game.free()
	await process_frame

func _test_team_post() -> void:
	var game := preload("res://scenes/TeamMain.tscn").instantiate()
	root.add_child(game)
	await process_frame
	for brain in get_nodes_in_group("bot_brains"):
		brain.set_physics_process(false)
	var actor: CharacterActor = game.player
	var hand := actor.get_node("PhysicalRig/LeftHandGrabber") as HandGrabber
	var post := game.get_node("Arena/RevolutionSquareArt/InteractivePostUpper")
	actor.get_node("Loadout").set_part("fore_left", "cat")
	game.get_node("PlayerController")._yaw = -PI / 2.0
	actor.set_facing_yaw(-PI / 2.0)
	actor.reset_from_out_of_bounds(Vector3(7.46, 2.5, 7.6))
	for tick in 30:
		await physics_frame
	Input.action_press("grab_left")
	for tick in 30:
		await physics_frame
	if hand.hooked_surface != post:
		failures.append("Team player could not hook the notice post")
	Input.action_press("move_left")
	for tick in 36:
		await physics_frame
	Input.action_release("move_left")
	Input.action_release("grab_left")
	Input.action_press("move_back")
	for tick in 60:
		await physics_frame
	var before := actor.global_position
	await physics_frame
	var speed := (before.x - actor.global_position.x) * Engine.physics_ticks_per_second
	print("TEAM POST keyboard turn, speed one second after release: %.3f m/s" % speed)
	if hand.hooked_surface != null or absf(speed - 7.8) > 0.04:
		failures.append("Turning past the team arena post failed to carry speed into the exit lane")
	Input.action_release("move_back")
	game.free()
	await process_frame
