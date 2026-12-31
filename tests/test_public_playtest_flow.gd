extends SceneTree

const Flow := preload("res://scripts/game/playtest_flow.gd")
var failures: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	root.gui_disable_input = false
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	await process_frame
	_check(current_scene.scene_file_path == Flow.MENU, "default boot opens the menu")
	await _capture("menu")
	var menu := current_scene
	var build: String = root.get_node("OnlineSession").build
	_check(menu._home.find_children("*", "Label", true, false).any(func(label): return label.text.contains(build)),
		"Players can compare the full multiplayer build before joining a room")
	_button(menu, "按键设置").pressed.emit()
	_check(paused and menu._settings.is_open(), "settings opens before a game")
	_pad(2, JOY_BUTTON_B)
	_check(not paused and not menu._settings.is_open(), "controller closes settings")
	var tour := _button(menu, "四场巡回")
	_check(tour != null and _button(menu, "快速抢头") != null, "menu offers quick crown and the four-stage tour")
	if tour == null:
		_finish()
		return
	tour.grab_focus()
	_pad(3, JOY_BUTTON_A)
	_check(menu._lobby.visible, "controller opens the lobby")
	_check(menu.get_node("ButtonClick").playing, "Controller press gives menu audio feedback")
	_check(menu._seat_labels[1].text.contains("青绿") and menu._seat_labels[2].text.contains("珊瑚"), "solo lobby mirrors the in-match opponent and ally tags")
	_pad(3, JOY_BUTTON_START)
	_pad(3, JOY_BUTTON_START)
	_check(menu.get_node("SeatJoin").playing, "Joining a local seat gives an audible confirmation")
	_check(menu._devices == [3] and menu._seat_labels[1].text.contains("手柄") and menu._seat_labels[1].text.contains("珊瑚"), "lobby assigns the first guest to coral only once")
	await _capture("lobby")
	_key(KEY_ENTER)
	await process_frame
	var form: Node = menu._id_form
	_check(form != null and form.fields.size() == 2 and form.fields[0].text == "玩家1" and form.fields[1].text == "玩家2",
		"Every human seat needs a prefilled and editable ID before a match")
	form.fields[0].text = "　 "
	form._submit()
	_check(current_scene == menu and form._confirm.disabled, "An empty or whitespace ID cannot start the game")
	form.fields[0].text = "  陛下  "
	form.fields[1].text = "小青蛙"
	await _capture("player-ids")
	form._confirm.pressed.emit()
	if not await _at(Flow.SCENES.photo):
		_finish()
		return
	for mode in Flow.STAGES:
		var game := current_scene
		_check(game.match_controller.match_mode == mode, "stage order: " + mode)
		_check(game.local_players.player_ids == {-1: "陛下", 3: "小青蛙"}, "Preserve IDs for the entire tour")
		_check(game.local_players.members.size() == 2 and game.local_players.members[1].actor.name == &"ally_1", "seat and team survive: " + mode)
		if mode == "photo":
			_key(KEY_F4)
			await process_frame
			_check(current_scene == game, "public route blocks developer mode switching")
			_key(KEY_ESCAPE)
			_check(paused and game.get_node("PauseMenu").visible, "escape pauses the game")
			_button(game.get_node("PauseMenu"), "按键设置").pressed.emit()
			_key(KEY_ESCAPE)
			_check(paused, "closing settings returns to pause")
			_key(KEY_ESCAPE)
			_check(not paused, "escape resumes from pause")
		if mode in ["photo", "delivery"]:
			game.match_controller.award_objective_points("teal", 1)
		if mode == "bowling":
			game.match_controller.award_bowling_pin("teal")
		if mode == "crown":
			_check(game.preliminary_winners == {"photo": "teal", "delivery": "teal", "bowling": "coral"}, "final inherits the winners of all three preliminaries")
		game.match_controller.finish_match("time")
		if mode != "crown":
			_finish_victory_show(game)
			var summary: String = game.hud.result_label.text
			var effect: String = {"photo": "队友", "delivery": "动物头", "bowling": "命中"}[mode]
			_check(summary.contains("30 秒") and summary.contains(effect), "Explain the final charge and effect for " + mode)
		_check(root.gui_get_focus_owner() is Button and root.gui_get_focus_owner().text != "返回主菜单", "result focuses the next action")
		if mode == "crown":
			await _capture("result")
			for replay in 2:
				_check(root.gui_get_focus_owner().text == "决赛再战", "rematch is the default final action")
				_pad(3, JOY_BUTTON_A)
				if not await _at(Flow.SCENES.crown):
					_finish()
					return
				game = current_scene
				_check(game.preliminary_winners == {"photo": "teal", "delivery": "teal", "bowling": "coral"}, "final rematch retains all preliminary winners")
				_check(game.victory_rewards.remaining(game.player, "bowling") > 29.0, "new final restarts skill charge")
				_check(game.local_players.members.size() == 2 and game.local_players.members[1].device_id == 3, "tour replay retains guests")
				game.match_controller.finish_match("time")
			await process_frame
			_key(KEY_RIGHT)
			_check(root.gui_get_focus_owner().text == "再玩一轮", "another tour is a separate action")
		_pad(3, JOY_BUTTON_A)
		if not await _at(Flow.SCENES[Flow.next_stage(mode)]):
			_finish()
			return
	_check(current_scene.preliminary_winners.is_empty(), "new tour starts with a clean record")
	_check(current_scene.local_players.members[1].device_id == 3, "another tour retains guests")
	current_scene.match_controller.finish_match("time")
	_check(not current_scene.hud.result_label.text.contains("30 秒"), "A tied stage must not promise a skill")
	await process_frame
	_key(KEY_RIGHT)
	_check(root.gui_get_focus_owner().text == "返回主菜单", "right selects return at results")
	_pad(3, JOY_BUTTON_A)
	if not await _at(Flow.MENU):
		_finish()
		return
	await _quick_matches()
	if current_scene != null and current_scene.scene_file_path == Flow.MENU:
		await _team_sizes()
	if current_scene != null and current_scene.scene_file_path == Flow.MENU:
		await _late_join()
	if current_scene == null or current_scene.scene_file_path != Flow.MENU:
		_finish()
		return
	_button(current_scene, "练习场").pressed.emit()
	if await _at(Flow.PRACTICE):
		_key(KEY_ESCAPE)
		_button(current_scene.get_node("PauseMenu"), "返回主菜单").pressed.emit()
		await _at(Flow.MENU)
	_check(not paused and not has_meta(Flow.ACTIVE) and not has_meta(Flow.HANDOFF), "return clears public tour state")
	_finish()

func _quick_matches() -> void:
	_check(not has_meta(Flow.ACTIVE) and not has_meta(Flow.HANDOFF), "return discards tour and seats")
	_key(KEY_ENTER)
	_check(current_scene._lobby.visible and current_scene._devices.is_empty(), "Enter opens a fresh quick lobby")
	for device in [2, 5, 7]:
		_pad(device, JOY_BUTTON_START)
	await _capture("quick-lobby")
	_pad(2, JOY_BUTTON_A)
	_check(current_scene._id_form.fields.size() == 4, "Four-player ID confirmation")
	_pad(2, JOY_BUTTON_B)
	await process_frame
	_check(current_scene._lobby.is_visible_in_tree() and not has_meta(Flow.HANDOFF), "Cancel cannot skip confirmation")
	_pad(2, JOY_BUTTON_A)
	_pad(2, JOY_BUTTON_A)
	for replay in 3:
		if not await _at(Flow.SCENES.crown):
			return
		var game := current_scene
		var rules: MatchController = game.match_controller
		_check(game.preliminary_winners.is_empty() and game.victory_rewards == null, "quick game has no rewards")
		_check(rules.team_scores == {"coral": 0, "teal": 0} and rules.match_time_remaining > 179.0, "scores and clock reset")
		_check(game.player.abilities.state.energy == 0.0 and game.player.abilities.state.stored_species == "", "energy and stored skill reset")
		_check(game.player.get_node("Loadout").get_part("fore_left") == "", "parts reset")
		var seats: Array = game.local_players.members
		_check(game.local_players.player_ids == {-1: "玩家1", 2: "玩家2", 5: "玩家3", 7: "玩家4"}, "Confirmed default IDs follow rematches")
		_check(seats.size() == 4, "quick match seats all four players")
		for i in seats.size():
			_check(seats[i].device_id == [-1, 2, 5, 7][i] and seats[i].actor.participant_id == ["player", "ally_1", "bot_1", "bot_2"][i], "same seats and teams across rematches")
		_key(KEY_F5)
		await process_frame
		_check(current_scene == game and not game._reset_requested, "public games block debug reset")
		if replay == 2:
			_pad(5, JOY_BUTTON_START)
			_check(paused, "retained guest can pause")
			_button(game.get_node("PauseMenu"), "返回主菜单").pressed.emit()
			await _at(Flow.MENU)
			_check(not paused and not has_meta(Flow.ACTIVE) and not has_meta(Flow.HANDOFF), "pause menu clears quick match")
			return
		game.player.get_node("Loadout").equip_limb_pair("fore", "cat")
		game.player.abilities.state.energy = 42.0
		game.player.abilities.state.stored_species = "cat"
		rules.set_carrier("player")
		rules.advance_match_time(12.0)
		rules.finish_match("time")
		_finish_victory_show(game)
		_check(root.gui_get_focus_owner().text == "决赛再战" and _button(game, "再玩一轮") == null, "quick results only offer replay or home")
		if replay == 0:
			await _capture("quick-result")
			_key(KEY_ENTER)
		else:
			_pad(7, JOY_BUTTON_A)

func _finish_victory_show(game: Node) -> void:
	var show: Node = game.match_presentation.get_node_or_null("PresentationRoot/VictoryShow")
	_check(show != null, "Split screen should share a victory show for " + game.match_controller.match_mode)
	if show != null:
		_pad(game.local_players.members[1].device_id, JOY_BUTTON_A)
		_check(not game._reset_requested and not game.match_presentation.rematch_available, "A guest cannot advance through the victory show")
		show._process(show.DURATION)

func _team_sizes() -> void:
	for size in [1, 3]:
		var menu := current_scene
		_button(menu, "快速抢头" if size == 1 else "四场巡回").pressed.emit()
		var choice := _button(menu._lobby, "%dv%d" % [size, size])
		if choice == null:
			_check(false, "missing team size option for %d per side" % size)
			return
		_check(_button(menu._lobby, "2v2").button_pressed, "new lobby defaults to 2v2")
		choice.grab_focus()
		_pad(3, JOY_BUTTON_A)
		_check(choice.button_pressed, "controller selects the team size")
		_pad(3, JOY_BUTTON_START)
		_pad(5, JOY_BUTTON_START)
		if size == 1:
			_check(menu._devices == [3] and menu._seat_labels[1].text.contains("青绿"), "duel seats one opposing guest")
		else:
			_check(_button(menu._lobby, "1v1").disabled, "cannot drop a joined guest by shrinking")
		var visible_seats: Array = menu._seat_labels.filter(func(label): return label.visible)
		_check(visible_seats.size() == size * 2, "preview matches team size")
		await _capture("lobby-%dv%d" % [size, size])
		menu._launch.pressed.emit()
		menu._id_form._confirm.pressed.emit()
		for mode in (["crown"] if size == 1 else Flow.STAGES):
			if not await _at(Flow.SCENES[mode]):
				return
			var game := current_scene
			_check(game.actors.size() == size * 2 and get_nodes_in_group("bot_brains").size() == size * 2 - 1, "actors and controllers: " + mode)
			_check(game.match_controller.participant_teams.values().count("coral") == size and game.match_controller.participant_teams.values().count("teal") == size, "balanced teams: " + mode)
			if size == 1:
				_check(game.local_players.members[1].actor == game.bot and not game.local_players.join_device(5), "duel guest controls the only opponent")
			else:
				_check(game.actors.filter(func(actor): return actor.is_bot).size() == 3, "computers fill the three free seats")
			game.match_controller.finish_match("time")
			root.gui_get_focus_owner().pressed.emit()
		if not await _at(Flow.SCENES.crown):
			return
		_check(current_scene.actors.size() == size * 2, "rematch preserves team size")
		_key(KEY_ESCAPE)
		_button(current_scene.get_node("PauseMenu"), "返回主菜单").pressed.emit()
		if not await _at(Flow.MENU):
			return

func _late_join() -> void:
	var menu := current_scene
	_button(menu, "快速抢头").pressed.emit()
	menu._launch.pressed.emit()
	await process_frame
	_check(root.gui_get_focus_owner() == menu._id_form.fields[0], "Ready to edit the default ID")
	_key(KEY_ENTER)
	if not await _at(Flow.SCENES.crown):
		return
	var game := current_scene
	var players: LocalPlayers = game.local_players
	_check(players.player_ids == {-1: "玩家1"}, "Enter explicitly confirms the prefilled ID")
	_pad(4, JOY_BUTTON_START)
	await process_frame
	_check(paused and players.members.size() == 1 and players._join_form != null, "Late join must wait for an ID")
	_key(KEY_ESCAPE)
	await process_frame
	_check(not paused and players.members.size() == 1, "Cancelling resumes without a new player")
	_pad(4, JOY_BUTTON_START)
	await process_frame
	players._join_form.fields[0].text = "小螃蟹"
	_pad(4, JOY_BUTTON_A)
	await process_frame
	_check(not paused and players.player_ids.get(4) == "小螃蟹", "Guest ID is tied to the joining controller")
	game.match_controller._award_points("ally_1", 12)
	game.match_controller.finish_match("time")
	var show: Node = game.match_presentation.get_node("PresentationRoot/VictoryShow")
	_check(show.player_id == "小螃蟹", "The winning guest's confirmed ID is the headline")
	_finish_victory_show(game)
	_button(game.hud.result_shade, "返回主菜单").pressed.emit()
	await _at(Flow.MENU)

func _button(node: Node, title: String) -> Button:
	for child in node.find_children("*", "Button", true, false):
		if child.text == title:
			return child
	return null

func _at(path: String) -> bool:
	for frame in 45:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == path:
			await process_frame
			return true
	_check(false, "expected %s, got %s" % [path, current_scene.scene_file_path if current_scene else "<none>"])
	return false

func _pad(device: int, code: JoyButton) -> void:
	for down in [true, false]:
		var event := InputEventJoypadButton.new()
		event.device = device
		event.button_index = code
		event.pressed = down
		root.push_input(event, true)

func _key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		root.push_input(event, true)

func _capture(stem: String) -> void:
	if "--capture" not in OS.get_cmdline_user_args():
		return
	if stem.ends_with("result"):
		await create_timer(1.6).timeout
	await RenderingServer.frame_post_draw
	var path := ProjectSettings.globalize_path("res://artifacts/p0-2026-12-13")
	DirAccess.make_dir_recursive_absolute(path)
	_check(root.get_texture().get_image().save_png(path.path_join(stem + ".png")) == OK, "save " + stem)

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)

func _finish() -> void:
	if current_scene != null:
		current_scene.queue_free()
	await preload("res://tests/audio_teardown.gd").drain(self)
	for failure in failures:
		push_error(failure)
	if failures.is_empty():
		print("PUBLIC PLAYTEST FLOW PASSED")
	quit(0 if failures.is_empty() else 1)
