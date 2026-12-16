extends SceneTree

const MainScene := preload("res://scenes/Main.tscn")
const CharacterActorScript := preload("res://scripts/characters/character_actor.gd")

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	_test_keyboard_bindings()
	var main := MainScene.instantiate()
	root.add_child(main)
	await process_frame
	main.get_node("BotBrain").set_physics_process(false)
	var actor = main.get_node("Player")
	await _settle_actor(actor, main)
	if not actor.is_on_floor():
		failures.append("Keyboard air-action fixture did not settle on the floor.")
	else:
		await _press_key(KEY_SPACE, true)
		await physics_frame
		await _press_key(KEY_SPACE, false)
		if actor.is_on_floor() or actor.velocity.y <= 0.0:
			failures.append("Raw Space input did not start the keyboard actor's jump.")
		else:
			await _press_key(KEY_C, true)
			await physics_frame
			await _press_key(KEY_C, false)
			if actor.action_state != CharacterActorScript.ActionState.DIVING or not actor.is_lunging():
				failures.append("Raw Space then C did not start the ordinary airborne lunge.")

	actor.reset_from_out_of_bounds(main.spawn_positions.get(actor, actor.global_position))
	await _settle_actor(actor, main)
	actor.get_node("Loadout").set_part("head", "eagle")
	if actor.is_on_floor():
		await _press_key(KEY_C, true)
		await physics_frame
		await _press_key(KEY_C, false)
		if actor.action_state != CharacterActorScript.ActionState.DIVING or not actor.is_lunging():
			failures.append("Grounded Eagle C did not use the ordinary lunge.")
	else:
		failures.append("Grounded Eagle lunge fixture did not settle on the floor.")
	actor.reset_from_out_of_bounds(main.spawn_positions.get(actor, actor.global_position))
	await _settle_actor(actor, main)
	actor.get_node("Loadout").set_part("head", "eagle")
	if actor.is_on_floor():
		await _press_key(KEY_SPACE, true)
		await physics_frame
		await _press_key(KEY_SPACE, false)
		await _press_key(KEY_C, true)
		await physics_frame
		await _press_key(KEY_C, false)
		if not actor.is_lunging():
			failures.append("Retired ordinary Eagle-head dive is still active.")
	else:
		failures.append("Eagle air-action fixture did not settle on the floor.")

	actor.reset_from_out_of_bounds(main.spawn_positions.get(actor, actor.global_position))
	await _settle_actor(actor, main)
	actor.get_node("Loadout").set_part("head", "")
	if actor.is_on_floor():
		for keycode in [KEY_E, KEY_CTRL, KEY_SHIFT]:
			await _press_key(keycode, true)
			await physics_frame
			await _press_key(keycode, false)
			if actor.action_state != CharacterActorScript.ActionState.STANDING or actor.wants_lunge:
				failures.append("Unbound E, Ctrl, or Shift unexpectedly triggered a dive.")
				break
		await _press_key(KEY_SPACE, true)
		await physics_frame
		await _press_key(KEY_SPACE, false)
		await _press_key(KEY_C, true)
		await physics_frame
		await _press_key(KEY_C, false)
		if actor.action_state != CharacterActorScript.ActionState.DIVING or not actor.is_lunging():
			failures.append("Raw Space then C did not start the ordinary headless air lunge.")
	else:
		failures.append("Headless air-action fixture did not settle on the floor.")

	if failures.is_empty():
		print("PASS test_air_lunge_input")
		main.free()
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		main.free()
		quit(1)

func _test_keyboard_bindings() -> void:
	var primary_event := InputEventKey.new()
	primary_event.keycode = KEY_C
	var rejected_keys: Array[InputEventKey] = []
	for keycode in [KEY_E, KEY_CTRL, KEY_SHIFT]:
		var event := InputEventKey.new()
		event.keycode = keycode
		event.physical_keycode = keycode
		rejected_keys.append(event)
	if not InputMap.event_is_action(primary_event, "lunge"):
		failures.append("C is not bound to the primary dive action.")
	for event in rejected_keys:
		if InputMap.event_is_action(event, "lunge"):
			failures.append("E, Ctrl, and Shift must not be bound to dive actions.")

func _settle_actor(actor: CharacterActor, main: Node) -> void:
	actor.reset_from_out_of_bounds(main.spawn_positions.get(actor, actor.global_position))
	for _frame in 30:
		await physics_frame
		if actor.is_on_floor():
			break

func _press_key(keycode: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	event.pressed = pressed
	root.push_input(event, true)
	await process_frame
