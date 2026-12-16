extends SceneTree

const OUT_DIR := "res://artifacts/five-animal-roster"

func _initialize() -> void:
	call_deferred("_capture")

func _capture() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("A rendered viewport is required")
		quit(1)
		return
	root.size = Vector2i(1280, 720)
	var game := preload("res://scenes/TeamMain.tscn").instantiate()
	root.add_child(game)
	await process_frame
	for brain in get_nodes_in_group("bot_brains"):
		brain.set_physics_process(false)
	game.get_node("PlayerController").set_physics_process(false)
	var player: CharacterActor = game.player
	var enemies: Array[CharacterActor] = []
	for actor: CharacterActor in game.actors:
		if actor.team_id != player.team_id:
			enemies.append(actor)
	var start := Vector3(-7, 2.5, 4)
	player.reset_from_out_of_bounds(start)
	enemies[0].reset_from_out_of_bounds(start + Vector3.LEFT * 1.65)
	enemies[1].reset_from_out_of_bounds(start + Vector3.RIGHT * 1.65)
	for entry in [[player, "crab"], [enemies[0], "cat"], [enemies[1], "eagle"]]:
		var parts: CharacterLoadout = entry[0].get_node("Loadout")
		parts.set_part("head", entry[1])
		parts.equip_limb_pair("fore", entry[1])
		parts.equip_limb_pair("hind", entry[1])
		entry[0].set_facing_yaw(0.0)
	for frame in 32:
		await physics_frame
	var camera := Camera3D.new()
	game.add_child(camera)
	camera.global_position = start + Vector3(0.3, 1.2, -8.5)
	camera.look_at(player.global_position + Vector3.UP * 0.65)
	camera.fov = 38.0
	camera.make_current()
	game.get_node("HUD").hide()
	game.get_node("PartPicks").panel.hide()
	game.get_node("MatchPresentation").hide()
	var initial_y := enemies[0].global_position.y
	player.abilities.state.stored_species = "crab"
	player.request_ultra()
	for frame in 18:
		await physics_frame
	if not enemies[0].has_meta("held_by_crab") or not enemies[1].has_meta("held_by_crab") or enemies[0].global_position.y < initial_y + 0.5:
		push_error("The actors were not visibly lifted")
		quit(1)
		return
	paused = true
	await _save("crab-q-two-enemies-held.png")
	paused = false
	for frame in 22:
		await physics_frame
	var panel := game.get_node("AssemblyPanel")
	var event := InputEventKey.new()
	event.physical_keycode = KEY_F6
	event.keycode = KEY_F6
	event.pressed = true
	root.push_input(event, true)
	await process_frame
	if not panel.visible or not paused:
		push_error("F6 did not open the live panel")
		quit(1)
		return
	for entry in [["HeadOption", "frog"], ["ForeOption", "ram"], ["HindOption", "crab"]]:
		var option := panel.find_child(entry[0], true, false) as OptionButton
		var index := 1 + CharacterLoadout.SPECIES.find(entry[1])
		option.select(index)
		option.item_selected.emit(index)
	var result: CharacterLoadout = player.get_node("Loadout")
	if result.get_part("head") != "frog" or result.get_part("fore_right") != "ram" or result.get_part("hind_left") != "crab":
		push_error("Selecting the three menu options did not equip their parts")
		quit(1)
		return
	await _save("assembly-frog-head-ram-fore-crab-hind.png")
	paused = false
	game.free()
	print("PASS graphical roster actions and live F6")
	quit(0)

func _save(filename: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var path := ProjectSettings.globalize_path(OUT_DIR.path_join(filename))
	if root.get_texture().get_image().save_png(path) != OK:
		push_error("Failed to write " + filename)
		quit(1)
