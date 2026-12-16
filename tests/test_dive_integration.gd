extends SceneTree

const MainScene := preload("res://scenes/Main.tscn")
const HeadSystem := preload("res://scripts/game/head_system.gd")
const CharacterActorScript := preload("res://scripts/characters/character_actor.gd")
const Tuning := preload("res://scripts/util/tuning.gd")

var failures: Array[String] = []
var initial_mouse_mode := Input.mouse_mode

func _initialize() -> void:
	# The 64x64 headless viewport puts the debug Reset button over the mouse probe.
	if DisplayServer.get_name() == "headless":
		root.content_scale_size = Vector2i(1280, 720)
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	await _test_carrier_knockdown_stops_scoring()
	await _test_same_dive_hits_once()
	await _test_incapacitated_grabs_and_bot_pickup()
	await _test_camera_turn_keeps_dive_direction_locked()
	await _test_diving_impact_and_fallen_timer_reset()
	await _test_finish_stops_dive_and_reset_restores_rig()
	await _test_finished_airborne_fall_is_frozen()
	Input.action_release("grab_left")
	Input.action_release("grab_right")
	Input.action_release("lift_arms")
	Input.mouse_mode = initial_mouse_mode
	if failures.is_empty():
		print("DIVE INTEGRATION TESTS PASSED")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)

func _test_carrier_knockdown_stops_scoring() -> void:
	var main := MainScene.instantiate()
	root.add_child(main)
	await _settle_main(main)
	var attacker = main.get_node("Player")
	var carrier = main.get_node("Bot")
	var head: HeadSystem = main.get_node("KingHead")
	var match_controller = main.get_node("MatchController")
	main.get_node("BotBrain").set_physics_process(false)
	main._wear_head(carrier)
	if not carrier.is_carrier or head.state != HeadSystem.State.WORN:
		failures.append("Carrier knockdown fixture could not put the head on the BOT.")
	else:
		carrier.receive_lunge(attacker, 10.0)
		for _frame in range(6):
			await physics_frame
		var torso_tilt := clampf(carrier.global_basis.y.dot(Vector3.UP), -1.0, 1.0)
		if torso_tilt > 0.95:
			failures.append("Carrier knockdown: severe hit did not visibly tilt the target torso.")
		if carrier.action_state != CharacterActorScript.ActionState.FALLEN:
			failures.append("Carrier knockdown: severe hit did not enter FALLEN.")
		if carrier.is_carrier or head.state == HeadSystem.State.WORN or match_controller.current_carrier_id != "":
			failures.append("Carrier knockdown: severe hit did not drop the carried head and clear scoring ownership.")
		var score_after_drop := int(match_controller.scores.get("bot_1", 0))
		match_controller.advance_match_time(3.0)
		if int(match_controller.scores.get("bot_1", 0)) != score_after_drop:
			failures.append("Carrier knockdown: BOT kept scoring after the head was knocked loose.")
	main.free()
	await process_frame

func _test_same_dive_hits_once() -> void:
	var main := MainScene.instantiate()
	root.add_child(main)
	await _settle_main(main)
	var attacker = main.get_node("Player")
	var target = main.get_node("Bot")
	main.get_node("BotBrain").set_physics_process(false)
	attacker.set_physics_process(false)
	target.set_physics_process(false)
	attacker.set_move_direction(Vector3.ZERO)
	target.set_move_direction(Vector3.ZERO)
	attacker.velocity = Vector3.ZERO
	target.velocity = Vector3.ZERO
	attacker.global_position = Vector3(0.0, 2.4, 0.0)
	target.global_position = Vector3(0.45, 2.4, 0.0)
	attacker.set_facing_yaw(PI * 0.5)
	var hit_count := [0]
	target.lunge_hit.connect(func(_source, _victim, _impact): hit_count[0] += 1)
	attacker.request_lunge()
	attacker.set_physics_process(true)
	await physics_frame
	attacker.set_physics_process(false)
	if attacker.action_state != CharacterActorScript.ActionState.DIVING or not attacker.is_lunging():
		failures.append("Single-hit fixture did not enter an active dive through request_lunge().")
	attacker.global_position = target.global_position + Vector3(0.8, 0.0, 0.0)
	main._check_lunge_contacts()
	var first_velocity: Vector3 = target.velocity
	var first_position: Vector3 = target.global_position
	main._check_lunge_contacts()
	if hit_count[0] != 1:
		failures.append("One dive should signal exactly once per target; observed %d at %.3fm." % [hit_count[0], attacker.global_position.distance_to(target.global_position)])
	if target.velocity.distance_to(first_velocity) > 0.001:
		failures.append("Repeated contact reapplied knockback during the same dive.")
	if first_velocity.length() < 1.0 or first_position.distance_to(target.global_position) > 0.001:
		failures.append("First lunge contact did not produce measurable knockback momentum.")
	main.free()
	await process_frame

func _test_incapacitated_grabs_and_bot_pickup() -> void:
	var main := MainScene.instantiate()
	root.add_child(main)
	await _settle_main(main)
	var player = main.get_node("Player")
	var bot = main.get_node("Bot")
	var head: HeadSystem = main.get_node("KingHead")
	var block: RigidBody3D = main.get_node("CarryBlockA")
	var player_left = player.get_node("PhysicalRig/LeftHandGrabber")
	var bot_left = bot.get_node("PhysicalRig/LeftHandGrabber")
	var bot_brain = main.get_node("BotBrain")
	bot_brain.set_physics_process(false)
	bot.set_carrier_enabled(false)
	block.global_position = player.get_node("PhysicalRig").get_hand_position("left")
	block.linear_velocity = Vector3.ZERO
	if not player_left.grab(block) or player_left.held_body != block:
		failures.append("Incapacitated-grab fixture could not establish a real held block while standing.")
	player._enter_fallen()
	if player_left.held_body != null:
		failures.append("Entering FALLEN did not release the fixture's actually held block.")
	head.reset_to_drop()
	head.mark_landed()
	head.freeze = true
	head.global_position = bot.global_position + Vector3(0.0, 1.0, 0.0)
	for action_state in [CharacterActorScript.ActionState.FALLEN, CharacterActorScript.ActionState.GETTING_UP]:
		player.action_state = action_state
		bot.action_state = action_state
		if player.can_interact() or bot.can_interact():
			failures.append("FALLEN/GETTING_UP must disable interaction for both actors.")
		if player_left.grab(block):
			failures.append("Explicit player grab succeeded while actor was FALLEN/GETTING_UP.")
		if head.can_pick_up(bot):
			failures.append("Loose head considered a FALLEN/GETTING_UP BOT eligible for pickup.")
		bot_brain._seek_head()
		if bot.is_carrier or head.state == HeadSystem.State.WORN:
			failures.append("BOT brain picked up the loose head while FALLEN/GETTING_UP.")
		if bot_left.grab(head):
			failures.append("Explicit BOT hand grab succeeded while FALLEN/GETTING_UP.")
	main.free()
	await process_frame

func _test_camera_turn_keeps_dive_direction_locked() -> void:
	var main := MainScene.instantiate()
	root.add_child(main)
	await _settle_main(main)
	var actor = main.get_node("Player")
	var controller = main.get_node("PlayerController")
	var pivot: Node3D = main.get_node("Player/CameraPivot")
	main.get_node("BotBrain").set_physics_process(false)
	actor.set_facing_yaw(0.0)
	actor.request_lunge()
	await physics_frame
	for _frame in range(6):
		await physics_frame
	var locked_direction: Vector3 = actor._locked_lunge_direction
	if actor.action_state != CharacterActorScript.ActionState.DIVING:
		failures.append("Camera/direction fixture did not enter DIVING.")
	var root_up_before: Vector3 = actor.global_basis.y.normalized()
	_send_mouse_motion(Vector2(240.0, 0.0))
	await physics_frame
	var camera_forward_before := Vector3(0.0, 0.0, -1.0)
	var camera_forward_after := -pivot.global_basis.z
	var horizontal_forward := Vector2(camera_forward_after.x, camera_forward_after.z).normalized()
	if camera_forward_before.dot(Vector3(horizontal_forward.x, 0.0, horizontal_forward.y)) > 0.95:
		failures.append("root.push_input mouse motion did not turn the camera during a dive.")
	var actor_forward := Vector3(-actor.global_basis.z.x, 0.0, -actor.global_basis.z.z).normalized()
	if actor_forward.dot(locked_direction) < 0.95:
		failures.append("Mouse look changed the diving actor's locked heading.")
	if Vector2(actor.velocity.x, actor.velocity.z).normalized().dot(Vector2(locked_direction.x, locked_direction.z)) < 0.95:
		failures.append("In-flight horizontal momentum no longer follows the captured dive heading.")
	var controller_yaw: float = controller._yaw
	var expected_pivot_basis := Basis(Vector3.UP, controller_yaw) * Basis(Vector3.RIGHT, controller._pitch)
	if pivot.global_basis.y.dot(expected_pivot_basis.y) < 0.99:
		failures.append("Camera pivot orientation inherited the diving root tilt instead of staying independent.")
	var expected_pivot_position: Vector3 = actor.global_position + Vector3(0.0, 1.2, 0.0)
	if pivot.global_position.distance_to(expected_pivot_position) > 0.05:
		failures.append("Camera pivot position no longer tracks the actor independently while diving.")
	if root_up_before.dot(Vector3.UP) > 0.95:
		failures.append("Dive fixture did not tilt the physical root while checking camera independence.")
	main.free()
	await process_frame

func _test_diving_impact_and_fallen_timer_reset() -> void:
	var main := MainScene.instantiate()
	root.add_child(main)
	await _settle_main(main)
	var attacker = main.get_node("Player")
	var target = main.get_node("Bot")
	main.get_node("BotBrain").set_physics_process(false)
	attacker.set_physics_process(false)
	target.set_move_direction(Vector3.ZERO)
	target.velocity = Vector3.ZERO
	# Measure lateral knockback on clear ground, away from the loose crown at centre.
	target.global_position = Vector3(5.0, 2.4, 0.0)
	for _frame in range(20):
		await physics_frame
	target.set_facing_yaw(PI * 0.5)
	target.request_lunge()
	await physics_frame
	if target.action_state != CharacterActorScript.ActionState.DIVING or not target.is_lunging():
		failures.append("Side-impact fixture did not enter a real DIVING state through request_lunge().")
	var locked_direction: Vector3 = target._locked_lunge_direction
	var side_direction := Vector3(-locked_direction.z, 0.0, locked_direction.x).normalized()
	target.set_physics_process(false)
	attacker.global_position = target.global_position - side_direction * 2.0
	var hit_position: Vector3 = target.global_position
	target.receive_lunge(attacker, 12.0)
	if target.action_state != CharacterActorScript.ActionState.FALLEN:
		failures.append("A 12-strength side hit did not knock an active diver into FALLEN.")
	var side_speed: float = target.velocity.dot(side_direction)
	if side_speed < 8.0:
		failures.append("Side hit added only %.3f m/s perpendicular momentum instead of at least 8 m/s." % side_speed)
	target.set_physics_process(true)
	await physics_frame
	var side_displacement: Vector3 = target.global_position - hit_position
	if target.action_state != CharacterActorScript.ActionState.FALLEN:
		failures.append("Diver did not stay FALLEN on the physical frame after the side hit.")
	if side_displacement.dot(side_direction) < 0.05 or target.velocity.dot(side_direction) < 6.0:
		failures.append("Next frame lateral travel/velocity was %.3fm / %.3fm/s; old dive lock may have overwritten side impact." % [side_displacement.dot(side_direction), target.velocity.dot(side_direction)])
	if absf(locked_direction.dot(side_direction)) > 0.1:
		failures.append("Side-impact fixture was not perpendicular to the locked dive direction.")
	var wait_frames := 0
	while target.action_state == CharacterActorScript.ActionState.FALLEN and target._fall_elapsed < Tuning.FALLEN_SECONDS - 0.15 and wait_frames < 90:
		await physics_frame
		wait_frames += 1
	if target.action_state != CharacterActorScript.ActionState.FALLEN:
		failures.append("Diver did not remain grounded in FALLEN long enough for a near-timeout hit fixture.")	
	else:
		target.set_physics_process(false)
		target._fall_elapsed = Tuning.FALLEN_SECONDS - 1.0 / 60.0
		target.receive_lunge(attacker, 10.0)
		if target.action_state != CharacterActorScript.ActionState.FALLEN or target._fall_elapsed > 0.05:
			failures.append("A second hit near the FALLEN timeout did not restart the fall recovery timer.")
		target.set_physics_process(true)
		await physics_frame
		if target.action_state != CharacterActorScript.ActionState.FALLEN:
			failures.append("A near-timeout hit let the actor enter GETTING_UP on the next physical frame.")
	main.free()
	await process_frame

func _test_finish_stops_dive_and_reset_restores_rig() -> void:
	var main := MainScene.instantiate()
	root.add_child(main)
	await _settle_main(main)
	var actor = main.get_node("Player")
	main.get_node("BotBrain").set_physics_process(false)
	actor.request_lunge()
	await physics_frame
	if actor.action_state != CharacterActorScript.ActionState.DIVING or not actor.is_lunging():
		failures.append("Match-finish fixture did not start a real dive.")
	var finish_position: Vector3 = actor.global_position
	var finish_state: int = actor.action_state
	var finish_up: Vector3 = actor.global_basis.y.normalized()
	var rig = actor.get_node("PhysicalRig")
	main.get_node("MatchController").finish_match()
	if actor.is_lunging() or actor.velocity.x != 0.0 or actor.velocity.z != 0.0:
		failures.append("Match finish left active lunge time or horizontal dash momentum.")
	actor.request_lunge()
	for _frame in range(6):
		await physics_frame
	if actor.action_state != finish_state or actor.is_lunging() or actor.can_act() or actor.can_interact() or actor.global_position.distance_to(finish_position) > 0.05:
		failures.append("In-flight dive resumed movement or accepted a new action after match finish.")
	if actor.global_basis.y.normalized().dot(finish_up) < 0.99:
		failures.append("Match finish changed the in-flight torso pose instead of freezing it.")
	for limb in rig.get_children():
		if limb is RigidBody3D and not limb.freeze:
			failures.append("Match finish left a ragdoll limb unfrozen.")
			break
	main.free()
	await process_frame

func _test_finished_airborne_fall_is_frozen() -> void:
	var main := MainScene.instantiate()
	root.add_child(main)
	await _settle_main(main)
	var actor = main.get_node("Player")
	main.get_node("BotBrain").set_physics_process(false)
	actor.action_state = CharacterActorScript.ActionState.FALLEN
	actor.basis = Basis(Vector3.UP, actor._yaw) * Basis(Vector3.RIGHT, -1.1)
	actor.global_position = Vector3(actor.global_position.x, -3.5, actor.global_position.z)
	actor.velocity = Vector3(0.0, -6.0, 0.0)
	main.get_node("MatchController").finish_match()
	var finish_position: Vector3 = actor.global_position
	var finish_up: Vector3 = actor.global_basis.y.normalized()
	actor.request_lunge()
	actor.request_jump()
	if actor.can_act() or actor.can_interact():
		failures.append("Airborne FALLEN actor remained actionable after match finish.")
	for _frame in range(30):
		await physics_frame
	if actor.global_position.distance_to(finish_position) > 0.05:
		failures.append("Airborne FALLEN actor continued falling or was repositioned after match finish.")
	if actor.action_state != CharacterActorScript.ActionState.FALLEN or actor.global_basis.y.normalized().dot(finish_up) < 0.99:
		failures.append("Match finish forced an airborne fallen actor upright or changed its pose.")
	if actor.velocity.length() > 0.01:
		failures.append("Airborne FALLEN actor retained motion after match finish.")
	for limb in actor.get_node("PhysicalRig").get_children():
		if limb is RigidBody3D and not limb.freeze:
			failures.append("Finished airborne FALLEN actor left a ragdoll limb unfrozen.")
			break
	main.free()
	await process_frame

	main = MainScene.instantiate()
	root.add_child(main)
	await _settle_main(main)
	actor = main.get_node("Player")
	main.get_node("BotBrain").set_physics_process(false)
	var rig = actor.get_node("PhysicalRig")
	actor.action_state = CharacterActorScript.ActionState.DIVING
	actor.velocity = Vector3(8.0, 2.0, -3.0)
	actor._lunge_time_remaining = 0.2
	actor.global_position = Vector3(actor.global_position.x, -5.0, actor.global_position.z)
	main._recover_out_of_bounds()
	var spawn_position: Vector3 = main.spawn_positions[actor]
	if actor.global_position.distance_to(spawn_position) > 0.01 or actor.velocity.length() > 0.001 or actor.is_lunging():
		failures.append("Out-of-bounds reset did not restore spawn position and clear dive momentum.")
	if actor.action_state != CharacterActorScript.ActionState.STANDING or actor.global_basis.y.dot(Vector3.UP) < 0.99:
		failures.append("Out-of-bounds reset did not restore an upright STANDING torso.")
	var limbs := rig.get_children().filter(func(child: Node) -> bool: return child is RigidBody3D)
	var joints := rig.get_children().filter(func(child: Node) -> bool: return child is PinJoint3D)
	if limbs.size() != 5 or joints.size() != 5:
		failures.append("Out-of-bounds reset damaged the four-limb/upper-body/five-joint rig structure.")
	for joint in joints:
		if joint.get_node_or_null(joint.node_a) == null or joint.get_node_or_null(joint.node_b) == null:
			failures.append("Out-of-bounds reset left %s without connected rig endpoints." % joint.name)
			break
	main.free()
	await process_frame

func _settle_main(main: Node) -> void:
	await process_frame
	for _frame in range(60):
		await physics_frame

func _send_mouse_motion(relative: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.relative = relative
	event.velocity = relative * 60.0
	event.position = get_root().get_viewport().get_visible_rect().size * 0.5
	event.global_position = event.position
	get_root().push_input(event, true)
