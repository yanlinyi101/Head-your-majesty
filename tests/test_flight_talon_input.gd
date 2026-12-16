extends "res://tests/test_ultra_dive.gd"

const KingScene := preload("res://scenes/KingHead.tscn")

func _run() -> void:
	for mode in ["ultra", "boost", "glide"]:
		for side in ["left", "right"]:
			await _test_side(mode, side)
	await _test_side("ultra", "left", 0)
	await _test_side("boost", "right", 0)
	await _test_fallback_and_preheld()
	await _test_press_lifetime()
	await _test_requested_side_and_landing()
	await _test_recapture()
	if failures.is_empty():
		print("PASS test_flight_talon_input (%d checks)" % checks)
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)

func _king(world: Node3D) -> HeadSystem:
	var head := KingScene.instantiate() as HeadSystem
	world.add_child(head)
	head.state = HeadSystem.State.LOOSE
	head.add_to_group("grabbable")
	return head

func _place(head: HeadSystem, point: Vector3, speed: Vector3 = Vector3.ZERO) -> void:
	head.global_position = point
	PhysicsServer3D.body_set_state(head.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, head.global_transform)
	head.linear_velocity = speed
	head.angular_velocity = Vector3.ZERO
	head.sleeping = false

func _claw_point(actor: CharacterActor, side: String) -> Vector3:
	var foot := actor.get_node("PhysicalRig/%sLeg" % side.capitalize()) as RigidBody3D
	return foot.global_transform * Vector3(0.0, -0.4, 0.0)

func _click(side: String, pressed: bool, device: int = -1) -> void:
	if device >= 0:
		var event := InputEventJoypadMotion.new()
		event.device = device
		event.axis = JOY_AXIS_TRIGGER_LEFT if side == "left" else JOY_AXIS_TRIGGER_RIGHT
		event.axis_value = 1.0 if pressed else 0.0
		Input.parse_input_event(event)
	else:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT if side == "left" else MOUSE_BUTTON_RIGHT
		event.pressed = pressed
		Input.parse_input_event(event)
	Input.flush_buffered_events()

func _test_side(mode: String, side: String, device: int = -1) -> void:
	var world := await _world(device)
	var actor := world.get_node("Player") as CharacterActor
	var helper: HeadAbilities = actor.abilities.head_abilities
	if mode in ["ultra", "boost"]:
		_start(world)
	if mode == "boost":
		if device < 0:
			_tap(KEY_C)
		else:
			_pad(JOY_BUTTON_B, true)
			_pad(JOY_BUTTON_B, false)
	elif mode == "glide":
		_key(KEY_SPACE, true)
	await _frames(38)
	var head := _king(world)
	_place(head, _claw_point(actor, side) + Vector3.DOWN * 0.55, actor.velocity)
	if device >= 0:
		_click(side, true, 1)
		_check(helper.held_head == null, "Other device cannot cast this player's claw.")
		_click(side, false, 1)
	_click(side, true, device)
	_check(helper.held_head == head and helper._held_slot == "hind_" + side, "%s %s device %d catches with the requested foot." % [mode, side, device])
	await _frames(3)
	_check(helper.held_head == head and is_instance_valid(helper.foot_joint), "%s keeps its physical talon joint." % mode)
	for hand_side in ["Left", "Right"]:
		_check(actor.get_node("PhysicalRig/%sHandGrabber" % hand_side).held_body == null, "Talon click does not also grab with a hand.")
	_check(not actor.abilities.state.eagle_grab_chance_used, "Ordinary mouse/pad claw preserves F/RB Ultra opportunity.")
	_click(side, false, device)
	await _frames(3)
	_check(helper.held_head == head, "Releasing the button retains talon carry until landing/cancel.")
	if mode == "boost":
		var max_error := 0.0
		for frame in 25:
			await _frames(1)
			max_error = maxf(max_error, _anchor_error(actor.get_node("PhysicalRig")))
		_check(helper.held_head == head and max_error <= 0.35, "18m/s talon carry retains head and anchors (%.4f)." % max_error)
		print("TALON_CARRY device=%d speed=%.3f joint=%.4f" % [device, actor.velocity.length(), max_error])
	helper.release_carry()
	_key(KEY_SPACE, false)
	await _dispose(world)

func _test_fallback_and_preheld() -> void:
	for preheld in [false, true]:
		var world := await _world()
		var actor := world.get_node("Player") as CharacterActor
		var hand: HandGrabber = actor.get_node("PhysicalRig/LeftHandGrabber")
		var head := _king(world)
		if not preheld:
			_start(world)
			actor.get_node("Loadout").set_part("hind_left", "cat")
			await _frames(5)
		_place(head, actor.get_node("PhysicalRig").get_hand_position("left"), actor.velocity)
		_click("left", true)
		await _frames(2)
		_check(hand.held_body == head, "Missing claw / ordinary jump still permits a real hand grab.")
		if preheld:
			_start(world)
			await _frames(4)
			_check(hand.held_body == head and actor.abilities.head_abilities.held_head == null, "A press held before flight stays a hand grab.")
		_click("left", false)
		await _frames(2)
		_check(hand.held_body == null, "Original hand hold releases with its actual button.")
		await _dispose(world)

func _test_press_lifetime() -> void:
	var world := await _world()
	var actor := world.get_node("Player") as CharacterActor
	var controller = world.get_node("PlayerController")
	_start(world)
	await _frames(4)
	var head := _king(world)
	_place(head, actor.global_position + Vector3.UP * 20.0)
	_click("left", true)
	_place(head, _claw_point(actor, "left") + Vector3.DOWN * 0.55)
	await _frames(2)
	_check(actor.abilities.head_abilities.held_head == null, "A miss does not auto-repeat while held.")
	actor.get_node("Loadout").set_part("hind_left", "cat")
	_place(head, actor.get_node("PhysicalRig").get_hand_position("left"))
	await _frames(2)
	_check(not controller.is_grab_pressed("grab_left") and actor.get_node("PhysicalRig/LeftHandGrabber").held_body == null, "Changing a claw during a claimed press cannot produce a ghost hand grab.")
	_click("left", false)
	_click("left", true)
	_check(controller.is_grab_pressed("grab_left"), "A new press after release restores missing-claw hand input.")
	_click("left", false)
	actor.get_node("Loadout").set_part("hind_left", "eagle")
	_place(head, actor.global_position + Vector3.UP * 20.0)
	_click("right", true)
	actor.reset_from_out_of_bounds(Vector3(0.0, 0.9, 0.0))
	await _frames(75)
	_check(actor.is_on_floor() and not controller.is_grab_pressed("grab_right"), "Landing/reset while held keeps the claimed click away from the hand.")
	_click("right", false)
	_start(world)
	_tap(KEY_F)
	_check(actor.abilities.state.eagle_grab_chance_used, "F still consumes the independent Ultra chance on a miss.")
	await _dispose(world)

func _test_recapture() -> void:
	var world := await _world()
	var actor := world.get_node("Player") as CharacterActor
	_start(world)
	await _frames(38)
	var head := _king(world)
	_place(head, _claw_point(actor, "right") + Vector3.DOWN * 0.55)
	_tap(KEY_ESCAPE)
	_click("right", true)
	_check(actor.abilities.head_abilities.held_head == null, "Pointer recapture click does not cast a talon.")
	_click("right", false)
	# Keep the unclaimed head from supporting the body during the recapture frame.
	_place(head, actor.global_position + Vector3.UP * 10.0)
	await _frames(1)
	_place(head, _claw_point(actor, "right") + Vector3.DOWN * 0.55)
	_click("right", true)
	_check(actor.abilities.head_abilities.held_head == head, "The following click can cast after recapture.")
	_click("right", false)
	await _dispose(world)

func _test_requested_side_and_landing() -> void:
	var world := await _world()
	var actor := world.get_node("Player") as CharacterActor
	_start(world)
	await _frames(38)
	var head := _king(world)
	var helper: HeadAbilities = actor.abilities.head_abilities
	_place(head, _claw_point(actor, "right") + Vector3(0.95, -0.2, 0.0))
	_click("left", true)
	_check(helper.held_head == null, "Left click cannot silently use an in-range right claw.")
	_click("left", false)
	_click("right", true)
	_check(helper.held_head == head and helper._held_slot == "hind_right", "The right click uses that reachable right claw.")
	_click("right", false)
	helper.release_carry()
	actor.global_position.y = 14.0
	actor.get_node("PhysicalRig").reset_pose()
	await _frames(4)
	_place(head, _claw_point(actor, "left") + Vector3.DOWN * 0.55)
	_click("left", true)
	_check(helper.held_head == head, "A new left press attaches before the landing exercise.")
	_mouse(Vector2(0.0, 2000.0))
	_tap(KEY_C)
	for frame in 120:
		await _frames(1)
		if actor.is_on_floor():
			break
	_check(actor.is_on_floor() and helper.held_head == null, "An actual boosted landing releases the talon head.")
	_check(not world.get_node("PlayerController").is_grab_pressed("grab_left") and actor.get_node("PhysicalRig/LeftHandGrabber").held_body == null, "Holding a talon button through actual landing never grabs with the hand.")
	_click("left", false)
	await _dispose(world)
