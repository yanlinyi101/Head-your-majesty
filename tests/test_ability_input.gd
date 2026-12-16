extends SceneTree

const TeamScene := preload("res://scenes/TeamMain.tscn")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	root.size = Vector2i(1280, 720)
	root.gui_disable_input = false
	var game := TeamScene.instantiate()
	root.add_child(game)
	await process_frame
	for brain in get_nodes_in_group("bot_brains"):
		brain.set_physics_process(false)
	var player := game.player as CharacterActor
	player.get_node("Loadout").set_part("head", "")
	if player.add_rune_energy(100.0) or not is_zero_approx(player.abilities.get_energy()):
		_fail("Headless CharacterAbilities accepted rune energy")
		return
	player.get_node("Loadout").set_part("head", "cat")
	if not player.add_rune_energy(10.0) or not is_equal_approx(player.abilities.get_energy(), 10.0):
		_fail("Ordinary animal head did not accept rune energy")
		return
	player.abilities.state.energy = 0.0
	for _frame in 20:
		await physics_frame
	# A stored result survives changing all parts; real Q releases that result.
	for slot in CharacterLoadout.SLOTS:
		player.get_node("Loadout").set_part(slot, "eagle")
	player.add_rune_energy(100.0)
	for slot in CharacterLoadout.SLOTS:
		player.get_node("Loadout").set_part(slot, "cat")
	_key(KEY_Q, true)
	_key(KEY_Q, false)
	if player.is_ultra_active() or player.abilities.state.stored_species != "eagle":
		_fail("Real Q bypassed the spinning wheel lock")
		return
	await create_timer(preload("res://scripts/ui/ultra_wheel.gd").SPIN + 0.1).timeout
	_key(KEY_Q, true)
	await process_frame
	_key(KEY_Q, false)
	if player.abilities.state.active_species != "eagle":
		_fail("Real Q did not release the stored eagle Ultra after swapping parts")
		return
	game.king_head.reset_to_drop()
	game.king_head.global_position = Vector3(20, 5, 20)
	game.king_head.mark_landed()
	_key(KEY_F, true)
	await process_frame
	_key(KEY_F, false)
	if not player.abilities.state.eagle_grab_chance_used or player.abilities.head_abilities.feedback == "":
		_fail("Real F miss did not consume opportunity and display feedback")
		return
	player.abilities.state.end_active_effect()
	game._wear_head(player)
	player.abilities.state.stored_species = "eagle"
	_key(KEY_Q, true)
	await process_frame
	_key(KEY_Q, false)
	if player.is_ultra_active() or player.abilities.state.stored_species != "eagle":
		_fail("Real Q released a locked Ultra while crowned")
		return
	game.free()
	await create_timer(0.25).timeout
	print("ABILITY INPUT TESTS PASSED")
	quit(0)

func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	root.push_input(event, true)

func _fail(message: String) -> void:
	push_error(message)
	quit(1)
