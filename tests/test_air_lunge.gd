extends SceneTree

const CharacterScene := preload("res://scenes/Character.tscn")

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	await _test_air_lunge_after_jump("cat")
	await _test_air_lunge_after_jump("eagle")
	await _test_air_lunge_while_falling()
	await _test_air_lunge_after_walkoff()
	await _test_ground_launch_consumes_air_budget()
	if failures.is_empty():
		print("PASS test_air_lunge")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)

func _test_air_lunge_after_jump(head: String) -> void:
	var world := Node3D.new()
	root.add_child(world)
	var floor_body := StaticBody3D.new()
	floor_body.position.y = -0.5
	world.add_child(floor_body)
	var floor_shape := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(30.0, 1.0, 30.0)
	floor_shape.shape = floor_box
	floor_body.add_child(floor_shape)
	var actor = CharacterScene.instantiate()
	world.add_child(actor)
	actor.position.y = 0.6
	actor.set_facing_yaw(0.0)
	actor.get_node("Loadout").set_part("head", head)
	for _frame in 5:
		await physics_frame
	if not actor.is_on_floor():
		failures.append("%s air lunge fixture did not settle on the floor." % head)
		world.free()
		await process_frame
		return

	actor.request_jump()
	await physics_frame
	if actor.is_on_floor() or actor.velocity.y <= 0.0:
		failures.append("%s air lunge fixture did not enter the jump ascent." % head)
		world.free()
		await process_frame
		return
	var incoming_vertical_velocity: float = actor.velocity.y
	var before_lunge_position: Vector3 = actor.global_position
	actor.request_lunge()
	await physics_frame
	if actor.action_state != actor.ActionState.DIVING or not actor.is_lunging():
		failures.append("%s ordinary lunge request during a real jump did not enter DIVING." % head)
	else:
		var expected_y: float = incoming_vertical_velocity + actor.get_gravity().y * (1.0 / Engine.physics_ticks_per_second)
		if absf(actor.velocity.y - expected_y) > 0.08:
			failures.append("%s air lunge changed vertical velocity beyond natural gravity (expected %.3f, got %.3f)." % [head, expected_y, actor.velocity.y])
		if actor.global_position.y <= before_lunge_position.y:
			failures.append("%s air lunge stopped the natural jump ascent." % head)
		await physics_frame
		var locked_direction: Vector3 = actor._locked_lunge_direction
		actor.set_facing_yaw(PI * 0.5)
		if actor._locked_lunge_direction.dot(locked_direction) < 0.99:
			failures.append("%s air lunge did not keep its launch direction locked." % head)
		if actor.global_basis.y.dot(Vector3.UP) > 0.995:
			failures.append("%s air lunge did not pitch the actor forward." % head)
		var launched_vertical_velocity: float = actor.velocity.y
		for _frame in 12:
			actor.request_lunge()
			await physics_frame
			var expected_repeated_y: float = launched_vertical_velocity + actor.get_gravity().y * (1.0 / Engine.physics_ticks_per_second)
			if absf(actor.velocity.y - expected_repeated_y) > 0.08:
				failures.append("%s repeated airborne request changed vertical velocity beyond gravity (expected %.3f, got %.3f)." % [head, expected_repeated_y, actor.velocity.y])
				break
			launched_vertical_velocity = actor.velocity.y
		if actor._lunge_cooldown_remaining <= 0.0:
			failures.append("%s air lunge did not start the ordinary lunge cooldown." % head)
		while actor._lunge_cooldown_remaining > 0.0 and not actor.is_on_floor():
			actor.action_state = actor.ActionState.STANDING
			actor._lunge_time_remaining = 0.0
			actor._action_time = 0.0
			await physics_frame
		if not actor.is_on_floor():
			actor.action_state = actor.ActionState.STANDING
			actor.basis = Basis(Vector3.UP, actor._yaw)
			actor.request_lunge()
			await physics_frame
			if actor.is_lunging():
				failures.append("%s allowed another ordinary lunge before landing after an in-air recovery." % head)

	world.free()
	await process_frame

func _test_air_lunge_while_falling() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var floor_body := StaticBody3D.new()
	floor_body.position.y = -0.5
	world.add_child(floor_body)
	var floor_shape := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(30.0, 1.0, 30.0)
	floor_shape.shape = floor_box
	floor_body.add_child(floor_shape)
	var actor = CharacterScene.instantiate()
	world.add_child(actor)
	actor.position.y = 0.6
	for _frame in 5:
		await physics_frame
	actor.request_jump()
	await physics_frame
	while actor.velocity.y >= 0.0:
		await physics_frame
	var incoming_vertical_velocity: float = actor.velocity.y
	actor.request_lunge()
	await physics_frame
	if actor.action_state != actor.ActionState.DIVING or not actor.is_lunging():
		failures.append("Ordinary lunge request during a jump descent did not enter DIVING.")
	else:
		var expected_y: float = incoming_vertical_velocity + actor.get_gravity().y * (1.0 / Engine.physics_ticks_per_second)
		if absf(actor.velocity.y - expected_y) > 0.08 or actor.velocity.y >= 0.0:
			failures.append("Descending air lunge changed or reversed natural vertical motion (expected %.3f, got %.3f)." % [expected_y, actor.velocity.y])
	world.free()
	await process_frame

func _test_air_lunge_after_walkoff() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var floor_body := StaticBody3D.new()
	floor_body.position.y = -0.5
	world.add_child(floor_body)
	var floor_shape := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(2.0, 1.0, 4.0)
	floor_shape.shape = floor_box
	floor_body.add_child(floor_shape)
	var actor = CharacterScene.instantiate()
	world.add_child(actor)
	actor.position = Vector3(0.0, 0.6, 0.0)
	for _frame in 5:
		await physics_frame
	if not actor.is_on_floor():
		failures.append("Walk-off air lunge fixture did not settle on the platform.")
		world.free()
		await process_frame
		return
	actor.set_move_direction(Vector3.RIGHT)
	for _frame in 40:
		await physics_frame
		if not actor.is_on_floor():
			break
	if actor.is_on_floor():
		failures.append("Walk-off air lunge fixture did not leave its platform.")
	else:
		actor.request_lunge()
		await physics_frame
		if actor.action_state != actor.ActionState.DIVING or not actor.is_lunging():
			failures.append("Ordinary lunge request after walking off an edge did not enter DIVING.")
	world.free()
	await process_frame

func _test_ground_launch_consumes_air_budget() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var floor_body := StaticBody3D.new()
	floor_body.position = Vector3(0.0, 2.5, 0.0)
	world.add_child(floor_body)
	var floor_shape := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(2.0, 1.0, 2.0)
	floor_shape.shape = floor_box
	floor_body.add_child(floor_shape)
	var actor = CharacterScene.instantiate()
	world.add_child(actor)
	actor.position = Vector3(0.0, 3.6, 0.5)
	for _frame in 8:
		await physics_frame
	if not actor.is_on_floor():
		failures.append("Ground-lunge budget fixture did not settle on its raised platform.")
		world.free()
		await process_frame
		return
	actor.request_lunge()
	await physics_frame
	if actor.action_state != actor.ActionState.DIVING or not actor._air_lunge_used:
		failures.append("Ground lunge did not consume the ordinary lunge allowance for its airtime.")
	for _frame in 150:
		await physics_frame
		if not actor.is_on_floor() and actor._lunge_cooldown_remaining <= 0.0:
			break
	if actor.is_on_floor() or actor._lunge_cooldown_remaining > 0.0 or not actor._air_lunge_used:
		failures.append("Leaving the platform must preserve the spent air lunge through cooldown.")
	actor.request_lunge()
	await physics_frame
	if actor.is_lunging() or actor.action_state == actor.ActionState.STANDING:
		failures.append("A cat head restored a second lunge or righted its wearer before landing.")
	world.free()
	await process_frame
