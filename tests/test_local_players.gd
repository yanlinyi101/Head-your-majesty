extends SceneTree

const TeamScene := preload("res://scenes/TeamMain.tscn")
const MainScene := preload("res://scenes/Main.tscn")

var failures: Array[String] = []

func _initialize() -> void:
	await _test_join_order_and_idempotence()
	await _test_disconnect_restores_bot()
	await _test_shared_world_viewport_cardinality()
	await _test_status_labels_render_inside_every_cell()
	await _test_fresh_manager_starts_keyboard_only()
	await _test_manager_exit_cleans_pad_controller_and_viewports()
	await _test_team_scene_wires_manager_and_start_event()
	await _test_device_motion_and_grabs_are_isolated()
	await _test_pause_lifecycle()
	await _test_ffa_scene_keeps_single_player_mode()
	await _test_joined_teammate_can_wear_held_head()
	# The audio mixer drains the last fixture's music and grab/wear clips in real time.
	OS.delay_msec(300)
	await process_frame
	await process_frame
	if failures.is_empty():
		print("LOCAL PLAYERS TESTS PASSED")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)

func _new_fixture() -> Dictionary:
	var main := TeamScene.instantiate()
	root.add_child(main)
	await process_frame
	var manager = main.get_node_or_null("LocalPlayers")
	return {"main": main, "manager": manager}

func _finish_fixture(main: Node) -> void:
	main.queue_free()
	await process_frame

func _test_join_order_and_idempotence() -> void:
	var fixture := await _new_fixture()
	var main: Node = fixture.main
	var manager = fixture.manager
	var actors_before: int = main.actors.size()
	if manager.get_local_actors().size() != 1 or manager.get_local_actors()[0] != main.get_node("Player"):
		_fail("Keyboard player was not registered as local player one.")
	if not manager.join_device(3) or not manager.join_device(3):
		_fail("First pad join was rejected or not idempotent.")
	if manager.get_local_actors()[1] != main.get_node("ally_1"):
		_fail("First pad did not take over ally_1.")
	if not manager.join_device(4) or manager.get_local_actors()[2] != main.get_node("Bot"):
		_fail("Second pad did not take over bot_1.")
	if not manager.join_device(5) or manager.get_local_actors()[3] != main.get_node("bot_2"):
		_fail("Third pad did not take over bot_2.")
	if manager.join_device(6):
		_fail("Local player cap allowed a fifth local player.")
	if manager.get_local_actors().size() != 4 or main.actors.size() != actors_before:
		_fail("Pad joins changed actor cardinality or local player cap.")
	if main.get_node("ally_1").is_bot or main.get_node("Bot").is_bot or main.get_node("bot_2").is_bot:
		_fail("Joined bot actors were not marked as local human-controlled actors.")
	await _finish_fixture(main)

func _test_disconnect_restores_bot() -> void:
	var fixture := await _new_fixture()
	var main: Node = fixture.main
	var manager = fixture.manager
	var actor: CharacterActor = main.get_node("ally_1")
	var brain := _brain_for(actor)
	var original_brain_mode := brain.process_mode
	if not manager.join_device(7):
		_fail("Disconnect fixture could not join pad 7.")
	var controller = manager.controllers_by_device.get(7)
	manager._on_joy_connection_changed(7, false)
	await process_frame
	if not actor.is_bot or brain.process_mode != original_brain_mode:
		_fail("Disconnect did not restore ally_1 and its bot brain.")
	if manager.controllers_by_device.has(7) or manager.get_local_actors().size() != 1:
		_fail("Disconnect left the controller in the local roster.")
	if is_instance_valid(controller):
		_fail("Disconnected pad controller remained in the scene.")
	if not main.get_node("Player/CameraPivot/CameraSpringArm/Camera3D").current:
		_fail("Removing the final pad did not restore the keyboard camera.")
	await _finish_fixture(main)

func _test_shared_world_viewport_cardinality() -> void:
	var fixture := await _new_fixture()
	var main: Node = fixture.main
	var manager = fixture.manager
	var actors_before: int = main.actors.size()
	manager.join_device(1)
	if manager._viewports.size() != 2:
		_fail("Two local players did not create two viewports.")
	manager.join_device(2)
	if manager._viewports.size() != 3:
		_fail("Three local players did not create three active viewports in a four-cell layout.")
	if manager._view_root.get_node_or_null("JoinNextPlayer") == null:
		_fail("Three-player split did not show the fourth-slot Start prompt.")
	manager.join_device(4)
	if manager._viewports.size() != 4:
		_fail("Four local players did not create four viewports.")
	for subviewport in manager._viewports:
		if subviewport.world_3d != main.get_world_3d():
			_fail("Split view created a separate 3D world instead of sharing the arena.")
	if main.actors.size() != actors_before:
		_fail("Split view duplicated or removed physical actors.")
	await _finish_fixture(main)

func _test_status_labels_render_inside_every_cell() -> void:
	root.size = Vector2i(1280, 720)
	await process_frame
	var fixture := await _new_fixture()
	var main: Node = fixture.main
	var manager = fixture.manager
	manager.join_device(51)
	manager.join_device(52)
	await process_frame
	await process_frame
	_assert_member_labels(manager)
	manager.join_device(53)
	await process_frame
	await process_frame
	_assert_member_labels(manager)
	await _finish_fixture(main)

func _assert_member_labels(manager: Node) -> void:
	for index in range(manager.members.size()):
		var overlay: Control = manager.members[index].overlay
		if not is_instance_valid(overlay) or not overlay.is_visible_in_tree():
			_fail("Broadcast HUD for local player %d is not visible." % (index + 1))
			continue
		var cell := overlay.get_parent() as Control
		if cell == null or not cell.get_global_rect().is_equal_approx(overlay.get_global_rect()):
			_fail("Local HUD must fill only its own camera cell.")
		if overlay._actor != manager.members[index].actor or overlay.TV.seat_number(manager.main, overlay._actor) != index + 1:
			_fail("Broadcast HUD for local player %d displays another player's identity." % (index + 1))

func _test_fresh_manager_starts_keyboard_only() -> void:
	var fixture := await _new_fixture()
	var main: Node = fixture.main
	var manager = fixture.manager
	if manager.members.size() != 1 or manager.members[0].device_id != -1:
		_fail("Fresh local manager did not reset to keyboard player one only.")
	if not manager._viewports.is_empty():
		_fail("Fresh local manager created split view before any pad joined.")
	for actor in main.actors:
		if actor != main.get_node("Player") and not actor.is_bot:
			_fail("Fresh local manager did not leave unassigned roster seats to bots.")
	await _finish_fixture(main)

func _test_manager_exit_cleans_pad_controller_and_viewports() -> void:
	var fixture := await _new_fixture()
	var main: Node = fixture.main
	var manager = fixture.manager
	var actor: CharacterActor = main.get_node("ally_1")
	var brain := _brain_for(actor)
	var original_brain_mode := brain.process_mode
	manager.join_device(8)
	var controller = manager.controllers_by_device[8]
	var camera_pivot = actor.get_node("CameraPivot")
	var split_layer = manager._split_layer
	manager.queue_free()
	await process_frame
	if not actor.is_bot or brain.process_mode != original_brain_mode:
		_fail("Removing LocalPlayers did not restore its bot actor and brain.")
	if is_instance_valid(controller) or is_instance_valid(camera_pivot) or is_instance_valid(split_layer):
		_fail("Removing LocalPlayers left a controller, pad camera, or split view behind.")
	if not main.get_node("Player/CameraPivot/CameraSpringArm/Camera3D").current:
		_fail("Removing LocalPlayers did not restore the keyboard camera.")
	await _finish_fixture(main)

func _test_team_scene_wires_manager_and_start_event() -> void:
	var main := TeamScene.instantiate()
	root.add_child(main)
	await process_frame
	var manager = main.get_node_or_null("LocalPlayers")
	if manager == null:
		_fail("TeamMain did not create its LocalPlayers manager after ready.")
	else:
		if manager.get_local_actors().size() != 1 or not manager._configured:
			_fail("TeamMain's manager did not register the existing keyboard player.")
		var start := InputEventJoypadButton.new()
		start.device = 12
		start.button_index = JOY_BUTTON_START
		start.pressed = true
		root.push_input(start)
		await process_frame
		if not manager.controllers_by_device.has(12):
			_fail("Routed synthetic Start event did not join its device without hardware.")
	await _finish_fixture(main)

func _test_ffa_scene_keeps_single_player_mode() -> void:
	var main := MainScene.instantiate()
	root.add_child(main)
	await process_frame
	if main.get_node_or_null("LocalPlayers") != null:
		_fail("Legacy Main scene unexpectedly enabled local multiplayer.")
	await _finish_fixture(main)

func _test_device_motion_and_grabs_are_isolated() -> void:
	var fixture := await _new_fixture()
	var main: Node = fixture.main
	var manager = fixture.manager
	for brain in get_nodes_in_group("bot_brains"):
		brain.process_mode = Node.PROCESS_MODE_DISABLED
	if not manager.join_device(31) or not manager.join_device(32):
		_fail("Device-isolation fixture could not join two pads.")
		await _finish_fixture(main)
		return
	var actor_a: CharacterActor = main.get_node("ally_1")
	var actor_b: CharacterActor = main.get_node("Bot")
	var controller_a = manager.controllers_by_device[31]
	var controller_b = manager.controllers_by_device[32]
	var motion := InputEventJoypadMotion.new()
	motion.device = 31
	motion.axis = JOY_AXIS_LEFT_X
	motion.axis_value = 1.0
	root.push_input(motion)
	await process_frame
	await physics_frame
	if controller_a._move_raw.x <= 0.5 or controller_b._move_raw.x != 0.0:
		_fail("A synthetic left-stick event moved or changed the other pad's controller.")
	motion.axis_value = 0.0
	root.push_input(motion)
	motion.device = 32
	motion.axis = JOY_AXIS_LEFT_Y
	motion.axis_value = -1.0
	root.push_input(motion)
	await process_frame
	await physics_frame
	if controller_a._move_raw.y != 0.0 or controller_b._move_raw.y >= -0.5:
		_fail("Per-device left-stick Y state was not isolated.")
	motion.device = 32
	motion.axis_value = 0.0
	root.push_input(motion)
	await process_frame
	await physics_frame
	var rig_a: PhysicalRig = actor_a.get_node("PhysicalRig")
	var rig_b: PhysicalRig = actor_b.get_node("PhysicalRig")
	var block_a := _make_grabbable("Pad31Block", rig_a.get_hand_position("left"))
	var block_b := _make_grabbable("Pad32Block", rig_b.get_hand_position("left"))
	main.add_child(block_a)
	main.add_child(block_b)
	await physics_frame
	var trigger := InputEventJoypadMotion.new()
	trigger.axis = JOY_AXIS_TRIGGER_LEFT
	trigger.axis_value = 1.0
	trigger.device = 31
	root.push_input(trigger)
	await process_frame
	trigger.device = 32
	root.push_input(trigger)
	for _frame in range(12):
		await physics_frame
	var hand_a: HandGrabber = rig_a.get_node("LeftHandGrabber")
	var hand_b: HandGrabber = rig_b.get_node("LeftHandGrabber")
	var keyboard_hand: HandGrabber = main.get_node("Player/PhysicalRig/LeftHandGrabber")
	if not hand_a.is_holding(block_a) or not hand_b.is_holding(block_b) or keyboard_hand.held_body != null:
		_fail("LT on each device did not grab only that local actor's nearby object.")
	trigger.axis_value = 0.0
	root.push_input(trigger)
	trigger.device = 31
	root.push_input(trigger)
	await _finish_fixture(main)

func _test_pause_lifecycle() -> void:
	var fixture := await _new_fixture()
	var main: Node = fixture.main
	var manager = fixture.manager
	if not manager.join_device(41) or not manager.join_device(42):
		_fail("Pause fixture could not join two pads.")
		await _finish_fixture(main)
		return
	var controller_a = manager.controllers_by_device[41]
	var controller_b = manager.controllers_by_device[42]
	paused = true
	await process_frame
	await process_frame
	if controller_a.input_active or controller_b.input_active:
		_fail("Pausing the scene did not deactivate every local controller.")
	paused = false
	await process_frame
	await process_frame
	if not controller_a.input_active or not controller_b.input_active:
		_fail("Resuming the scene did not restore controllers active before pause.")
	await _finish_fixture(main)

func _test_joined_teammate_can_wear_held_head() -> void:
	var fixture := await _new_fixture()
	var main: Node = fixture.main
	var manager = fixture.manager
	var actor: CharacterActor = main.get_node("ally_1")
	var head: HeadSystem = main.get_node("KingHead")
	var rig: PhysicalRig = actor.get_node("PhysicalRig")
	var hand: HandGrabber = rig.get_node("LeftHandGrabber")
	for brain in get_nodes_in_group("bot_brains"):
		brain.process_mode = Node.PROCESS_MODE_DISABLED
	for _frame in range(2):
		await physics_frame
	if not manager.join_device(21):
		_fail("Teammate crown-wearing fixture could not join a pad.")
	else:
		head.mark_landed()
		head.global_position = rig.get_hand_position("left")
		PhysicsServer3D.body_set_state(head.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, head.global_transform)
		head.linear_velocity = Vector3.ZERO
		hand.release()
		if not hand.grab(head):
			_fail("Teammate crown-wearing fixture could not establish a real hand hold.")
		else:
			head.global_position = rig.get_crown_position()
			PhysicsServer3D.body_set_state(head.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, head.global_transform)
			for _frame in range(3):
				await physics_frame
			if head.state != HeadSystem.State.WORN or head.carrier_node != actor:
				_fail("Main auto-wear did not recognize a joined non-P1 actor holding the king head at its crown.")
	await _finish_fixture(main)

func _brain_for(actor: CharacterActor) -> Node:
	for brain in get_nodes_in_group("bot_brains"):
		if brain.get("actor") == actor:
			return brain
	return null

func _make_grabbable(node_name: String, position: Vector3) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.name = node_name
	body.mass = 0.5
	body.collision_layer = 1
	body.collision_mask = 1
	body.add_to_group("grabbable")
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3.ONE * 0.25
	shape.shape = box
	body.add_child(shape)
	body.position = position
	return body

func _fail(message: String) -> void:
	failures.append(message)
