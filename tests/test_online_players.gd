extends SceneTree

const TeamScene := preload("res://scenes/TeamMain.tscn")
const OnlinePlayers := preload("res://scripts/network/online_players.gd")
const TV := preload("res://scripts/ui/tv_graphics.gd")
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)

func _fixture(seat: int, device: int) -> Node:
	var game := TeamScene.instantiate()
	root.add_child(game)
	game.local_players.free()
	var players := OnlinePlayers.new()
	game.local_players = players
	game.add_child(players)
	players.setup_online(game, seat, [0, 1, 2], device, seat <= 0)
	return game

func _run() -> void:
	var session := root.get_node("OnlineSession")
	session.hosting = true
	session.phase = session.Phase.ROOM
	session.transport = session.lan
	session.set_team_size(3)
	session.seats = [0, 5]
	_check(not session.can_set_team_size(2), "A vacant lower seat cannot evict P6.")
	session.seats = [0]
	session.stream_slots = 2
	_check(not session.can_set_team_size(1), "Reserve seats for the host and both streaming guests.")
	session.spectating = true
	_check(session.can_set_team_size(1), "A spectator host does not need a seat.")
	session.stream_slots = 0
	session.spectating = false
	session.phase = session.Phase.PLAYING
	session.set_team_size(1)
	_check(session.team_size == 3, "Cannot change a live match.")
	session.phase = session.Phase.ROOM
	session.leave()
	var game := _fixture(1, 7)
	var players: OnlinePlayers = game.local_players
	var pad := game.get_node("PlayerController")
	var actor: CharacterActor = game.get_node("Bot")
	_check(game.player == actor and players.members[0].actor == actor, "Client is not bound to P2.")
	_check(players.members[0].overlay._actor == actor and TV.seat_number(game, actor) == 2, "HUD shows the wrong seat.")
	_check(root.get_camera_3d() == players._camera_for(actor), "Client camera does not follow P2.")
	var toward_center := -actor.global_position.slide(Vector3.UP).normalized()
	_check((-pad.camera_pivot.global_basis.z).dot(toward_center) > 0.9, "Client camera starts facing away from the crown.")
	_check(not players.join_device(12) and players._viewports.is_empty(), "Online play created a split view.")
	_check(not game.hud.is_processing_unhandled_input() and not game.hud.get_node("%ResetButton").visible, "Local debug commands available.")
	var move := InputEventJoypadMotion.new()
	move.device = 7
	move.axis = JOY_AXIS_LEFT_Y
	move.axis_value = -1.0
	pad._unhandled_input(move)
	pad._handle_pad_press(pad._pad_code("jump"), true)
	pad._handle_pad_press(pad._pad_code("grab_left"), true)
	pad._handle_pad_press(pad._pad_code("lift_arms"), true)
	pad._physics_process(1.0 / 60.0)
	var frame := players.capture_input()
	_check(frame[0] == Vector2.UP and frame[2] == 13 and frame[3] == 1, "Missing move, grip, raise or jump.")
	_check(not actor.wants_jump and actor.desired_direction == Vector3.ZERO, "Client simulated gameplay.")
	_check(players.capture_input()[3] == 0, "Jump was sent twice.")
	players.set_input_blocked(true)
	var neutral := players.capture_input()
	_check(neutral[0] == Vector2.ZERO and neutral[2] == 0 and neutral[3] == 0, "Menu did not neutralize input.")
	players.set_input_blocked(false)
	players._on_joy_connection_changed(7, false)
	Input.action_press("grab_left")
	var grab_frame := players.capture_input()
	var look := InputEventMouseMotion.new()
	look.relative = Vector2(0, -300)
	look.position = root.get_visible_rect().size * 0.5
	root.push_input(look, true)
	var lift_frame := players.capture_input()
	_check(is_equal_approx(lift_frame[1].y, 0.55), "Mouse look was swallowed by the client HUD.")
	Input.action_release("grab_left")
	var idle := players.capture_input()
	Input.action_press("move_left")
	_check(players.capture_input()[0] == Vector2.LEFT, "Pad loss did not restore keyboard control.")
	Input.action_release("move_left")
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	Input.action_press("move_forward")
	_check(players.capture_input()[0] == Vector2.ZERO, "Inactive client kept sending movement.")
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	_check(players.capture_input()[0] == Vector2.UP, "Keyboard client stayed inactive after focus returned.")
	Input.action_release("move_forward")
	var lunge := InputEventAction.new()
	lunge.action = "lunge"
	lunge.pressed = true
	root.push_input(lunge, true)
	var lunge_frame := players.capture_input()
	_check(not actor.wants_lunge and players.capture_input()[3] == 0, "Lunge simulated on client or repeated.")
	game.queue_free()
	await process_frame

	game = _fixture(0, -1)
	players = game.local_players
	actor = game.get_node("Bot")
	var rig := actor.get_node("PhysicalRig")
	_check(root.get_camera_3d() == players._camera_for(game.player), "Remote aim camera replaced host camera.")
	_check(game.get_node("BotBrain").process_mode == Node.PROCESS_MODE_DISABLED and game.get_node("bot_2").is_bot, "Wrong bot assignment.")
	for bad_frame in [[], ["bad", 2, 0, 1], [Vector2.INF, Vector2.ZERO, 0, 1], [Vector2.ZERO, Vector2(NAN, 0), 0, 1], [Vector2.ZERO, Vector2.ZERO, 19, 1]]:
		players.apply_input(1, bad_frame)
	players.apply_input(0, frame)
	players.apply_input(3, frame)
	_check(not actor.wants_jump and not game.player.wants_jump and not game.get_node("bot_2").wants_jump, "Accepted an invalid frame or seat.")
	players.apply_input(1, frame)
	_check(actor.wants_jump, "Remote jump not applied on the host.")
	await physics_frame
	await physics_frame
	_check(actor.desired_direction.length_squared() > 0.9 and rig.left_hand_reaching and rig.raised, "Remote controls did not reach the host rig.")
	_check(not game.player.get_node("PhysicalRig").left_hand_reaching, "Remote grip leaked into host controls.")
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await physics_frame
	_check(rig.left_hand_reaching and rig.raised, "Host losing focus cancelled remote inputs.")
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	_check(game.get_node("PlayerController").input_active, "Host could not resume keyboard control.")
	players.expire_inputs(Time.get_ticks_msec() + 450)
	await physics_frame
	await physics_frame
	_check(actor.desired_direction == Vector3.ZERO and not rig.left_hand_reaching and not rig.raised, "Stale controls kept moving or gripping.")
	players.apply_input(1, idle)
	for _step in 45:
		await physics_frame
	game.king_head.mark_landed()
	game.king_head.global_position = actor.to_global(Vector3(0, -0.4, -0.75))
	game.king_head.linear_velocity = Vector3.ZERO
	game.king_head.angular_velocity = Vector3.ZERO
	players.apply_input(1, grab_frame)
	for _step in 30:
		await physics_frame
	_check(rig.get_node("LeftHandGrabber").held_body == game.king_head, "Remote grab did not hold the crown.")
	players.apply_input(1, lift_frame)
	for _step in 180:
		await physics_frame
		if actor.is_carrier:
			break
	_check(game.king_head.carrier_id == actor.participant_id and actor.is_carrier, "Remote lift did not wear the crown.")
	var drops := []
	game.king_head.loosened.connect(func(previous): drops.append(previous))
	players.apply_input(1, lunge_frame)
	await physics_frame
	await physics_frame
	_check(drops == [actor.participant_id] and not actor.is_carrier, "Remote lunge did not drop the crown exactly once.")
	players.replace_with_bot(1)
	players.apply_input(1, frame)
	_check(actor.is_bot and game.get_node("BotBrain").process_mode == Node.PROCESS_MODE_INHERIT, "No bot took over after disconnect.")
	_check(not actor.wants_jump and not rig.raised and not rig.left_hand_reaching, "Disconnected peer still controls the bot.")
	game.queue_free()
	await process_frame
	game = _fixture(0, 1)
	players = game.local_players
	move.device = 1
	root.push_input(move, true)
	await physics_frame
	await physics_frame
	_check(game.player.desired_direction.length_squared() > 0.9, "Host gamepad not active.")
	_check(game.get_node("Bot").desired_direction == Vector3.ZERO, "Host gamepad controlled remote P2.")
	game.queue_free()
	await process_frame
	game = _fixture(-1, -1)
	players = game.local_players
	_check(players.members.is_empty() and players._remote.size() == 3, "Spectator took a player seat.")
	_check(root.get_camera_3d() == players._camera_for(game.actors[0]), "Spectator did not start on P1.")
	players.watch(2)
	players.watch(3)
	_check(root.get_camera_3d() == players._camera_for(game.actors[2]), "Spectator switched to a BOT without a camera.")
	players.apply_input(0, frame)
	await physics_frame
	await physics_frame
	_check(game.actors[0].desired_direction.length_squared() > 0.9 and game.actors[2].desired_direction == Vector3.ZERO, "P1 input leaked into watched player.")
	players.watch(0)
	players.replace_with_bot(0)
	await physics_frame
	_check(game.actors[0].is_bot and players._brain_for(game.actors[0]).can_process(), "No P1 BOT after disconnect.")
	_check(game.player != game.actors[0] and root.get_camera_3d() == players._camera_for(game.player), "Spectator stayed on disconnected seat.")
	game.queue_free()
	await process_frame
	OS.delay_msec(300)
	await process_frame
	if failures.is_empty():
		print("ONLINE PLAYERS TESTS PASSED")
	else:
		for failure in failures:
			push_error(failure)
	quit(0 if failures.is_empty() else 1)
