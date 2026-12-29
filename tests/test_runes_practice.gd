extends SceneTree

const TeamScene: PackedScene = preload("res://scenes/TeamMain.tscn")
const PracticeScene: PackedScene = preload("res://scenes/AbilityPlaytest.tscn")
const RuneScript = preload("res://scripts/game/energy_rune.gd")

var failures: Array[String] = []

func _initialize() -> void:
	await _test_rune_collection_rejections_and_energy(failures)
	await _test_spawner_cap_and_match_finish(failures)
	await _test_practice_and_f7_f5_switches(failures)
	await preload("res://tests/audio_teardown.gd").drain(self)
	if failures.is_empty():
		print("RUNES AND PRACTICE TESTS PASSED")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)

func _test_rune_collection_rejections_and_energy(errors: Array[String]) -> void:
	var main: Node3D = await _new_scene(TeamScene)
	for brain in get_nodes_in_group("bot_brains"):
		brain.set_physics_process(false)
	var player = main.get_node("Player")
	player.get_node("Loadout").set_part("head", "cat")
	player.set_physics_process(false)
	var spawner = main.get_node("RuneSpawner")
	var cues: Array[StringName] = []
	main.get_node("MatchAudio").cue_played.connect(func(cue): cues.append(cue))
	var runes: Array = spawner.get_active_runes()
	if runes.size() != 1:
		errors.append("Team mode should spawn one initial energy rune.")
		main.free()
		await process_frame
		return
	var rune = runes[0]
	player.global_position = rune.global_position + Vector3.UP * 0.7
	for _frame in range(4):
		await physics_frame
	if not is_equal_approx(player.get_ultra_energy(), 30.0) or is_instance_valid(rune):
		errors.append("A collected rune should add 30 energy through the actor API and be consumed.")
	if cues.count(&"rune") != 1:
		errors.append("One successful rune pickup should chime once.")
	var crowned_rune = RuneScript.new()
	crowned_rune.energy_amount = 30.0
	main.add_child(crowned_rune)
	crowned_rune.global_position = player.global_position
	player.set_carrier_enabled(true)
	await physics_frame
	await physics_frame
	if not is_instance_valid(crowned_rune) or not is_equal_approx(player.get_ultra_energy(), 30.0):
		errors.append("A rune rejected while crowned should remain and grant no energy.")
	player.get_node("Loadout").set_part("head", "")
	player.set_carrier_enabled(false)
	await physics_frame
	await physics_frame
	if not is_instance_valid(crowned_rune) or not is_equal_approx(player.get_ultra_energy(), 30.0):
		errors.append("A headless actor should leave the rune on the field.")
	player.get_node("Loadout").set_part("head", "eagle")
	await physics_frame
	await physics_frame
	if is_instance_valid(crowned_rune) or not is_equal_approx(player.get_ultra_energy(), 60.0):
		errors.append("A remaining rune should collect after the actor becomes eligible.")
	player.add_rune_energy(40.0)
	if not player.has_stored_ultra():
		errors.append("Rune test setup failed to store a full Ultra charge.")
	var stored_rune = RuneScript.new()
	stored_rune.energy_amount = 30.0
	main.add_child(stored_rune)
	stored_rune.global_position = player.global_position
	await physics_frame
	await physics_frame
	if not is_instance_valid(stored_rune) or not is_equal_approx(player.get_ultra_energy(), 100.0):
		errors.append("A rune rejected while Ultra is stored should remain and not change energy.")
	main.free()
	await process_frame

func _test_spawner_cap_and_match_finish(errors: Array[String]) -> void:
	var main: Node3D = await _new_scene(TeamScene)
	var spawner = main.get_node("RuneSpawner")
	for _step in range(3):
		spawner._process(8.0)
	if spawner.get_active_runes().size() != 3:
		errors.append("Rune spawner should cap concurrent runes at three after scheduled intervals.")
	main.get_node("MatchController").finish_match()
	await process_frame
	if spawner.is_spawning() or not spawner.get_active_runes().is_empty():
		errors.append("Rune spawning and active runes should stop when a team match finishes.")
	main.free()
	await process_frame

func _test_practice_and_f7_f5_switches(errors: Array[String]) -> void:
	var main: Node3D = await _new_scene(TeamScene)
	_send_key(KEY_F6, true)
	await process_frame
	_send_key(KEY_F6, false)
	if not paused or not main.get_node("AssemblyPanel").visible:
		errors.append("F6 should pause and open assembly before the practice mode switch.")
	_send_key(KEY_F7, true)
	await process_frame
	_send_key(KEY_F7, false)
	var practice := await _await_scene(true)
	if practice == null:
		errors.append("F7 from TeamMain should open the AbilityPlaytest scene.")
		return
	if paused:
		errors.append("Switching to practice from paused assembly should leave the tree unpaused.")
	if practice.actors.size() != 1 or practice.get_node("MatchController").is_processing() or practice.get_node("MatchController")._finished:
		errors.append("Practice should have one human, no running match timer, and no finished-match state.")
	if practice.get_node("HUD/%TimerLabel").text != "练习场" or practice.get_node("HUD").ability_card == null:
		errors.append("Practice HUD should show its mode and the compact ability display.")
	var player = practice.get_node("Player")
	var cues: Array[StringName] = []
	practice.get_node("MatchAudio").cue_played.connect(func(cue): cues.append(cue))
	player.abilities.state.stored_species = "cat"
	if not player.request_ultra() or player.request_ultra() or cues.count(&"ultra") != 1:
		errors.append("Practice should sound exactly one accepted Ultra release.")
	player.abilities.state.end_active_effect()
	player.add_rune_energy(30.0)
	var old_practice_id := practice.get_instance_id()
	_send_key(KEY_F5, true)
	await process_frame
	_send_key(KEY_F5, false)
	var reset_practice := await _await_scene(true, old_practice_id)
	if reset_practice == null or not is_zero_approx(reset_practice.get_node("Player").get_ultra_energy()):
		errors.append("F5 should reset the practice scene and its Ultra energy.")
		return
	_send_key(KEY_F7, true)
	await process_frame
	_send_key(KEY_F7, false)
	var team := await _await_scene(false)
	if team == null or team.actors.size() != 4 or team.get("practice_mode"):
		errors.append("F7 from practice should return to the 2v2 team match.")
	if team != null:
		team.free()
		await process_frame

func _new_scene(scene: PackedScene) -> Node3D:
	var main: Node3D = scene.instantiate()
	root.add_child(main)
	current_scene = main
	await process_frame
	await physics_frame
	return main

func _await_scene(practice: bool, old_scene_id: int = 0) -> Node3D:
	for _frame in range(120):
		await process_frame
		if current_scene == null or current_scene.get_instance_id() == old_scene_id:
			continue
		if bool(current_scene.get("practice_mode")) == practice and current_scene.get_node_or_null("RuneSpawner") != null:
			return current_scene
	return null

func _send_key(keycode: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	event.pressed = pressed
	root.push_input(event, true)
