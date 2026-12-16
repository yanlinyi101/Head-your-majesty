extends SceneTree

const Tuning := preload("res://scripts/util/tuning.gd")
const ActorScript := preload("res://scripts/characters/character_actor.gd")
const LoadoutScript := preload("res://scripts/characters/character_loadout.gd")

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	_test_input_bindings()
	await _test_walk_and_knockback_charge()
	await _test_stationary_blocked_and_respawn_do_not_charge()
	await _test_crown_locks_stored_ultra()
	await _test_cat_speed_and_extra_jump()
	await _test_eagle_three_dimensional_flight()
	if failures.is_empty():
		print("PASS test_ultra_motion")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)

func _test_input_bindings() -> void:
	var ultra_event := InputEventKey.new()
	ultra_event.keycode = KEY_Q
	var talon_event := InputEventKey.new()
	talon_event.keycode = KEY_F
	var fore_skill_event := InputEventKey.new()
	fore_skill_event.physical_keycode = KEY_E
	var lunge_event := InputEventKey.new()
	lunge_event.keycode = KEY_C
	lunge_event.physical_keycode = KEY_C
	var control_event := InputEventKey.new()
	control_event.physical_keycode = KEY_CTRL
	var shift_event := InputEventKey.new()
	shift_event.physical_keycode = KEY_SHIFT
	if not InputMap.event_is_action(ultra_event, "ultra"):
		failures.append("Q is not bound to the Ultra action.")
	if not InputMap.event_is_action(talon_event, "talon_grab"):
		failures.append("F is not bound to the talon-grab action.")
	if not InputMap.event_is_action(fore_skill_event, "fore_skill"):
		failures.append("E is not bound to the forelimb skill action.")
	if not InputMap.event_is_action(lunge_event, "lunge"):
		failures.append("C is not bound to the lunge action.")
	if InputMap.event_is_action(control_event, "lunge") or InputMap.event_is_action(shift_event, "lunge"):
		failures.append("Ctrl or Shift remains bound to a dive action.")

func _make_main() -> Node3D:
	var main := Node3D.new()
	root.add_child(main)
	var floor_body := StaticBody3D.new()
	main.add_child(floor_body)
	floor_body.position.y = -0.5
	var floor_shape := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(30.0, 1.0, 30.0)
	floor_shape.shape = floor_box
	floor_body.add_child(floor_shape)
	var actor := CharacterBody3D.new()
	actor.name = "Player"
	actor.set_script(ActorScript)
	main.add_child(actor)
	var actor_shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.height = 1.1
	capsule.radius = 0.35
	actor_shape.shape = capsule
	actor.add_child(actor_shape)
	actor.position.y = 0.6
	var loadout := Node.new()
	loadout.name = "Loadout"
	loadout.set_script(LoadoutScript)
	actor.add_child(loadout)
	var attacker := CharacterBody3D.new()
	attacker.set_script(ActorScript)
	main.add_child(attacker)
	attacker.position = Vector3(-4.0, 0.6, 0.0)
	await process_frame
	for _frame in range(6):
		await physics_frame
	return main

func _test_walk_and_knockback_charge() -> void:
	var main := await _make_main()
	var actor = main.get_node("Player")
	actor.set_move_direction(Vector3.FORWARD)
	for _frame in range(30):
		await physics_frame
	if actor.get_ultra_energy() <= 0.0:
		failures.append("Actual player walking did not charge Ultra energy.")
	var partial_energy: float = actor.get_ultra_energy()
	actor.get_node("Loadout").set_part("head", "")
	var start: Vector3 = actor.global_position
	for _frame in 30:
		await physics_frame
	if actor.global_position.distance_to(start) < 1.0 or actor.get_ultra_energy() != partial_energy:
		failures.append("Headless walking should preserve partial Ultra energy.")
	actor.get_node("Loadout").set_part("head", "eagle")
	for _frame in 15:
		await physics_frame
	if actor.get_ultra_energy() <= partial_energy:
		failures.append("Equipping an eagle head should resume movement charge.")
	main.free()
	await process_frame
	main = await _make_main()
	actor = main.get_node("Player")
	actor.set_move_direction(Vector3.FORWARD)
	var attacker = main.get_child(2)
	actor.receive_lunge(attacker, 4.0)
	for _frame in range(20):
		await physics_frame
	if actor.get_ultra_energy() != 0.0:
		failures.append("Knockback displacement incorrectly charged Ultra energy.")
	main.free()
	await process_frame

func _test_stationary_blocked_and_respawn_do_not_charge() -> void:
	var main := await _make_main()
	var actor = main.get_node("Player")
	actor.request_jump()
	for _frame in range(40):
		await physics_frame
	if actor.get_ultra_energy() != 0.0:
		failures.append("Jumping in place charged Ultra energy.")
	var wall := StaticBody3D.new()
	main.add_child(wall)
	wall.position = Vector3(0.0, 1.5, -0.7)
	var wall_shape := CollisionShape3D.new()
	var wall_box := BoxShape3D.new()
	wall_box.size = Vector3(5.0, 3.0, 0.2)
	wall_shape.shape = wall_box
	wall.add_child(wall_shape)
	actor.global_position = Vector3(0.0, 0.6, -0.25)
	actor.velocity = Vector3.ZERO
	actor.set_move_direction(Vector3.ZERO)
	for _frame in range(3):
		await physics_frame
	actor.set_move_direction(Vector3.FORWARD)
	for _frame in range(30):
		await physics_frame
	actor.set_move_direction(Vector3.ZERO)
	if actor.get_ultra_energy() > 0.0001:
		failures.append("Movement blocked by a wall charged %.3f Ultra energy." % actor.get_ultra_energy())
	actor.reset_from_out_of_bounds(Vector3(0.0, 0.6, 0.0))
	for _frame in range(3):
		await physics_frame
	if actor.get_ultra_energy() != 0.0:
		failures.append("Out-of-bounds respawn displacement charged Ultra energy.")
	main.free()
	await process_frame

func _test_crown_locks_stored_ultra() -> void:
	var main := await _make_main()
	var actor = main.get_node("Player")
	actor.add_rune_energy(10.0)
	actor.set_carrier_enabled(true)
	if actor.add_rune_energy(90.0) or actor.get_ultra_energy() != 10.0 or actor.has_stored_ultra():
		failures.append("Crowning did not pause partial Ultra energy.")
	actor.set_carrier_enabled(false)
	actor.add_rune_energy(90.0)
	actor.set_carrier_enabled(true)
	if not actor.has_stored_ultra() or actor.request_ultra() or not actor.has_stored_ultra():
		failures.append("Crowning did not preserve and lock the stored Ultra.")
	actor.set_carrier_enabled(false)
	if not actor.request_ultra() or not actor.is_ultra_active():
		failures.append("Losing the crown did not unlock the stored Ultra for release.")
	main.free()
	await process_frame

func _test_cat_speed_and_extra_jump() -> void:
	var main := await _make_main()
	var actor = main.get_node("Player")
	actor.add_rune_energy(100.0)
	if not actor.has_stored_ultra() or not actor.request_ultra():
		failures.append("Full cat loadout did not activate Cat Ultra.")
	actor.set_move_direction(Vector3.FORWARD)
	for _frame in range(48):
		await physics_frame
	var normal_speed := Tuning.PLAYER_MOVE_SPEED
	if Vector2(actor.velocity.x, actor.velocity.z).length() < normal_speed * 1.4:
		failures.append("Cat Ultra speed was %.3fm/s while active=%s." % [Vector2(actor.velocity.x, actor.velocity.z).length(), actor.is_ultra_active()])
	actor.set_move_direction(Vector3.ZERO)
	actor.request_jump()
	await physics_frame
	for _frame in range(3):
		await physics_frame
	var first_jump_speed: float = actor.velocity.y
	actor.request_jump()
	await physics_frame
	if actor.velocity.y <= first_jump_speed:
		failures.append("Cat Ultra did not provide one extra airborne jump.")
	var second_jump_speed: float = actor.velocity.y
	actor.request_jump()
	await physics_frame
	if actor.velocity.y > second_jump_speed + 0.1:
		failures.append("Cat Ultra granted more than one extra jump in one airtime.")
	main.free()
	await process_frame

func _test_eagle_three_dimensional_flight() -> void:
	var main := await _make_main()
	var actor = main.get_node("Player")
	for slot in ["head", "fore_left", "fore_right", "hind_left", "hind_right"]:
		actor.get_node("Loadout").set_part(slot, "eagle")
	actor.add_rune_energy(100.0)
	for slot in ["head", "fore_left", "fore_right", "hind_left", "hind_right"]:
		actor.get_node("Loadout").set_part(slot, "cat")
	if not actor.has_stored_ultra() or not actor.request_ultra():
		failures.append("Stored Eagle Ultra did not activate after its eagle parts were removed.")
	var direction := Vector3(0.5, 0.65, -0.57).normalized()
	actor.set_flight_direction(direction)
	var start: Vector3 = actor.global_position
	for _frame in range(12):
		await physics_frame
	var travel: Vector3 = actor.global_position - start
	if travel.dot(direction) < 0.35 or travel.y < 0.15:
		failures.append("Eagle Ultra did not follow the supplied full 3D flight direction.")
	for _frame in range(500):
		if not actor.is_ultra_active():
			break
		await physics_frame
	if actor.is_ultra_active():
		failures.append("Ultra movement remained active after its eight-second duration expired.")
	main.free()
	await process_frame
