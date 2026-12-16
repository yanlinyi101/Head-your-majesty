extends SceneTree

const MainScene := preload("res://scenes/Main.tscn")
const AnimalHeadScene := preload("res://scenes/AnimalHead.tscn")
const HeadSystemScript := preload("res://scripts/game/head_system.gd")

var failures: Array[String] = []

func _initialize() -> void:
	await process_frame
	for gesture in ["tap", "look", "release"]:
		await _test_short_lift(gesture)
	await _test_animal_swap("cat", "eagle")
	await _test_animal_swap("eagle", "cat")
	await _test_animal_to_king("cat")
	await _test_animal_to_king("eagle")
	await _test_crown_to_animal("cat", false)
	await _test_crown_to_animal("eagle", true)
	await _test_empty_hands_keep_crown()
	await _test_unraised_head_keeps_crown()
	await _test_offside_head_keeps_crown()
	await _test_crown_swap_preserves_other_hand()
	if failures.is_empty():
		print("HEAD SWAP INPUT TESTS PASSED")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)

func _test_short_lift(gesture: String) -> void:
	var game := preload("res://scenes/TeamMain.tscn").instantiate()
	root.add_child(game)
	for brain in get_nodes_in_group("bot_brains"):
		brain.set_physics_process(false)
	for frame in 90:
		await physics_frame
	var actor: CharacterActor = game.player
	var rig: PhysicalRig = actor.get_node("PhysicalRig")
	var king: HeadSystem = game.king_head
	king.global_position = rig.get_hand_position("right") - actor.global_basis.z * 0.27
	king.global_basis = Basis.IDENTITY
	king.linear_velocity = Vector3.ZERO
	king.angular_velocity = Vector3.ZERO
	PhysicsServer3D.body_set_state(king.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, king.global_transform)
	king.mark_landed()
	var grip := InputEventMouseButton.new()
	grip.button_index = MOUSE_BUTTON_RIGHT
	grip.pressed = true
	Input.parse_input_event(grip)
	Input.flush_buffered_events()
	for frame in 30:
		await physics_frame
	if not rig.get_node("RightHandGrabber").is_holding(king):
		_fail(gesture + ": mouse grab failed to acquire the king head")
	if gesture == "look":
		_move_mouse_y(-380)
		for frame in 5:
			await physics_frame
		_move_mouse_y(380)
	else:
		Input.parse_input_event(_r_key_event(true))
		Input.flush_buffered_events()
		Input.parse_input_event(_r_key_event(false))
		Input.flush_buffered_events()
	if gesture == "release":
		grip.pressed = false
		Input.parse_input_event(grip)
		Input.flush_buffered_events()
	for frame in 150:
		await physics_frame
		if actor.is_carrier:
			break
	if actor.is_carrier != (gesture != "release"):
		_fail(gesture + ": brief lift must finish while the same head remains held")
	grip.pressed = false
	Input.parse_input_event(grip)
	Input.flush_buffered_events()
	game.free()
	await process_frame

func _move_mouse_y(amount: float) -> void:
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(0, amount)
	Input.parse_input_event(motion)
	Input.flush_buffered_events()

func _new_main() -> Node:
	var main := MainScene.instantiate()
	root.add_child(main)
	await process_frame
	main.get_node("BotBrain").set_physics_process(false)
	main.get_node("Bot").set_physics_process(false)
	var player: CharacterActor = main.get_node("Player")
	player.reset_from_out_of_bounds(Vector3(0.0, 2.5, 0.0))
	player.get_node("PhysicalRig").reset_pose()
	for _frame in range(60):
		await physics_frame
	if not player.can_interact():
		_fail("Swap fixture did not settle into STANDING.")
	return main

func _make_animal(main: Node, actor: CharacterActor, species: String) -> RigidBody3D:
	var loadout: CharacterLoadout = actor.get_node("Loadout")
	var previous_species := loadout.get_part("head")
	loadout.set_part("head", species)
	var source := actor.get_node("CatVisual").get_head_mesh() as MeshInstance3D
	loadout.set_part("head", previous_species)
	var animal := AnimalHeadScene.instantiate() as RigidBody3D
	main.add_child(animal)
	animal.set("species", species)
	animal.set_visual(source)
	return animal

func _grab_with_hand(animal: RigidBody3D, actor: CharacterActor, side: String) -> HandGrabber:
	var rig: PhysicalRig = actor.get_node("PhysicalRig")
	var hand := rig.get_node("%sHandGrabber" % side.capitalize()) as HandGrabber
	hand.release()
	animal.global_position = rig.get_hand_position(side)
	animal.force_update_transform()
	PhysicsServer3D.body_set_state(animal.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, animal.global_transform)
	if not hand.grab(animal):
		_fail("Real %s-hand PinJoint could not grab the %s head." % [side, animal.get("species")])
	return hand

func _grab_with_both_hands(body: RigidBody3D, actor: CharacterActor) -> Array[HandGrabber]:
	var rig: PhysicalRig = actor.get_node("PhysicalRig")
	var left := rig.get_node("LeftHandGrabber") as HandGrabber
	var right := rig.get_node("RightHandGrabber") as HandGrabber
	left.release()
	right.release()
	body.global_position = (rig.get_hand_position("left") + rig.get_hand_position("right")) * 0.5
	body.force_update_transform()
	PhysicsServer3D.body_set_state(body.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, body.global_transform)
	if not left.grab(body):
		_fail("Real left-hand PinJoint could not grab the shared animal head.")
	if not right.grab(body):
		_fail("Real right-hand PinJoint could not share the animal head.")
	return [left, right]

func _press_r(frames: int = 600, until: Callable = Callable()) -> void:
	var key_down := _r_key_event(true)
	Input.parse_input_event(key_down)
	Input.flush_buffered_events()
	if not Input.is_action_pressed("lift_arms"):
		_fail("R key event did not reach the lift_arms action state.")
	# Let one physics tick observe the real key-down before releasing a tap.
	# This mirrors a short physical key press and prevents down/up coalescing.
	await physics_frame
	for _frame in range(frames):
		await physics_frame
		if until.is_valid() and until.call():
			break
	var key_up := _r_key_event(false)
	Input.parse_input_event(key_up)
	Input.flush_buffered_events()
	await physics_frame

func _r_key_event(pressed: bool) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = KEY_R
	event.physical_keycode = KEY_R
	event.pressed = pressed
	return event

func _test_animal_swap(old_species: String, new_species: String) -> void:
	var main: Node = await _new_main()
	var actor: CharacterActor = main.get_node("Player")
	actor.get_node("Loadout").set_part("head", old_species)
	var incoming := _make_animal(main, actor, new_species)
	var hand := _grab_with_hand(incoming, actor, "left")
	var swapped := func() -> bool: return actor.get_node("Loadout").get_part("head") == new_species
	await _press_r(600, swapped)
	if actor.get_node("Loadout").get_part("head") != new_species:
		_fail("R failed animal swap %s to %s." % [old_species, new_species])
	if hand.held_body != null or is_instance_valid(incoming):
		_fail("R animal swap %s to %s left the incoming head held or unfreed." % [old_species, new_species])
	var old_dropped := _find_animal(main, old_species)
	if old_dropped == null:
		_fail("R animal swap %s to %s did not drop exactly the prior species." % [old_species, new_species])
	main.free()
	await process_frame

func _test_animal_to_king(old_species: String) -> void:
	var main: Node = await _new_main()
	var actor: CharacterActor = main.get_node("Player")
	actor.get_node("Loadout").set_part("head", old_species)
	var king := main.get_node("KingHead") as HeadSystem
	king.mark_landed()
	var rig: PhysicalRig = actor.get_node("PhysicalRig")
	var right := _grab_with_hand(king, actor, "right")
	var worn := func() -> bool: return king.state == HeadSystem.State.WORN
	await _press_r(600, worn)
	if king.state != HeadSystem.State.WORN or king.carrier_node != actor or not actor.is_carrier:
		_fail("R did not wear King while replacing an equipped %s head." % old_species)
	if actor.get_node("Loadout").get_part("head") != "" or right.held_body != null:
		_fail("Wearing King did not clear the %s head and release its hand." % old_species)
	if _find_animal(main, old_species) == null:
		_fail("Wearing King did not drop the equipped %s head." % old_species)
	main.free()
	await process_frame

func _test_crown_to_animal(species: String, shared_hands: bool) -> void:
	var main: Node = await _new_main()
	var actor: CharacterActor = main.get_node("Player")
	var loadout: CharacterLoadout = actor.get_node("Loadout")
	loadout.set_part("head", "")
	var state: UltraState = actor.abilities.state
	state.stored_species = "cat"
	var king := main.get_node("KingHead") as HeadSystem
	king.attach_to_carrier(actor.participant_id, actor)
	var match_controller: MatchController = main.get_node("MatchController")
	var score_before := int(match_controller.scores.get(actor.participant_id, 0))
	match_controller.advance_match_time(2.0)
	var score_while_crowned := int(match_controller.scores.get(actor.participant_id, 0))
	if score_while_crowned <= score_before:
		_fail("Crown swap fixture did not begin with active carrier scoring.")
	var incoming := _make_animal(main, actor, species)
	var hands: Array[HandGrabber]
	if shared_hands:
		hands = _grab_with_both_hands(incoming, actor)
	else:
		hands = [_grab_with_hand(incoming, actor, "left")]
	var swapped := func() -> bool: return loadout.get_part("head") == species and not actor.is_carrier
	await _press_r(600, swapped)
	if king.state != HeadSystem.State.LOOSE or not king.is_in_group("grabbable") or king.is_in_group("worn"):
		_fail("R did not drop the crowned King as a loose grabbable head.")
	if actor.is_carrier or match_controller.current_carrier_id != "" or state.crowned:
		_fail("Dropping King to wear an animal did not stop carrier scoring and unlock Ultra.")
	if loadout.get_part("head") != species or hands[0].held_body != null or (shared_hands and hands[1].held_body != null) or is_instance_valid(incoming):
		_fail("Crowned-to-%s swap did not equip the animal and release its incoming head." % species)
	if king.global_position.distance_to(actor.global_position) < 1.0 or main.call("_head_is_at_crown", actor):
		_fail("Dropped King remained inside the player's body or crown position.")
	if _count_heads_of_type(main, HeadSystemScript) != 1 or _find_animal(main, species) != null:
		_fail("Crowned-to-%s swap duplicated King or retained the equipped animal as loose." % species)
	var score_after_swap := int(match_controller.scores.get(actor.participant_id, 0))
	match_controller.advance_match_time(2.0)
	if int(match_controller.scores.get(actor.participant_id, 0)) != score_after_swap:
		_fail("Carrier score continued after the physical crown swap.")
	if not state.release() or state.active_species != "cat":
		_fail("Dropping King did not unlock the stored Ultra.")
	for _frame in range(3):
		await physics_frame
	if king.state != HeadSystem.State.LOOSE or match_controller.current_carrier_id != "":
		_fail("The side-dropped King immediately returned to the player's crown.")
	var bot: CharacterActor = main.get_node("Bot")
	var bot_rig: PhysicalRig = bot.get_node("PhysicalRig")
	var bot_hand: HandGrabber = bot_rig.get_node("LeftHandGrabber")
	bot_hand.release()
	king.global_position = bot_rig.get_hand_position("left")
	king.force_update_transform()
	PhysicsServer3D.body_set_state(king.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, king.global_transform)
	if not bot_hand.grab(king):
		_fail("Dropped King was not available for a third-party contested physical grab.")
	main.free()
	await process_frame

func _test_empty_hands_keep_crown() -> void:
	var main: Node = await _new_main()
	var actor: CharacterActor = main.get_node("Player")
	var king := main.get_node("KingHead") as HeadSystem
	king.attach_to_carrier(actor.participant_id, actor)
	await _press_r(2)
	if king.state != HeadSystem.State.WORN or not actor.is_carrier or main.get_node("MatchController").current_carrier_id != actor.participant_id:
		_fail("Pressing R with no animal head held unexpectedly removed the King crown.")
	main.free()
	await process_frame

func _test_unraised_head_keeps_crown() -> void:
	var main: Node = await _new_main()
	var actor: CharacterActor = main.get_node("Player")
	var king := main.get_node("KingHead") as HeadSystem
	king.attach_to_carrier(actor.participant_id, actor)
	var incoming := _make_animal(main, actor, "eagle")
	var hand := _grab_with_hand(incoming, actor, "left")
	for _frame in range(30):
		await physics_frame
	if not actor.is_carrier or king.state != HeadSystem.State.WORN or hand.held_body != incoming or actor.get_node("Loadout").get_part("head") != "":
		_fail("An unraised held animal head unexpectedly replaced the worn King.")
	main.free()
	await process_frame

func _test_offside_head_keeps_crown() -> void:
	var main: Node = await _new_main()
	var actor: CharacterActor = main.get_node("Player")
	var king := main.get_node("KingHead") as HeadSystem
	king.attach_to_carrier(actor.participant_id, actor)
	var incoming := _make_animal(main, actor, "eagle")
	var hand := _grab_with_hand(incoming, actor, "left")
	var rig: PhysicalRig = actor.get_node("PhysicalRig")
	rig.set_raised(true)
	incoming.global_position = rig.get_crown_position() + Vector3(1.05, 0.0, 0.0)
	incoming.force_update_transform()
	PhysicsServer3D.body_set_state(incoming.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, incoming.global_transform)
	main.call("_equip_animal_head", actor, incoming)
	if not actor.is_carrier or king.state != HeadSystem.State.WORN or actor.get_node("Loadout").get_part("head") != "":
		_fail("An off-side raised animal head incorrectly replaced the worn King.")
	if hand.held_body != incoming or incoming.is_queued_for_deletion():
		_fail("An off-side animal head was consumed or released despite failing crown reach.")
	main.free()
	await process_frame

func _test_crown_swap_preserves_other_hand() -> void:
	var main: Node = await _new_main()
	var actor: CharacterActor = main.get_node("Player")
	var king := main.get_node("KingHead") as HeadSystem
	king.attach_to_carrier(actor.participant_id, actor)
	var incoming := _make_animal(main, actor, "cat")
	var left := _grab_with_hand(incoming, actor, "left")
	var other_body := _make_grabbable("UnrelatedHeldBlock", Vector3.ZERO)
	main.add_child(other_body)
	var right := _grab_with_hand(other_body, actor, "right")
	incoming.global_position = main.call("_crown_position", actor)
	incoming.force_update_transform()
	PhysicsServer3D.body_set_state(incoming.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, incoming.global_transform)
	main.call("_equip_animal_head", actor, incoming)
	if actor.is_carrier or king.state != HeadSystem.State.LOOSE:
		_fail("Unrelated-hand regression did not drop the owner's crown before equipping the animal.")
	if left.held_body != null or not incoming.is_queued_for_deletion():
		_fail("Crown replacement did not release only its incoming animal head.")
	if right.held_body != other_body or right.get("_joint") == null:
		_fail("Crown replacement released an unrelated object in the other hand.")
	main.free()
	await process_frame

func _find_animal(main: Node, species: String) -> RigidBody3D:
	for node in main.get_tree().get_nodes_in_group("animal_heads"):
		if node is RigidBody3D and node.get("species") == species:
			return node
	return null

func _count_heads_of_type(main: Node, script_type: Script) -> int:
	var count := 0
	for node in main.get_tree().get_nodes_in_group("grabbable"):
		if node.get_script() == script_type:
			count += 1
	return count

func _make_grabbable(node_name: String, position: Vector3) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.name = node_name
	body.mass = 0.5
	body.collision_layer = 1
	body.collision_mask = 1
	body.add_to_group("grabbable")
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.15
	shape.shape = sphere
	body.add_child(shape)
	body.position = position
	return body

func _fail(message: String) -> void:
	failures.append(message)
