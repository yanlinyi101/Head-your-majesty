extends SceneTree

const MainScene := preload("res://scenes/Main.tscn")
const HeadAbilitiesScript := preload("res://scripts/characters/head_abilities.gd")
const HeadSystem := preload("res://scripts/game/head_system.gd")

var failures: Array[String] = []

func _initialize() -> void:
	await _test_ultra_transfer_without_eagle_parts()
	await _test_ultra_miss_consumes_chance()
	await _test_ultra_does_not_reach_through_walls()
	await _test_ultra_uses_free_hand_when_other_hand_is_hooked()
	await _test_ultra_with_both_hands_hooked_preserves_chance()
	await _test_full_hands_keep_both_and_preserve_chance()
	await _test_ordinary_claw_carries_loose_head_until_landing()
	await _test_foot_joint_stays_anchored_at_toe()
	await _test_ordinary_claw_rejects_grounded_actor()
	await _test_selected_claw_slot_replacement_releases_carry()
	await _test_hand_release_keeps_shared_collision_exceptions()
	await _test_hand_first_talon_release_clears_all_exceptions()
	await _test_head_system_clears_talon_on_reset_and_wear()
	await _test_ordinary_claw_only_drops_enemy_crown()
	await _test_foot_carry_releases_on_fall_and_helper_exit()
	if failures.is_empty():
		print("HEAD ABILITIES TESTS PASSED")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)

func _new_fixture() -> Dictionary:
	var main := MainScene.instantiate()
	root.add_child(main)
	await process_frame
	var player: CharacterActor = main.get_node("Player")
	main.get_node("BotBrain").process_mode = Node.PROCESS_MODE_DISABLED
	main.get_node("PlayerController").process_mode = Node.PROCESS_MODE_DISABLED
	main.get_node("Bot").process_mode = Node.PROCESS_MODE_DISABLED
	var helper = HeadAbilitiesScript.new()
	helper.setup(player)
	player.abilities.add_child(helper)
	return {"main": main, "player": player, "head": main.get_node("KingHead"), "helper": helper}

func _finish_fixture(main: Node) -> void:
	main.queue_free()
	await process_frame

func _test_ultra_transfer_without_eagle_parts() -> void:
	var fixture := await _new_fixture()
	var player: CharacterActor = fixture.player
	var head: HeadSystem = fixture.head
	var helper = fixture.helper
	var left = player.get_node("PhysicalRig/LeftHandGrabber")
	player.get_node("Loadout").set_part("hind_left", "cat")
	player.get_node("Loadout").set_part("hind_right", "cat")
	player.abilities.state.active_species = "eagle"
	player.abilities.state.active_time_remaining = 5.0
	await _settle_player(player)
	_make_loose_near(head, player.get_node("PhysicalRig").get_hand_position("left"))
	var result: bool = helper.request_grab()
	if not result or not left.is_holding(head):
		_fail("Ultra did not transfer a loose king head to a free hand without eagle parts.")
	if not player.abilities.state.eagle_grab_chance_used:
		_fail("Successful Ultra transfer did not consume its one opportunity.")
	await _finish_fixture(fixture.main)

func _test_ultra_miss_consumes_chance() -> void:
	var fixture := await _new_fixture()
	var player: CharacterActor = fixture.player
	var head: HeadSystem = fixture.head
	var helper = fixture.helper
	player.abilities.state.active_species = "eagle"
	player.abilities.state.active_time_remaining = 5.0
	await _settle_player(player)
	_make_loose_near(head, Vector3(20.0, 2.0, 20.0))
	if helper.request_grab():
		_fail("Ultra reported success for an out-of-range king head.")
	if not player.abilities.state.eagle_grab_chance_used:
		_fail("Out-of-range Ultra attempt did not consume its one opportunity.")
	await _finish_fixture(fixture.main)

func _test_ultra_does_not_reach_through_walls() -> void:
	var fixture := await _new_fixture()
	var player: CharacterActor = fixture.player
	var head: HeadSystem = fixture.head
	var helper = fixture.helper
	player.abilities.state.active_species = "eagle"
	player.abilities.state.active_time_remaining = 5.0
	await _settle_player(player)
	var origin: Vector3 = player.global_position + Vector3.UP * 0.6
	_make_loose_near(head, origin + Vector3(0.0, 0.0, -2.0))
	var wall := _make_wall(origin + Vector3(0.0, 0.0, -1.0))
	fixture.main.add_child(wall)
	await physics_frame
	if helper.request_grab():
		_fail("Ultra transferred a king head through a wall.")
	if not player.abilities.state.eagle_grab_chance_used:
		_fail("Wall-blocked Ultra attempt did not consume its one opportunity.")
	await _finish_fixture(fixture.main)

func _test_ultra_uses_free_hand_when_other_hand_is_hooked() -> void:
	var fixture := await _new_fixture()
	var player: CharacterActor = fixture.player
	var head: HeadSystem = fixture.head
	var rig = player.get_node("PhysicalRig")
	var left: HandGrabber = rig.get_node("LeftHandGrabber")
	var right: HandGrabber = rig.get_node("RightHandGrabber")
	player.abilities.state.active_species = "eagle"
	player.abilities.state.active_time_remaining = 5.0
	await _settle_player(player)
	var wall := _make_hook_wall(fixture.main, player, rig)
	await physics_frame
	if not left.hook_surface():
		_fail("Ultra hook fixture could not establish the left static hook.")
	_make_loose_near(head, rig.get_hand_position("right"))
	if not fixture.helper.request_grab():
		_fail("Ultra did not transfer to the free right hand while the left hand was hooked.")
	if not left.hooked_surface or not is_instance_valid(left._joint):
		_fail("Ultra transfer released the existing left static hook.")
	if not right.is_holding(head):
		_fail("Ultra did not select the only free hand after a left-hand hook.")
	if not player.abilities.state.eagle_grab_chance_used:
		_fail("Successful free-hand Ultra transfer did not consume its chance.")
	await _finish_fixture(fixture.main)

func _test_ultra_with_both_hands_hooked_preserves_chance() -> void:
	var fixture := await _new_fixture()
	var player: CharacterActor = fixture.player
	var head: HeadSystem = fixture.head
	var rig = player.get_node("PhysicalRig")
	var left: HandGrabber = rig.get_node("LeftHandGrabber")
	var right: HandGrabber = rig.get_node("RightHandGrabber")
	player.abilities.state.active_species = "eagle"
	player.abilities.state.active_time_remaining = 5.0
	await _settle_player(player)
	var wall := _make_hook_wall(fixture.main, player, rig)
	await physics_frame
	if not left.hook_surface() or not right.hook_surface():
		_fail("Ultra both-hooks fixture could not establish two real static hooks.")
	_make_loose_near(head, player.global_position + Vector3(0.0, 1.2, -0.1))
	if fixture.helper.request_grab():
		_fail("Ultra transferred or replaced an object while both hands were hooked.")
	if player.abilities.state.eagle_grab_chance_used:
		_fail("Both-hook Ultra refusal consumed its chance.")
	if not is_instance_valid(left._joint) or not is_instance_valid(right._joint):
		_fail("Both-hook Ultra refusal released a static hook joint.")
	if str(fixture.helper.feedback).is_empty():
		_fail("Both-hook Ultra refusal did not explain that a hand must be freed.")
	await _finish_fixture(fixture.main)

func _test_full_hands_keep_both_and_preserve_chance() -> void:
	var fixture := await _new_fixture()
	var player: CharacterActor = fixture.player
	var helper = fixture.helper
	var rig = player.get_node("PhysicalRig")
	var left = rig.get_node("LeftHandGrabber")
	var right = rig.get_node("RightHandGrabber")
	player.abilities.state.active_species = "eagle"
	player.abilities.state.active_time_remaining = 5.0
	await _settle_player(player)
	var left_block := _make_block("LeftHeld", rig.get_hand_position("left"))
	var right_block := _make_block("RightHeld", rig.get_hand_position("right"))
	fixture.main.add_child(left_block)
	fixture.main.add_child(right_block)
	await physics_frame
	if not left.grab(left_block) or not right.grab(right_block):
		_fail("Full-hands fixture could not establish two real hand holds.")
	var head: HeadSystem = fixture.head
	_make_loose_near(head, player.global_position + Vector3(0.0, 1.4, -0.2))
	helper.request_grab()
	if left.held_body != left_block or right.held_body != right_block:
		_fail("Full-hands Ultra replaced or released an existing held object.")
	if player.abilities.state.eagle_grab_chance_used:
		_fail("Full-hands Ultra attempt consumed its opportunity.")
	if str(helper.feedback).is_empty():
		_fail("Full-hands Ultra attempt did not provide an explicit free-hand message.")
	await _finish_fixture(fixture.main)

func _test_ordinary_claw_carries_loose_head_until_landing() -> void:
	var fixture := await _new_fixture()
	var player: CharacterActor = fixture.player
	var head: HeadSystem = fixture.head
	var helper = fixture.helper
	var rig = player.get_node("PhysicalRig")
	player.get_node("Loadout").set_part("hind_left", "eagle")
	player.global_position = Vector3(-1.5, 5.0, 3.0)
	player.velocity = Vector3.ZERO
	for _frame in range(3):
		await physics_frame
	var foot: RigidBody3D = rig.get_node("LeftLeg")
	var foot_point: Vector3 = foot.global_transform * Vector3(0.0, -0.4, 0.0)
	_make_loose_near(head, foot_point + Vector3(0.0, -0.25, 0.0))
	if not helper.request_grab():
		_fail("Eagle hind-left claw did not accept a nearby loose king head from above.")
	if not is_instance_valid(helper.foot_joint):
		_fail("Ordinary claw carry did not create a physical foot pin joint.")
	if not head.is_in_group("foot_carried"):
		_fail("Foot carried king head was not marked for head-system eligibility checks.")
	var landed := false
	for _frame in range(240):
		await physics_frame
		helper.physics_step(1.0 / 60.0)
		if player.is_on_floor():
			landed = true
			break
	if not landed:
		_fail("Airborne claw fixture did not land during the normal physics run.")
	elif helper.foot_joint != null:
		_fail("Foot pin joint remained attached after the carrier landed.")
	await _finish_fixture(fixture.main)

func _test_foot_joint_stays_anchored_at_toe() -> void:
	var fixture := await _new_fixture()
	var player: CharacterActor = fixture.player
	var head: HeadSystem = fixture.head
	var helper = fixture.helper
	var rig = player.get_node("PhysicalRig")
	player.get_node("Loadout").set_part("hind_left", "eagle")
	player.global_position = Vector3(-1.5, 5.0, 3.0)
	player.velocity = Vector3.ZERO
	rig.reset_pose()
	for _frame in range(3):
		await physics_frame
	var foot: RigidBody3D = rig.get_node("LeftLeg")
	var toe_local := Vector3(0.0, -0.4, 0.0)
	var toe_start: Vector3 = foot.global_transform * toe_local
	_make_loose_near(head, toe_start + Vector3(1.0, -0.25, 0.0))
	var head_anchor_start: Vector3 = head.global_position + (toe_start - head.global_position).normalized() * 0.45
	var head_anchor_local: Vector3 = head.to_local(head_anchor_start)
	if not helper.request_grab():
		_fail("Off-center toe-anchor fixture could not establish an ordinary carry.")
	else:
		for _frame in range(30):
			await physics_frame
			helper.physics_step(1.0 / 60.0)
		var toe_after: Vector3 = foot.global_transform * toe_local
		var head_anchor_after: Vector3 = head.global_transform * head_anchor_local
		if toe_after.distance_to(head_anchor_after) >= 0.25:
			_fail("Talon joint's head surface anchor drifted %.3fm from the physical toe." % toe_after.distance_to(head_anchor_after))
	await _finish_fixture(fixture.main)

func _test_ordinary_claw_rejects_grounded_actor() -> void:
	var fixture := await _new_fixture()
	var player: CharacterActor = fixture.player
	var head: HeadSystem = fixture.head
	var helper = fixture.helper
	var rig = player.get_node("PhysicalRig")
	player.get_node("Loadout").set_part("hind_left", "eagle")
	await _settle_player(player)
	var foot: RigidBody3D = rig.get_node("LeftLeg")
	foot.global_position = player.global_position + Vector3(0.0, 1.0, 0.0)
	var foot_point: Vector3 = foot.global_transform * Vector3(0.0, -0.4, 0.0)
	_make_loose_near(head, foot_point + Vector3(0.0, -0.25, 0.2))
	if not player.is_on_floor():
		_fail("Grounded-claw fixture did not settle on the arena floor.")
	elif helper.request_grab():
		_fail("Ordinary eagle claw grabbed a head from below while its actor was grounded.")
	await _finish_fixture(fixture.main)

func _test_selected_claw_slot_replacement_releases_carry() -> void:
	var fixture := await _new_fixture()
	var player: CharacterActor = fixture.player
	var head: HeadSystem = fixture.head
	var helper = fixture.helper
	var rig = player.get_node("PhysicalRig")
	player.get_node("Loadout").set_part("hind_left", "eagle")
	player.get_node("Loadout").set_part("hind_right", "eagle")
	player.global_position = Vector3(-1.5, 5.0, 3.0)
	player.velocity = Vector3.ZERO
	rig.reset_pose()
	for _frame in range(3):
		await physics_frame
	var foot: RigidBody3D = rig.get_node("LeftLeg")
	var foot_point: Vector3 = foot.global_transform * Vector3(0.0, -0.4, 0.0)
	_make_loose_near(head, foot_point + Vector3(0.0, -0.25, 0.0))
	if not helper.request_grab():
		_fail("Slot-replacement fixture could not establish a left talon carry.")
	else:
		player.get_node("Loadout").set_part("hind_left", "cat")
		if player.get_node("Loadout").get_part("hind_right") != "eagle":
			_fail("Slot-replacement fixture did not retain the other eagle hind part.")
		helper.physics_step(1.0 / 60.0)
		if helper.is_carrying(head) or helper.foot_joint != null or head.is_in_group("foot_carried"):
			_fail("Replacing the selected eagle hind part did not release that talon carry.")
	await _finish_fixture(fixture.main)

func _test_hand_release_keeps_shared_collision_exceptions() -> void:
	var fixture := await _new_fixture()
	var player: CharacterActor = fixture.player
	var head: HeadSystem = fixture.head
	var helper = fixture.helper
	var rig = player.get_node("PhysicalRig")
	player.get_node("Loadout").set_part("hind_left", "eagle")
	player.global_position = Vector3(-1.5, 5.0, 3.0)
	player.velocity = Vector3.ZERO
	rig.reset_pose()
	for _frame in range(3):
		await physics_frame
	var foot: RigidBody3D = rig.get_node("LeftLeg")
	var foot_point: Vector3 = foot.global_transform * Vector3(0.0, -0.4, 0.0)
	_make_loose_near(head, foot_point + Vector3(0.0, -0.25, 0.0))
	var upper: RigidBody3D = rig.get_upper_body()
	if not helper.request_grab():
		_fail("Shared-exception fixture could not establish a foot carry.")
	else:
		var hand: HandGrabber = rig.get_node("LeftHandGrabber")
		head.global_position = rig.get_hand_position("left")
		PhysicsServer3D.body_set_state(head.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, head.global_transform)
		if not hand.grab(head):
			_fail("Same-actor hand could not also join the loose foot-carried head.")
		else:
			hand.release()
			if not head.get_collision_exceptions().has(player) or not head.get_collision_exceptions().has(upper):
				_fail("Releasing the same-actor hand removed collision exceptions still owned by the talon.")
			helper.release_carry()
			if head.get_collision_exceptions().has(player) or head.get_collision_exceptions().has(upper):
				_fail("Final talon release did not remove its root and upper-body collision exceptions.")
	await _finish_fixture(fixture.main)

func _test_hand_first_talon_release_clears_all_exceptions() -> void:
	var fixture := await _new_fixture()
	var player: CharacterActor = fixture.player
	var head: HeadSystem = fixture.head
	var helper = fixture.helper
	var rig = player.get_node("PhysicalRig")
	player.get_node("Loadout").set_part("hind_left", "eagle")
	player.global_position = Vector3(-1.5, 5.0, 3.0)
	player.velocity = Vector3.ZERO
	rig.reset_pose()
	for _frame in range(3):
		await physics_frame
	_make_loose_near(head, rig.get_hand_position("left"))
	var hand: HandGrabber = rig.get_node("LeftHandGrabber")
	var foot: RigidBody3D = rig.get_node("LeftLeg")
	var upper: RigidBody3D = rig.get_upper_body()
	if not hand.grab(head):
		_fail("Hand-first exception fixture could not establish a real hand hold.")
	elif not helper._attach_foot_joint(head, foot, "hind_left"):
		_fail("Hand-first exception fixture could not join the same head with the talon.")
	else:
		var hand_joint: PinJoint3D = hand._joint
		var talon_joint: PinJoint3D = helper.foot_joint
		hand.release()
		if not head.get_collision_exceptions().has(player) or not head.get_collision_exceptions().has(upper):
			_fail("Hand release removed root or upper exceptions while the talon still held the head.")
		helper.release_carry()
		for _frame in range(3):
			await process_frame
		if not head.get_collision_exceptions().is_empty():
			var remaining: Array[String] = []
			for body in head.get_collision_exceptions():
				remaining.append(body.name)
			_fail("Final talon release left collision exceptions that the earlier hand had added: %s" % ",".join(remaining))
		if is_instance_valid(hand_joint) or is_instance_valid(talon_joint):
			_fail("Released hand or talon PinJoint3D remained in the scene.")
	await _finish_fixture(fixture.main)

func _test_head_system_clears_talon_on_reset_and_wear() -> void:
	var fixture := await _new_fixture()
	var player: CharacterActor = fixture.player
	var bot: CharacterActor = fixture.main.get_node("Bot")
	var head: HeadSystem = fixture.head
	var helper = fixture.helper
	var rig = player.get_node("PhysicalRig")
	player.get_node("Loadout").set_part("hind_left", "eagle")
	player.global_position = Vector3(-1.5, 5.0, 3.0)
	player.velocity = Vector3.ZERO
	rig.reset_pose()
	for _frame in range(3):
		await physics_frame
	var foot: RigidBody3D = rig.get_node("LeftLeg")
	var foot_point: Vector3 = foot.global_transform * Vector3(0.0, -0.4, 0.0)
	_make_loose_near(head, foot_point + Vector3(0.0, -0.25, 0.0))
	if not helper.request_grab():
		_fail("Head reset fixture could not establish a talon carry.")
	else:
		if not head.is_grabbed():
			_fail("HeadSystem.is_grabbed did not recognize a foot-carried head.")
		head.reset_to_drop()
		if helper.foot_joint != null or head.has_meta("talon_holder") or head.is_in_group("foot_carried"):
			_fail("HeadSystem.reset_to_drop left an active foot carry.")
		player.global_position = Vector3(-1.5, 5.0, 3.0)
		player.velocity = Vector3.ZERO
		rig.reset_pose()
		for _frame in range(3):
			await physics_frame
		foot_point = foot.global_transform * Vector3(0.0, -0.4, 0.0)
		_make_loose_near(head, foot_point + Vector3(0.0, -0.25, 0.0))
		if helper.request_grab():
			head.attach_to_carrier(bot.participant_id, bot)
			if helper.foot_joint != null or head.has_meta("talon_holder") or head.state != HeadSystem.State.WORN:
				_fail("HeadSystem.attach_to_carrier left an active foot carry.")
		else:
			_fail("Head attach fixture could not re-establish the talon carry.")
	await _finish_fixture(fixture.main)

func _test_ordinary_claw_only_drops_enemy_crown() -> void:
	var fixture := await _new_fixture()
	var main: Node = fixture.main
	var player: CharacterActor = fixture.player
	var bot: CharacterActor = main.get_node("Bot")
	var head: HeadSystem = fixture.head
	var helper = fixture.helper
	player.team_id = "blue"
	bot.team_id = "red"
	player.get_node("Loadout").set_part("hind_right", "eagle")
	bot.set_carrier_enabled(true)
	head.attach_to_carrier(bot.participant_id, bot)
	player.global_position = Vector3(0.0, 6.0, 0.0)
	player.velocity = Vector3.ZERO
	player.get_node("PhysicalRig").reset_pose()
	for _frame in range(3):
		await physics_frame
	var foot: RigidBody3D = player.get_node("PhysicalRig/RightLeg")
	var foot_point: Vector3 = foot.global_transform * Vector3(0.0, -0.4, 0.0)
	head.global_position = foot_point + Vector3(0.0, -0.25, 0.0)
	PhysicsServer3D.body_set_state(head.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, head.global_transform)
	if not helper.request_grab():
		_fail("Eagle hind-right claw did not knock an enemy king head loose.")
	if head.state != HeadSystem.State.LOOSE or bot.is_carrier:
		_fail("Enemy king head knockoff did not leave a loose head and clear carrier status.")
	if helper.foot_joint != null:
		_fail("Knocking a worn enemy crown loose captured it immediately.")
	# A same-team carrier is never dislodged by an ordinary claw.
	bot.set_carrier_enabled(true)
	head.attach_to_carrier(bot.participant_id, bot)
	player.team_id = "red"
	if helper.request_grab() or head.state != HeadSystem.State.WORN or not bot.is_carrier:
		_fail("Ordinary claw dislodged a worn teammate king head.")
	await _finish_fixture(main)

func _test_foot_carry_releases_on_fall_and_helper_exit() -> void:
	var fixture := await _new_fixture()
	var player: CharacterActor = fixture.player
	var head: HeadSystem = fixture.head
	var helper = fixture.helper
	var rig = player.get_node("PhysicalRig")
	player.get_node("Loadout").set_part("hind_left", "eagle")
	player.global_position = Vector3(-1.5, 5.0, 3.0)
	player.velocity = Vector3.ZERO
	rig.reset_pose()
	for _frame in range(3):
		await physics_frame
	var foot: RigidBody3D = rig.get_node("LeftLeg")
	var foot_point: Vector3 = foot.global_transform * Vector3(0.0, -0.4, 0.0)
	_make_loose_near(head, foot_point + Vector3(0.0, -0.25, 0.0))
	if not helper.request_grab() or not is_instance_valid(helper.foot_joint):
		_fail("Fall cleanup fixture did not establish an eagle foot carry.")
	else:
		player.action_state = CharacterActor.ActionState.FALLEN
		helper.physics_step(1.0 / 60.0)
		if helper.foot_joint != null or head.is_in_group("foot_carried"):
			_fail("Fall state did not release the ordinary foot carry.")
		player.action_state = CharacterActor.ActionState.STANDING
		player.global_position = Vector3(-1.5, 5.0, 3.0)
		player.velocity = Vector3.ZERO
		rig.reset_pose()
		for _frame in range(3):
			await physics_frame
		foot_point = foot.global_transform * Vector3(0.0, -0.4, 0.0)
		_make_loose_near(head, foot_point + Vector3(0.0, -0.25, 0.0))
		if helper.request_grab():
			var carry_joint: PinJoint3D = helper.foot_joint
			helper.queue_free()
			await process_frame
			if is_instance_valid(carry_joint) or head.is_in_group("foot_carried"):
				_fail("Removing the helper did not release its joint and carry marker.")
		else:
			_fail("Helper exit cleanup fixture could not re-establish a foot carry.")
	await _finish_fixture(fixture.main)

func _settle_player(player: CharacterActor) -> void:
	for _frame in range(40):
		await physics_frame
	player.velocity = Vector3.ZERO
	player.global_position = Vector3(-1.5, 2.5, 3.0)
	for _frame in range(2):
		await physics_frame

func _make_loose_near(head: HeadSystem, position: Vector3) -> void:
	if head.state == HeadSystem.State.WORN and is_instance_valid(head.carrier_node):
		head.detach_from_carrier(Vector3.ZERO)
	head.state = HeadSystem.State.LOOSE
	head.remove_from_group("worn")
	head.add_to_group("grabbable")
	head.global_position = position
	PhysicsServer3D.body_set_state(head.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, head.global_transform)
	head.linear_velocity = Vector3.ZERO
	head.angular_velocity = Vector3.ZERO
	head.sleeping = false

func _make_block(node_name: String, position: Vector3) -> RigidBody3D:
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

func _make_wall(position: Vector3) -> StaticBody3D:
	var wall := StaticBody3D.new()
	wall.name = "UltraTestWall"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.0, 2.0, 0.2)
	shape.shape = box
	wall.add_child(shape)
	wall.position = position
	return wall

func _make_hook_wall(main: Node, actor: CharacterActor, rig: PhysicalRig) -> StaticBody3D:
	var forward := -actor.global_basis.z
	var shoulder: Vector3 = rig.get_upper_body().global_transform * Vector3(-0.36, 0.4, 0.0)
	var ray_start := shoulder + forward * 0.08
	var ray_end: Vector3 = rig.get_hand_position("left") + forward * 1.1
	var wall := StaticBody3D.new()
	wall.name = "HeadAbilitiesHookWall"
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(8.0, 4.0, 0.2)
	shape.shape = box
	wall.add_child(shape)
	wall.position = ray_start.lerp(ray_end, 0.5)
	main.add_child(wall)
	return wall

func _fail(reason: String) -> void:
	failures.append(reason)
