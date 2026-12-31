extends SceneTree

const Flow := preload("res://scripts/game/playtest_flow.gd")
var failures: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	for mode in Flow.STAGES:
		change_scene_to_file(Flow.SCENES[mode])
		await scene_changed
		await process_frame
		var game := current_scene
		var rules: MatchController = game.match_controller
		var guest: CharacterActor = game.get_node("bot_2")
		_check(game.local_players.join_device(8, guest), "The last opposing seat should become P2")
		var display_id: String = {"photo": "泡泡队长", "delivery": "玩家2", "bowling": "Majesty_08", "crown": "一二三四五六七八九十"}[mode]
		game.local_players.player_ids[8] = display_id
		var parts: CharacterLoadout = guest.get_node("Loadout")
		match mode:
			"photo":
				rules.award_objective_points("coral", 9, {"player": 9})
				rules.award_objective_points("teal", 10, {"bot_1": 5, "bot_2": 5})
				rules.record_contact("player", "bot_2", true)
				parts.set_part("head", "frog")
				parts.equip_limb_pair("fore", "eagle")
				parts.equip_limb_pair("hind", "ram")
			"delivery":
				rules.award_objective_points("teal", 4, {"bot_2": 3, "bot_1": 1})
				parts.equip_limb_pair("fore", "cat")
			"bowling":
				# A pin without a striker still yields a winner. P2 wins the seat tie.
				rules.award_bowling_pin("coral")
				parts.set_part("head", "crab")
			"crown":
				rules._award_points("bot_1", 12.25)
				rules._award_points("bot_2", 12.5)
				rules._award_points("player", 23)
				rules.record_contact("bot_1", "player", false)
				parts.set_part("head", "ram")
				parts.equip_limb_pair("fore", "frog")
				parts.equip_limb_pair("hind", "crab")
		var expected := parts.get_parts()
		rules.advance_match_time(5.0)
		if mode == "crown":
			parts.set_part("head", "cat")
			rules.advance_match_time(0.5)
			game._wear_head(guest)
		elif mode == "photo":
			parts.set_part("head", "")
		var hands := get_nodes_in_group("hand_grabbers").size()
		var result := rules.finish_match("time")
		var show: Node = game.match_presentation.get_node("PresentationRoot/VictoryShow")
		show.set_process(false)
		var avatar: CharacterActor = show.performer.avatar
		_check(show.seat_id == "P2" and avatar.participant_id == "bot_2" and avatar.team_id == result.winners[0],
			"Pick P2 on the winning side using exact score, contact count then seat in " + mode)
		_check(show.player_id == display_id and "".join(show._id_lines) == display_id, "Show the complete confirmed ID in " + mode)
		_check(show.character == CharacterLoadout.NAMES.get(expected.head, "木偶")
			and avatar.get_node("Loadout").get_parts() == expected, "Favorite head with final limbs in " + mode)
		_check(hands == get_nodes_in_group("hand_grabbers").size() and avatar.get_world_3d() != guest.get_world_3d(),
			"Stage must not join live physics or player controls")
		var rig: PhysicalRig = avatar.get_node("PhysicalRig")
		show._process(0.9)
		_check(rig.get_upper_body().position.y > 0.8 and rig.get_hand_position("left").y > 1, "Jump with arms up")
		await _capture(mode + "-jump")
		show._process(2.33)
		_check(rig.get_upper_body().basis.z.z < -0.9, "Turn around in midair")
		show._process(2.75)
		_check(rig.get_upper_body().basis.y.z < -0.6, "Bow to the audience")
		await _capture(mode + "-bow")
		show._process(0.62)
		await _capture(mode + "-pose")
		show._process(0.41)
		await process_frame
		_check(not is_instance_valid(show) and game.match_presentation.rematch_available,
			"Release the viewport and enable results after the show")
		current_scene.free()
	await preload("res://tests/audio_teardown.gd").drain(self)
	for message in failures:
		push_error(message)
	if failures.is_empty():
		print("VICTORY SHOW TESTS PASSED")
	quit(0 if failures.is_empty() else 1)

func _capture(label: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var output := ProjectSettings.globalize_path("res://artifacts/victory-show")
	DirAccess.make_dir_recursive_absolute(output)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(output + "/" + label + ".png") == OK, label)

func _check(passed: bool, message: String) -> void:
	if not passed:
		failures.append(message)
