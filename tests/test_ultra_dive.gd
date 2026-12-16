extends SceneTree

const CharacterScene := preload("res://scenes/Character.tscn")
const PracticeScene := preload("res://scenes/AbilityPlaytest.tscn")
var failures: Array[String] = []
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	await _test_toggle_and_speed()
	await _test_no_input_and_loadout()
	await _test_view_and_pad()
	await _test_turn_and_wall()
	for reason in ["floor", "no_claws", "impact", "expiry", "crown", "reset", "freeze", "escape", "focus", "pause"]:
		await _test_cleanup(reason)
	await _test_ordinary_branches()
	if failures.is_empty():
		print("PASS test_ultra_dive (%d checks)" % checks)
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)

func _world(device: int = -1) -> Node3D:
	var world := Node3D.new()
	root.add_child(world)
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1000.0, 1.0, 1000.0)
	shape.shape = box
	ground.add_child(shape)
	ground.position.y = -0.5
	world.add_child(ground)
	var template := PracticeScene.instantiate()
	var actor := CharacterScene.instantiate() as CharacterActor
	actor.name = "Player"
	actor.position.y = 160.0
	actor.add_child(template.get_node("Player/CameraPivot").duplicate())
	world.add_child(actor)
	var controller := template.get_node("PlayerController").duplicate()
	controller.device_id = device
	world.add_child(controller)
	template.get_node("Player/CatVisual")._tail.free()
	template.free()
	for slot in CharacterLoadout.SLOTS:
		actor.get_node("Loadout").set_part(slot, "eagle")
	await _frames(5)
	return world

func _frames(count: int) -> void:
	for frame in count:
		await physics_frame
		await process_frame

func _key(code: Key, pressed: bool, echo: bool = false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	event.echo = echo
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _tap(code: Key) -> void:
	_key(code, true)
	_key(code, false)

func _mouse(relative: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.relative = relative
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _pad(button: JoyButton, pressed: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.device = 0
	event.button_index = button
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _axis(axis: JoyAxis, value: float) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = 0
	event.axis = axis
	event.axis_value = value
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _start(world: Node3D) -> void:
	var actor := world.get_node("Player") as CharacterActor
	actor.add_rune_energy(100.0)
	if world.get_node("PlayerController").device_id < 0:
		_tap(KEY_Q)
	else:
		_pad(JOY_BUTTON_Y, true)
		_pad(JOY_BUTTON_Y, false)
	_check(actor.abilities.is_eagle_flight_active(), "Raw Q/Y activates Eagle Ultra.")

func _dispose(world: Node3D) -> void:
	for code in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_C, KEY_Q]:
		_key(code, false)
	world.free()
	await process_frame

func _test_toggle_and_speed() -> void:
	var world := await _world()
	var actor := world.get_node("Player") as CharacterActor
	_start(world)
	_mouse(Vector2(0.0, -160.0)) # Actual camera faces horizontally.
	_key(KEY_W, true)
	await _frames(55)
	var time_before: float = actor.abilities.state.active_time_remaining
	_key(KEY_C, true)
	var previous := actor.velocity.length()
	var reached_frame := 0
	var max_joint := 0.0
	for frame in range(1, 31):
		await _frames(1)
		var speed := actor.velocity.length()
		if frame == 1:
			_check(speed < 8.0, "First boost frame accelerates without jumping to 18.")
		if frame == 3:
			_key(KEY_C, true, true)
		if frame == 5:
			_key(KEY_C, false)
		_check(speed + 0.01 >= previous and speed <= 18.01, "Boost speed is monotonic and capped: frame %d %.3f." % [frame, speed])
		_check(actor.velocity.y <= 0.01, "Boost cannot climb.")
		if speed >= 17.1 and reached_frame == 0:
			reached_frame = frame
		previous = speed
		max_joint = maxf(max_joint, _anchor_error(actor.get_node("PhysicalRig")))
	_check(reached_frame >= 18 and reached_frame <= 27, "6->17.1 occurs in 0.30-0.45s (%d frames)." % reached_frame)
	_check(actor.can_act() and actor.can_interact(), "Boost stays controllable and interactable after release/echo.")
	_check(not actor.is_lunging(), "Ultra never enters the legacy animal dive.")
	_check(max_joint <= 0.35, "High speed physical anchors remain attached (%.4fm)." % max_joint)
	_check(absf(time_before - actor.abilities.state.active_time_remaining - 0.5) < 0.04, "Toggle does not reset Ultra duration.")
	_tap(KEY_C)
	var exit_frame := 0
	for frame in range(1, 31):
		await _frames(1)
		if actor.velocity.length() <= 6.01 and exit_frame == 0:
			exit_frame = frame
	_check(exit_frame >= 18 and exit_frame <= 27, "18->6 exit takes 0.30-0.45s (%d frames)." % exit_frame)
	_mouse(Vector2(0.0, -120.0))
	await _frames(4)
	_check(actor.velocity.y > 0.1, "Ordinary Ultra can climb after second C.")
	print("ULTRA_DIVE ramp_frames=%d exit_frames=%d joint=%.4f" % [reached_frame, exit_frame, max_joint])
	await _dispose(world)

func _test_no_input_and_loadout() -> void:
	var world := await _world()
	var actor := world.get_node("Player") as CharacterActor
	_start(world)
	for slot in CharacterLoadout.SLOTS:
		actor.get_node("Loadout").set_part(slot, "cat")
	actor.get_node("Loadout").set_part("head", "")
	await _frames(4)
	_tap(KEY_C)
	await _frames(1)
	_check(actor.velocity.length() < 2.0, "Idle boost starts gradually from zero.")
	await _frames(36)
	_check(actor.velocity.length() >= 17.9 and actor.can_act(), "Headless all-cat loadout flies using active Eagle Ultra with no movement input.")
	_tap(KEY_C)
	var stopped_frame := 0
	for frame in range(1, 41):
		await _frames(1)
		if actor.velocity.length() <= 0.01 and stopped_frame == 0:
			stopped_frame = frame
	_check(stopped_frame >= 27 and stopped_frame <= 39, "No-input exit stops in 0.45-0.65s (%d frames)." % stopped_frame)
	_tap(KEY_C)
	await _frames(12)
	var before := actor.velocity.length()
	_tap(KEY_C)
	await _frames(1)
	var after := actor.velocity.length()
	_tap(KEY_C)
	await _frames(1)
	_check(after < before and absf(after - before) < 1.0 and actor.velocity.length() > after and actor.velocity.length() - after < 1.0, "Rapid toggles continue from current speed.")
	print("ULTRA_DIVE no_input_stop_frames=%d rapid=%.3f/%.3f/%.3f" % [stopped_frame, before, after, actor.velocity.length()])
	await _dispose(world)

func _test_view_and_pad() -> void:
	for device in [-1, 0]:
		var world := await _world(device)
		var actor := world.get_node("Player") as CharacterActor
		var controller = world.get_node("PlayerController")
		_start(world)
		if device < 0:
			_mouse(Vector2(0.0, 2000.0))
			_tap(KEY_C)
		else:
			_axis(JOY_AXIS_RIGHT_Y, 1.0)
			await _frames(40)
			_axis(JOY_AXIS_RIGHT_Y, 0.0)
			_pad(JOY_BUTTON_B, true)
			_pad(JOY_BUTTON_B, false)
		await _frames(36)
		var camera := actor.get_node("CameraPivot/CameraSpringArm/Camera3D") as Camera3D
		_check((-camera.global_basis.z).dot(Vector3.DOWN) > 0.9999, "Mouse/pad actual view reaches 90deg down (%d)." % device)
		_check(actor.velocity.normalized().dot(Vector3.DOWN) > 0.9999 and actor.velocity.length() <= 18.01, "Mouse/pad boost reaches vertical down without flip (%d)." % device)
		var pitch: float = controller._pitch
		if device < 0:
			_tap(KEY_C)
		else:
			_pad(JOY_BUTTON_B, true)
			_pad(JOY_BUTTON_B, false)
		await _frames(26)
		_check(actor.velocity.length() < 6.01 and is_equal_approx(pitch, controller._pitch), "C/B exits boost while preserving the player's camera.")
		if device == 0:
			_pad(JOY_BUTTON_B, true)
			_pad(JOY_BUTTON_B, false)
			await _frames(36)
			_check(actor.velocity.length() >= 17.9, "B re-enters boost during Eagle Ultra.")
		actor.abilities.state.active_time_remaining = 0.01
		await _frames(1)
		_check(controller._pitch < -0.9, "Ultra expiry starts a gradual pitch return.")
		await _frames(30)
		_check(controller._pitch >= -0.9001, "Ultra expiry returns to ordinary pitch range.")
		await _dispose(world)

func _test_cleanup(reason: String) -> void:
	var world := await _world()
	var actor := world.get_node("Player") as CharacterActor
	var controller = world.get_node("PlayerController")
	_start(world)
	_tap(KEY_C)
	await _frames(36)
	match reason:
		"floor", "no_claws":
			if reason == "no_claws":
				actor.get_node("Loadout").set_part("hind_left", "cat")
				actor.get_node("Loadout").set_part("hind_right", "cat")
			actor.global_position.y = 5.0
			actor.get_node("PhysicalRig").reset_pose()
			_mouse(Vector2(0.0, 2000.0))
			for frame in 100:
				await _frames(1)
				if actor.is_on_floor():
					break
			_check(actor.is_on_floor(), "%s reaches an actual floor collision." % reason)
			if reason == "no_claws":
				_check(actor.action_state == CharacterActor.ActionState.FALLEN, "No-claw landing still falls.")
		"impact": actor.receive_lunge(actor, 20.0)
		"expiry": actor.abilities.state.active_time_remaining = 0.01
		"crown": actor.set_carrier_enabled(true)
		"reset": actor.reset_from_out_of_bounds(Vector3(0.0, 100.0, 0.0))
		"freeze": actor.disable_actions()
		"escape": _tap(KEY_ESCAPE)
		"focus": controller._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
		"pause": controller._deactivate_input()
	await _frames(2)
	_check(actor.abilities.get("_eagle_dive_active") != true, "%s clears boost." % reason)
	if reason in ["escape", "focus", "pause"]:
		controller.reactivate_input()
		await _frames(40)
		_check(actor.velocity.length() < 0.01, "%s does not resume boost on reactivation." % reason)
	if reason == "floor":
		await _frames(45)
		_check(actor.can_act(), "Clawed landing recovers standing.")
	await _dispose(world)

func _test_turn_and_wall() -> void:
	for mode in ["turn", "reverse", "exit_turn", "expiry_turn", "wall"]:
		var world := await _world()
		var actor := world.get_node("Player") as CharacterActor
		_start(world)
		_mouse(Vector2(0.0, -160.0))
		_tap(KEY_C)
		await _frames(36)
		var wall_z := 0.0
		if mode == "wall":
			var wall := StaticBody3D.new()
			var shape := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(60.0, 80.0, 1.0)
			shape.shape = box
			wall.add_child(shape)
			world.add_child(wall)
			wall.global_position = actor.global_position + Vector3(0.0, 0.0, -5.0)
			wall_z = wall.position.z
		elif mode == "reverse":
			_mouse(Vector2(PI / 0.003, 0.0))
		elif mode in ["exit_turn", "expiry_turn"]:
			_mouse(Vector2(1000.0, 0.0))
			await _frames(2)
			if mode == "exit_turn":
				_tap(KEY_C)
			else:
				actor.abilities.state.active_time_remaining = 0.01
			_key(KEY_W, true)
		var max_error := 0.0
		var fallen := false
		for frame in 110:
			if mode == "turn":
				_mouse(Vector2(65.0 if frame < 55 else -65.0, 0.0))
			await _frames(1)
			max_error = maxf(max_error, _anchor_error(actor.get_node("PhysicalRig")))
			fallen = fallen or actor.action_state == CharacterActor.ActionState.FALLEN
			if mode not in ["wall", "exit_turn", "expiry_turn"]:
				_check(absf(actor.velocity.length() - 18.0) < 0.01 and actor.velocity.y <= 0.01, "Steering retains capped downward/horizontal total speed.")
		_check(max_error <= 0.35, "%s physical anchors remain within 0.35m (%.4f)." % [mode, max_error])
		if mode == "reverse":
			_check(actor.velocity.z > 17.9, "A full 180-degree input reversal actually reverses flight.")
		if mode == "wall":
			_check(fallen and not actor.abilities._eagle_dive_active, "A hard chest-wall impact cancels boost and falls.")
			_check(actor.position.z > wall_z + 0.5, "Chest sweep stops the movement body before the wall.")
		print("ULTRA_DIVE %s joint=%.4f" % [mode, max_error])
		await _dispose(world)

func _test_ordinary_branches() -> void:
	var world := await _world()
	var actor := world.get_node("Player") as CharacterActor
	_tap(KEY_C)
	await _frames(2)
	_check(actor.is_lunging() and not actor.abilities._eagle_dive_active, "Non-Ultra eagle C starts an ordinary air lunge.")
	await _dispose(world)
	world = await _world()
	actor = world.get_node("Player") as CharacterActor
	actor.get_node("Loadout").set_part("head", "cat")
	_tap(KEY_C)
	await _frames(2)
	_check(actor.is_lunging(), "Non-Ultra cat C retains ordinary lunge.")
	await _dispose(world)

func _anchor_error(rig: PhysicalRig) -> float:
	var largest := 0.0
	for joint in rig.get_children():
		if not joint is PinJoint3D:
			continue
		var a := joint.get_node(joint.node_a) as PhysicsBody3D
		var b := joint.get_node(joint.node_b) as PhysicsBody3D
		var point_a: Vector3 = a.global_transform * PhysicsServer3D.pin_joint_get_local_a(joint.get_rid())
		var point_b: Vector3 = b.global_transform * PhysicsServer3D.pin_joint_get_local_b(joint.get_rid())
		largest = maxf(largest, point_a.distance_to(point_b))
	return largest

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)
