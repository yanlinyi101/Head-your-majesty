extends SceneTree

# Run via tools/test_online.py. The two sides share no simulation or filesystem flags.
const Flow := preload("res://scripts/game/playtest_flow.gd")
var net: Node
var role: String
var count: int
var team_size: int
var failed := false
var impaired := false
var capture_dir: String

func _initialize() -> void:
	_run.call_deferred()

func _check(condition: bool, label: String) -> void:
	if not condition:
		push_error(role + ": " + label)
		failed = true
		quit(1)

func _until(condition: Callable, label: String) -> void:
	var deadline := Time.get_ticks_msec() + 20000
	while not condition.call() and not failed:
		if Time.get_ticks_msec() > deadline:
			_check(false, "timeout " + label + " / " + net.status)
			return
		await process_frame

func _click(label: String) -> void:
	for button: Button in current_scene.find_children("*", "Button", true, false):
		if button.text == label and button.is_visible_in_tree() and not button.disabled:
			button.pressed.emit()
			return
	_check(false, "missing button " + label)

func _run() -> void:
	role = OS.get_cmdline_user_args()[0]
	count = int(OS.get_cmdline_user_args()[1])
	team_size = 3 if count == 6 else 2
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--team-size="):
			team_size = int(arg.get_slice("=", 1))
		elif arg.begins_with("--capture-dir="):
			capture_dir = arg.trim_prefix("--capture-dir=")
	net = root.get_node("OnlineSession")
	impaired = OS.get_cmdline_user_args().has("impaired") and role.begins_with("player")
	if impaired:
		net.lan.packet.disconnect(net._packet)
		net.lan.packet.connect(_delayed_packet)
	root.gui_disable_input = false
	change_scene_to_file(Flow.MENU)
	await scene_changed
	_click("好友联机")
	await _capture("online")
	if role == "host":
		_click("局域网建房")
		net.confirm_id("　 ")
		net.start_round()
		_check(net.phase == net.Phase.ROOM and not net.ids_ready(), "cannot launch without an ID")
		_confirm_id()
		_check(net.team_size == 2, "default team size")
		if team_size != 2:
			_click("%dv%d" % [team_size, team_size])
		_check(net.team_size == team_size, "host could not select team size")
		print("ROOM READY")
		await _until(func(): return net.seats.size() == count and net.ids_ready(), "all seats and IDs")
		await _capture("room")
		if count >= 4:
			net.set_team_size(1)
			_check(net.team_size == team_size, "shrank past an occupied seat")
		if count == team_size * 2:
			print("FULL ROOM")
			await create_timer(2.5).timeout
		_click("开始比赛")
	else:
		if role == "old":
			net.build = "incompatible"
		current_scene._address.text = "127.0.0.1"
		_click("加入局域网房间")
		if role in ["old", "full", "late"]:
			await _until(func(): return net.phase == net.Phase.OFF, "rejection")
			_check(net.status.contains({"old":"版本", "full":"已满", "late":"已经开始"}[role]), net.status)
			_pass()
			return
		await _until(func(): return net.seat > 0, "assigned")
		_confirm_id()
		_check(net.team_size == team_size, "wrong room size on join")
		net.set_team_size(1 if team_size != 1 else 3)
		_check(net.team_size == team_size, "guest changed the room size")
		if role == "rotation":
			_check(net.seat == count - 1 and net.round_id == 2, "new player did not take the vacant seat")
			await _until(func(): return net.phase == net.Phase.OFF, "host departure")
			_pass()
			return
	var original_seat: int = net.seat
	var room: String = net.session_id
	for number in [1, 2]:
		await _until(func(): return net.phase == net.Phase.PLAYING and net.round_id == number, "start")
		var game: Node = net.game
		var players: Node = game.local_players
		var clock: MatchController = game.match_controller
		var events := []
		game.king_head.worn.connect(func(id): events.append("wear " + id))
		game.king_head.loosened.connect(func(id): events.append("drop " + id))
		game.king_head.reset_to_center.connect(func(): events.append("reset"))
		_check(room == net.session_id and original_seat == net.seat, "room or seat changed")
		_check(game.actors.size() == team_size * 2, "wrong roster size")
		for i in game.actors.size():
			_check(game.actors[i].team_id == ("coral" if i % 2 == 0 else "teal"), "wrong team")
			_check(game.actors[i].is_bot == (not net.seats.has(i)), "wrong BOT assignment")
		_check(players.members.size() == 1 and players._viewports.is_empty(), "split view")
		_check(root.get_camera_3d() == players._camera_for(game.actors[net.seat]), "wrong camera")
		_check(game.player == game.actors[net.seat] and not game.player.is_bot, "wrong actor")
		_check(clock.team_scores == {"coral":0, "teal":0} and clock.match_time_remaining > 175, "round reset")
		var picks := game.get_node("PartPicks")
		await _until(func(): return picks.panel._entries.size() == 1, "offer")
		var card: Dictionary = picks.panel._entries[0].cards[0]
		picks.panel.chosen.emit(game.player.participant_id, 0)
		picks.panel.chosen.emit(game.player.participant_id, 0)
		await _until(func(): return game.player.get_node("Loadout").get_part(card.limbs + "_left") == card.species, "equipment")
		if role == "host":
			if number == 1:
				print("PLAYING NOW")
				await _until(func(): return game.actors[1].desired_direction.length() > 0.5, "remote movement")
				_check(game.player.desired_direction == Vector3.ZERO, "moved the host")
				game.actors[1].abilities.state.add_energy(100, {"head":"cat"})
				_check(game.actors[1].has_meta(&"ultra_wheel_spinning") and not game.hud.has_node("Root/UltraWheel_bot_1"), "remote wheel on host")
			if number == 2 and count >= 4:
				await _until(func(): return net.seats.size() == count - 1, "dropout")
				var replacement: CharacterActor = game.actors[count - 1]
				_check(replacement.is_bot and players._brain_for(replacement).can_process(), "BOT takeover")
			await create_timer(1.6 if number == 1 else 0.6).timeout
			_check(picks.pending.is_empty(), "picks pending")
			var wearer: CharacterActor = game.actors[1]
			wearer.get_node("Loadout").set_part("head", "frog")
			clock.advance_match_time(5.0)
			wearer.get_node("Loadout").set_part("head", "")
			game.king_head.attach_to_carrier(wearer.participant_id, wearer)
			clock.advance_match_time(3.0)
			await create_timer(0.45).timeout
			game.king_head.detach_from_carrier(Vector3.ZERO)
			await create_timer(0.35).timeout
			game.king_head.reset_to_drop()
			game.king_head.attach_to_carrier(wearer.participant_id, wearer)
			clock.advance_match_time(95.0)
		else:
			if number == 2 and count >= 4 and net.seat == count - 1:
				net.leave()
				await scene_changed
				# Let the audio mixer release the two match tracks on early exit.
				await process_frame
				await create_timer(0.2).timeout
				_pass()
				return
			if net.seat == 1 and number == 1:
				Input.action_press("move_forward")
				await create_timer(0.38).timeout
				Input.action_release("move_forward")
				await _until(func(): return game.hud.has_node("Root/UltraWheel_bot_1"), "private wheel")
			await _until(func(): return not events.is_empty(), "wear")
			await _capture("match%d" % number)
		await _until(func(): return net.phase == net.Phase.RESULT, "finish")
		_check(events == ["wear bot_1", "drop bot_1", "reset", "wear bot_1"], "unexpected crown sequence " + str(events))
		_check(game._stage_result.winners == ["teal"] and clock.team_scores.teal == 90 and game.hud.result_shade.visible, "wrong result")
		var show: Node = game.match_presentation.get_node_or_null("PresentationRoot/VictoryShow")
		_check(show != null and show.seat_id == "P2" and show.player_id == "青蛙队长2" and show.character == "青蛙",
			"all peers must display the winner's confirmed ID and most worn animal")
		if impaired:
			_check(net._missed > 0, "no lost packets detected")
			print("IMPAIRED missing=", net._missed, " total=", net._snapshot)
		await process_frame
		if role == "host":
			var actions_ready := func() -> bool:
				var actions: Node = game.hud.result_shade.get_node_or_null("ResultActions")
				return actions != null and not actions.get_child(0).disabled
			await _until(actions_ready, "host result actions")
			await _capture("result%d" % number)
			_click("同房再战" if number == 1 else "返回房间")
	await _until(func(): return net.phase == net.Phase.ROOM and current_scene != null and current_scene.scene_file_path == Flow.MENU, "return to room")
	_check(current_scene._online.visible, "missing lobby")
	_check(net.team_size == team_size, "room size lost on return")
	if count == 2:
		var next_size := 1 if team_size == 3 else 3
		if role == "host":
			await create_timer(0.65).timeout
			_click("%dv%d" % [next_size, next_size])
		await _until(func(): return net.team_size == next_size, "synchronized team size")
	if role == "host":
		if count >= 4:
			print("VACANCY")
			await _until(func(): return net.seats.size() == count and net.ids_ready(), "player rotation")
		await create_timer(0.65).timeout
		_click("解散房间")
	else:
		await _until(func(): return net.phase == net.Phase.OFF, "host departure")
		if impaired:
			# Let the last delayed packets arrive after the results scene is gone.
			await create_timer(0.12).timeout
			_check(root.find_child("VictoryShow", true, false) == null, "late packet reopened the victory show")
		_check(net.status.contains("房主"), "no disconnect message")
	_check(net.team_size == 2, "leaving did not reset default size")
	_pass()

func _confirm_id() -> void:
	var form: Node = current_scene._id_form
	_check(form != null and form.fields[0].text == "玩家%d" % (net.seat + 1), "seat default")
	form.fields[0].text = " 青蛙队长%d " % (net.seat + 1)
	_click("确认 ID")

func _delayed_packet(peer: int, data: PackedByteArray) -> void:
	var message: Array = net.Wire.read_message(data)
	if message[0] == "state" and message[2] % 4 == 0:
		return
	await create_timer(0.08).timeout
	net._packet(peer, data)

func _capture(tag: String) -> void:
	if DisplayServer.get_name() == "headless" or capture_dir.is_empty():
		return
	await process_frame
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(capture_dir.path_join("%s-%s.png" % [role, tag])) == OK, "save screenshot")

func _pass() -> void:
	if not failed:
		print("ONLINE PASS ", role)
		quit(0)
