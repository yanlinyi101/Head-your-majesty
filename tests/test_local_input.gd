extends SceneTree

const TeamScene := preload("res://scenes/TeamMain.tscn")

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	root.size = Vector2i(1280, 720)
	root.gui_disable_input = false
	var game := TeamScene.instantiate()
	root.add_child(game)
	for brain in get_nodes_in_group("bot_brains"):
		brain.set_physics_process(false)
		brain.set_process(false)
	for actor: CharacterActor in game.actors:
		if actor.is_bot:
			actor.reset_from_out_of_bounds(game.spawn_positions.get(actor, actor.global_position))
	await process_frame
	for _frame in 90:
		await physics_frame
	var local_players = game.get_node("LocalPlayers")
	if not local_players.join_device(0) or not local_players.join_device(1):
		failures.append("LocalPlayers could not admit two gamepads.")
		_finish(game)
		return
	var keyboard = game.get_node("PlayerController")
	var pad_zero = local_players.controllers_by_device[0]
	var pad_one = local_players.controllers_by_device[1]
	var player: CharacterActor = game.get_node("Player")
	var actor_zero: CharacterActor = game.get_node("ally_1")
	var actor_one: CharacterActor = game.get_node("Bot")
	if not _has_property(pad_zero, "device_id") or not _has_property(pad_one, "device_id"):
		failures.append("Pad controllers are missing the device_id property.")
	elif int(pad_zero.get("device_id")) != 0 or int(pad_one.get("device_id")) != 1:
		failures.append("Pad controllers did not retain their assigned device ids.")
	var player_start := player.global_position
	var zero_start := actor_zero.global_position
	var one_start := actor_one.global_position
	await _joy_motion(1, JOY_AXIS_LEFT_Y, -1.0)
	for _frame in 24:
		await physics_frame
	if actor_one.global_position.distance_to(one_start) < 0.25:
		failures.append("Gamepad 1 left-stick movement did not move its assigned actor.")
	if actor_zero.global_position.distance_to(zero_start) > 0.08 or player.global_position.distance_to(player_start) > 0.08:
		failures.append("Gamepad 1 movement leaked to another local actor.")
	await _joy_motion(1, JOY_AXIS_LEFT_Y, 0.1)
	await physics_frame
	if actor_one.desired_direction.length_squared() > 0.0001:
		failures.append("The left-stick deadzone did not neutralize a small axis value.")
	await _joy_motion(1, JOY_AXIS_LEFT_Y, 0.0)
	await _joy_motion(0, JOY_AXIS_LEFT_X, 0.14)
	await _joy_motion(0, JOY_AXIS_LEFT_Y, -0.14)
	await physics_frame
	if actor_zero.desired_direction.length_squared() < 0.01:
		failures.append("Per-axis updates lost a diagonal vector above the combined deadzone.")
	await _joy_motion(0, JOY_AXIS_LEFT_X, 1.0)
	await _joy_motion(0, JOY_AXIS_LEFT_Y, 1.0)
	await _joy_motion(0, JOY_AXIS_LEFT_Y, 0.0)
	var raw_move: Vector2 = pad_zero.get("_move_raw")
	if not is_equal_approx(raw_move.x, 1.0):
		failures.append("Changing one stick axis mutated the other raw axis value.")
	await _joy_motion(0, JOY_AXIS_LEFT_X, 0.0)
	await _joy_motion(0, JOY_AXIS_LEFT_Y, 0.0)
	var zero_yaw: float = float(pad_zero.get("_yaw"))
	var one_yaw: float = float(pad_one.get("_yaw"))
	await _joy_motion(0, JOY_AXIS_RIGHT_X, 1.0)
	for _frame in 24:
		await physics_frame
	if absf(wrapf(pad_zero._yaw - zero_yaw, -PI, PI)) < 0.1 or absf(wrapf(pad_one._yaw - one_yaw, -PI, PI)) > 0.01:
		failures.append("Right-stick look was not routed only to gamepad 0.")
	await _joy_motion(0, JOY_AXIS_RIGHT_X, 0.0)
	var left_block := RigidBody3D.new()
	left_block.name = "PadZeroGrabBlock"
	left_block.add_to_group("grabbable")
	left_block.collision_layer = 1
	left_block.collision_mask = 1
	var block_shape := CollisionShape3D.new()
	var block_box := BoxShape3D.new()
	block_box.size = Vector3(0.24, 0.24, 0.24)
	block_shape.shape = block_box
	left_block.add_child(block_shape)
	game.add_child(left_block)
	left_block.global_position = actor_zero.get_node("PhysicalRig").get_hand_position("left") + Vector3(0.0, -0.1, 0.0)
	await physics_frame
	await _joy_motion(0, JOY_AXIS_TRIGGER_LEFT, 1.0)
	for _frame in 3:
		await physics_frame
	if not actor_zero.get_node("PhysicalRig").left_hand_reaching or actor_one.get_node("PhysicalRig").left_hand_reaching or player.get_node("PhysicalRig").left_hand_reaching:
		failures.append("Left trigger grip was not limited to the matching pad actor.")
	if actor_zero.get_node("PhysicalRig/LeftHandGrabber").held_body != left_block or actor_one.get_node("PhysicalRig/LeftHandGrabber").held_body == left_block or player.get_node("PhysicalRig/LeftHandGrabber").held_body == left_block:
		failures.append("The physical grab did not stay with the gamepad that held its trigger.")
	await _joy_motion(0, JOY_AXIS_TRIGGER_LEFT, -1.0)
	for _frame in 2:
		await physics_frame
	if actor_zero.get_node("PhysicalRig").left_hand_reaching:
		failures.append("Releasing the left trigger did not release its hand reach.")
	await _joy_button(0, JOY_BUTTON_LEFT_SHOULDER, true)
	await physics_frame
	if not actor_zero.get_node("PhysicalRig").raised:
		failures.append("LB did not raise the assigned pad actor's arms.")
	await _joy_button(0, JOY_BUTTON_LEFT_SHOULDER, false)
	await physics_frame
	if actor_zero.get_node("PhysicalRig").raised:
		failures.append("Releasing LB left the pad actor's arms raised.")
	await _test_pad_ability_buttons(actor_one, game)
	await _test_focus_and_disconnect(game, local_players, keyboard, pad_zero, pad_one, actor_zero, actor_one)
	_finish(game)

func _test_pad_ability_buttons(actor: CharacterActor, game: Node) -> void:
	actor.reset_from_out_of_bounds(game.spawn_positions.get(actor, actor.global_position))
	for _frame in 90:
		await physics_frame
		if actor.is_on_floor():
			break
	if not actor.is_on_floor():
		failures.append("Pad jump fixture did not settle on the floor.")
	await _joy_button(1, JOY_BUTTON_A, true)
	await physics_frame
	await _joy_button(1, JOY_BUTTON_A, false)
	if actor.velocity.y <= 0.0:
		failures.append("A did not start the assigned pad actor's jump.")
	for _frame in 50:
		await physics_frame
		if actor.is_on_floor():
			break
	for slot in CharacterLoadout.SLOTS:
		actor.get_node("Loadout").set_part(slot, "eagle")
	actor.add_rune_energy(100.0)
	for slot in CharacterLoadout.SLOTS:
		actor.get_node("Loadout").set_part(slot, "cat")
	var wheel = instance_from_id(actor.get_meta(&"ultra_wheel_spinning"))
	wheel._process(wheel.SPIN)
	await _joy_button(1, JOY_BUTTON_Y, true)
	await physics_frame
	await _joy_button(1, JOY_BUTTON_Y, false)
	if actor.abilities.state.active_species != "eagle":
		failures.append("Y did not release the assigned pad actor's stored Eagle Ultra.")
	await _joy_motion(1, JOY_AXIS_LEFT_Y, -1.0)
	await physics_frame
	if actor.abilities._flight_direction.length_squared() < 0.5:
		failures.append("Left-stick flight direction did not reach the pad actor during Eagle Ultra.")
	await _joy_motion(1, JOY_AXIS_LEFT_Y, 0.0)
	actor.reset_from_out_of_bounds(game.spawn_positions.get(actor, actor.global_position))
	for _frame in 90:
		await physics_frame
		if actor.is_on_floor():
			break
	await _joy_button(1, JOY_BUTTON_B, true)
	await physics_frame
	await _joy_button(1, JOY_BUTTON_B, false)
	if actor.action_state != CharacterActor.ActionState.DIVING or not actor.is_lunging():
		failures.append("B did not start the ordinary lunge for the assigned pad actor.")
	for _frame in 30:
		await physics_frame
		if actor.is_on_floor():
			break
	actor.reset_from_out_of_bounds(game.spawn_positions.get(actor, actor.global_position))
	for _frame in 6:
		await physics_frame
	actor.get_node("Loadout").set_part("fore_left", "crab")
	actor.get_node("Loadout").set_part("fore_right", "crab")
	await _joy_button(1, JOY_BUTTON_X, true)
	await physics_frame
	await _joy_button(1, JOY_BUTTON_X, false)
	if actor.abilities.ram_crab._crab_guard_remaining <= 0.0:
		failures.append("X did not route the forelimb skill to the assigned crab pair.")
	actor.get_node("Loadout").set_part("head", "cat")
	actor.get_node("Loadout").set_part("fore_left", "cat")
	actor.get_node("Loadout").set_part("fore_right", "cat")
	await physics_frame
	actor.reset_from_out_of_bounds(game.spawn_positions.get(actor, actor.global_position))
	for _frame in 6:
		await physics_frame
	for slot in CharacterLoadout.SLOTS:
		actor.get_node("Loadout").set_part(slot, "eagle")
	actor.add_rune_energy(100.0)
	wheel = instance_from_id(actor.get_meta(&"ultra_wheel_spinning"))
	wheel._process(wheel.SPIN)
	await _joy_button(1, JOY_BUTTON_Y, true)
	await physics_frame
	await _joy_button(1, JOY_BUTTON_Y, false)
	var head := game.get_node("KingHead")
	head.global_position = actor.global_position + Vector3(0.0, 20.0, 0.0)
	head.mark_landed()
	await _joy_button(1, JOY_BUTTON_RIGHT_SHOULDER, true)
	await physics_frame
	await _joy_button(1, JOY_BUTTON_RIGHT_SHOULDER, false)
	if not actor.abilities.state.eagle_grab_chance_used or actor.abilities.head_abilities.feedback == "":
		failures.append("RB did not route the talon attempt to the assigned pad actor.")

func _test_focus_and_disconnect(game: Node, local_players: Node, keyboard: Node, pad_zero: Node, pad_one: Node, actor_zero: CharacterActor, actor_one: CharacterActor) -> void:
	# The preceding ability case ends with Eagle Ultra and an eagle head.
	# Start the queued ordinary A/B cancellation case standing on the floor.
	actor_one.reset_from_out_of_bounds(game.spawn_positions[actor_one])
	actor_one.get_node("Loadout").set_part("head", "cat")
	for _frame in 90:
		await physics_frame
		await process_frame
		if actor_one.is_on_floor() and actor_one.action_state == CharacterActor.ActionState.STANDING:
			break
	if not actor_one.is_on_floor() or actor_one.action_state != CharacterActor.ActionState.STANDING:
		failures.append("Queued pause input fixture did not settle standing on the floor.")
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.physical_keycode = KEY_ESCAPE
	escape.pressed = true
	root.push_input(escape, true)
	await process_frame
	if keyboard.input_active or not pad_zero.input_active or not pad_one.input_active:
		failures.append("Keyboard Escape disabled a gamepad controller.")
	await _joy_motion(1, JOY_AXIS_LEFT_X, 1.0)
	await physics_frame
	pad_one._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await physics_frame
	if pad_one.input_active or actor_one.desired_direction.length_squared() > 0.0001:
		failures.append("Focus-out left pad movement active.")
	pad_one._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	await physics_frame
	if not pad_one.input_active or actor_one.desired_direction.length_squared() > 0.0001:
		failures.append("Focus-in restored stale pad movement instead of a neutral state.")
	var queued_jump := InputEventJoypadButton.new()
	queued_jump.device = 1
	queued_jump.button_index = JOY_BUTTON_A
	queued_jump.pressed = true
	root.push_input(queued_jump, true)
	var queued_lunge := InputEventJoypadButton.new()
	queued_lunge.device = 1
	queued_lunge.button_index = JOY_BUTTON_B
	queued_lunge.pressed = true
	root.push_input(queued_lunge, true)
	var pause_key := InputEventKey.new()
	pause_key.keycode = KEY_F6
	pause_key.physical_keycode = KEY_F6
	pause_key.pressed = true
	root.push_input(pause_key, true)
	for _frame in 5:
		await process_frame
		if not pad_zero.input_active and not pad_one.input_active:
			break
	if pad_zero.input_active or pad_one.input_active or actor_zero.desired_direction.length_squared() > 0.0001:
		failures.append("Pausing did not neutralize local controllers (active=%s/%s move=%s/%s)." % [pad_zero.input_active, pad_one.input_active, actor_zero.desired_direction, actor_one.desired_direction])
	if actor_one.wants_jump or actor_one.wants_lunge:
		failures.append("Pause retained a queued pad jump or lunge action.")
	var pause_release := InputEventKey.new()
	pause_release.keycode = KEY_F6
	pause_release.physical_keycode = KEY_F6
	pause_release.pressed = false
	root.push_input(pause_release, true)
	await process_frame
	pause_key = InputEventKey.new()
	pause_key.keycode = KEY_F6
	pause_key.physical_keycode = KEY_F6
	pause_key.pressed = true
	root.push_input(pause_key, true)
	for _frame in 5:
		await process_frame
		if pad_zero.input_active and pad_one.input_active:
			break
	if not pad_zero.input_active or not pad_one.input_active or actor_one.desired_direction.length_squared() > 0.0001:
		failures.append("Resume restored stale pad input or left a pad disabled.")
	await physics_frame
	if actor_one.action_state == CharacterActor.ActionState.DIVING or actor_one.velocity.y > 1.0:
		failures.append("Resuming after pause applied a queued pad jump or lunge.")
	local_players.leave_device(0)
	if local_players.controllers_by_device.has(0) or not pad_one.input_active:
		failures.append("Disconnecting one pad disturbed the other pad controller.")
	await _joy_motion(1, JOY_AXIS_LEFT_X, 0.0)
	await _joy_motion(1, JOY_AXIS_LEFT_Y, 1.0)
	await physics_frame
	if actor_one.desired_direction.length_squared() < 0.5:
		failures.append("The remaining pad stopped controlling its actor after another pad disconnected.")
	await _joy_motion(1, JOY_AXIS_LEFT_Y, 0.0)

func _joy_motion(device_id: int, axis: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = device_id
	event.axis = axis
	event.axis_value = value
	root.push_input(event, true)
	await physics_frame
	await process_frame

func _joy_button(device_id: int, button: JoyButton, pressed: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.device = device_id
	event.button_index = button
	event.pressed = pressed
	root.push_input(event, true)
	await physics_frame
	await process_frame

func _finish(game: Node) -> void:
	if failures.is_empty():
		print("LOCAL INPUT TESTS PASSED")
		game.free()
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		game.free()
		quit(1)

func _has_property(object: Object, property_name: String) -> bool:
	for info in object.get_property_list():
		if str(info.get("name", "")) == property_name:
			return true
	return false
