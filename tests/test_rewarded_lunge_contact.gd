extends SceneTree

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	set_meta("royal_stage_handoff", {"winners": {"bowling": "coral"}, "seats": []})
	change_scene_to_file("res://scenes/TeamMain.tscn")
	await scene_changed
	var game := current_scene
	var player: CharacterActor = game.player
	var opponent: CharacterActor = game.bot
	var rules: MatchController = game.match_controller
	for brain in get_nodes_in_group("bot_brains"):
		brain.set_physics_process(false)
	rules.set_process(false)
	rules.advance_match_time(30.1)
	var origin := Vector3(0.0, 1.27, 30.0)
	game.get_node("PlayerController")._yaw = 0.0
	player.reset_from_out_of_bounds(origin)
	player.set_facing_yaw(0.0)
	opponent.reset_from_out_of_bounds(origin + Vector3.RIGHT * 6.0)
	await _frames(18)
	_press(KEY_4)
	_press(KEY_C)
	await _frames(10)
	if not player.is_lunging():
		return _fail("C did not start an ordinary lunge from the keyboard.")
	await _frames(180)
	if not game.victory_rewards.status_for(player, "keyboard").contains("下次飞扑"):
		return _fail("Missing a target spent the prepared bowling reward.")
	player.reset_from_out_of_bounds(origin)
	player.set_facing_yaw(0.0)
	opponent.reset_from_out_of_bounds(origin + Vector3.FORWARD * 2.0)
	game._wear_head(opponent)
	await _frames(18)
	_press(KEY_C)
	var observed_roll := false
	var cues: Array[StringName] = []
	game.get_node("MatchAudio").cue_played.connect(func(cue): cues.append(cue))
	var roll_ticks := 0
	for tick in 130:
		await physics_frame
		if opponent.is_bowling_roll_active():
			roll_ticks += 1
			if not opponent.is_carrier:
				return _fail("The rolling pin lost its crown before the roll ended.")
			if roll_ticks == 15 and OS.get_cmdline_user_args().has("--capture"):
				await RenderingServer.frame_post_draw
				var path := ProjectSettings.globalize_path("res://artifacts/preliminaries-2026-12-08/rewarded-lunge.png")
				if root.get_texture().get_image().save_png(path) != OK:
					return _fail("Could not save the rendered reward contact.")
			observed_roll = true
		elif observed_roll:
			break
	if not observed_roll or opponent.is_carrier or game.king_head.state == HeadSystem.State.WORN:
		return _fail("Armed keyboard lunge did not roll the opponent and dislodge the crown at the end.")
	if cues.count(&"heavy_hit") != 1 or cues.has(&"miss"):
		return _fail("The rolling strike should sound like one heavy hit and never a miss.")
	if game.victory_rewards.remaining(player, "bowling") < 29.0:
		return _fail("The successful contact did not start a new personal charge.")
	print("REWARDED LUNGE CONTACT PASSED: keyboard 4/C, retained miss, crown worn in motion, crown loose at roll end")
	game.queue_free()
	await preload("res://tests/audio_teardown.gd").drain(self)
	quit(0)

func _press(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = true
	root.push_input(event, true)
	event.pressed = false
	root.push_input(event, true)

func _frames(count: int) -> void:
	for tick in count:
		await physics_frame

func _fail(message: String) -> void:
	push_error(message)
	quit(1)
