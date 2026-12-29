extends SceneTree

const Practice := preload("res://scenes/AbilityPlaytest.tscn")
const Bowling := preload("res://scenes/RoyalBowling.tscn")
const Team := preload("res://scenes/TeamMain.tscn")
const Photo := preload("res://scenes/RoyalPhoto.tscn")
const Flow := preload("res://scripts/game/playtest_flow.gd")
const Bindings := preload("res://scripts/util/control_bindings.gd")
var failures: Array[String] = []

func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	# Headless windows otherwise keep a 64x64 viewport regardless of root.size.
	root.content_scale_size = Vector2i(1280, 720)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	root.gui_disable_input = false
	await _practice()
	await _lesson()
	await _contest()
	await _photo()
	await _bowling()
	# The audio mixer releases the bowling music in real time, even under --fixed-fps.
	OS.delay_msec(300)
	await process_frame
	await process_frame
	for failure in failures:
		push_error(failure)
	if failures.is_empty():
		print("ACTION COACH TESTS PASSED")
	quit(0 if failures.is_empty() else 1)

func _practice() -> void:
	var game := Practice.instantiate()
	root.add_child(game)
	for frame in 80:
		await physics_frame
	var coach = game.get_node("HUD/Root/ActionCoach")
	coach.set_physics_process(false)
	coach._idle = 0
	coach._physics_process(3.9)
	_check(not coach.visible, "A new player gets time to explore before a hint.")
	coach._physics_process(0.2)
	_check(coach.visible and coach._verb.text == "靠近王冠", "An idle practice player first sees the approach action.")
	coach._physics_process(coach.SHOW_SECONDS + 0.01)
	_check(not coach.visible, "A hint must leave the screen between reminders.")
	game.player.desired_direction = Vector3.FORWARD
	coach._last_position += Vector3.FORWARD
	coach._physics_process(0.1)
	_check(is_zero_approx(coach._idle), "A successful move should restart the idle delay.")
	game.player.desired_direction = Vector3.ZERO
	var rig: PhysicalRig = game.player.get_node("PhysicalRig")
	var hand: HandGrabber = rig.get_node("LeftHandGrabber")
	game.king_head.mark_landed()
	game.king_head.global_position = rig.get_hand_position("left") + Vector3.FORWARD * 0.08
	await physics_frame
	coach._physics_process(4.1)
	_check(coach.visible and coach._key.text == Bindings.display_binding("keyboard", "grab_left") and coach._verb.text == "抓取", "A reachable head should cue the binding of the free hand.")
	_check(hand.grab(game.king_head), "Practice fixture should secure a real grip.")
	var state: UltraState = game.player.abilities.state
	state.stored_species = "cat"
	game.player.desired_direction = Vector3.FORWARD
	coach._last_position += Vector3.FORWARD
	coach._last_aim += Vector2.RIGHT
	coach._physics_process(0.016)
	_check(coach.visible and "别松手" in coach._verb.text and coach._key.text == Bindings.display_binding("keyboard", "lift_arms"), "Grabbing immediately offers lift over Ultra, even while moving and aiming.")
	var previous := Bindings._overrides
	Bindings._overrides = ConfigFile.new()
	Bindings._overrides.set_value("keyboard", "lift_arms", KEY_G)
	Bindings._apply_keyboard()
	game.player.set_meta(&"ultra_wheel_spinning", 1)
	coach._physics_process(0.016)
	_check(coach.visible and "举头" in coach._verb.text and coach._key.text == "G", "The draw cannot suppress the remapped lift instruction.")
	Bindings._overrides = previous
	Bindings._apply_keyboard()
	game.player.desired_direction = Vector3.ZERO
	paused = true
	coach._physics_process(9.0)
	_check(not coach.visible and is_zero_approx(coach._idle), "Paused time cannot count toward an idle reminder.")
	paused = false
	hand.release()
	coach._physics_process(4.5)
	_check(not coach.visible, "The draw must finish before offering to release the result.")
	game.player.remove_meta(&"ultra_wheel_spinning")
	coach._physics_process(0.016)
	_check(coach.visible and coach._verb.text == "加速+二段跳" and coach._key.text == Bindings.display_binding("keyboard", "ultra"), "A landed result pairs the bound key with what the Ultra does.")
	var original_camera := root.get_camera_3d()
	var reverse := Camera3D.new()
	game.add_child(reverse)
	reverse.global_transform = original_camera.global_transform.rotated_local(Vector3.UP, PI)
	reverse.make_current()
	coach._physics_process(0.016)
	_check(not coach.visible, "A bubble cannot stick to the screen when its subject is behind the camera.")
	original_camera.make_current()
	reverse.free()
	coach._physics_process(coach.SHOW_SECONDS + 0.1)
	_check(not coach._bubble.visible and state.stored_species == "cat", "The ready prompt clears the view without spending the stored Ultra.")
	coach._physics_process(0.016)
	_check(not coach._bubble.visible, "The ready prompt must not return on the next frame.")
	_check(game.player.request_ultra(), "The displayed release action must succeed.")
	game.king_head.global_position = game.player.global_position + Vector3.RIGHT * 12.0
	coach._physics_process(0.016)
	_check(coach.visible and coach._verb.text == "飞扑" and coach._key.text == Bindings.display_binding("keyboard", "lunge"), "A sprinting cat with free hands can lunge.")
	game.player._lunge_cooldown_remaining = 0.8
	coach._physics_process(0.016)
	_check(not coach.visible, "The active sprint hint must disappear during the lunge cooldown.")
	game.player._lunge_cooldown_remaining = 0.0
	game.king_head.global_position = rig.get_hand_position("left") + Vector3.FORWARD * 0.08
	await physics_frame
	coach._physics_process(0.016)
	_check(coach.visible and coach._key.text == Bindings.display_binding("keyboard", "grab_left") and coach._verb.text == "抓取", "A sprinting cat can grab a reachable crown with its free hand.")
	_check(hand.grab(game.king_head), "The sprint grab prompt is actionable.")
	coach._physics_process(0.016)
	_check(coach.visible and coach._key.text == Bindings.display_binding("keyboard", "lift_arms") and "举头" in coach._verb.text, "While sprinting with the crown in hand, lifting it takes precedence over lunging.")
	hand.release()
	state.end_active_effect()
	game.king_head.global_position = game.player.global_position + Vector3.RIGHT * 12.0
	state.stored_species = "frog"
	_check(game.player.request_ultra(), "Start the frog Ultra.")
	for count in [2, 1]:
		coach._physics_process(0.016)
		_check(coach._bubble.visible and coach._key.text == Bindings.display_binding("keyboard", "talon_grab") and coach._verb.text == "拉头×%d" % count, "Each available tongue pull gets its real action key and count.")
		game.player.request_head_grab()
	coach._physics_process(0.016)
	_check(not coach._bubble.visible, "An exhausted tongue must stop offering the grab action.")
	state.end_active_effect()
	state.stored_species = "eagle"
	_check(game.player.request_ultra(), "Start the eagle Ultra.")
	coach._physics_process(0.016)
	_check(not coach._bubble.visible, "Do not suggest wasting the eagle grab out of reach.")
	game.king_head.global_position = game.player.global_position + Vector3.UP * 0.6 + Vector3.FORWARD
	coach._physics_process(0.016)
	_check(coach._bubble.visible and coach._verb.text == "抓冠", "A nearby crown should prompt the one-shot grab.")
	state.try_eagle_grab(false, false, false)
	coach._physics_process(0.016)
	_check(not coach._bubble.visible, "A spent eagle grab cannot be suggested again.")
	state.end_active_effect()
	game.king_head.attach_to_carrier(game.player.participant_id, game.player)
	_check(game.hud.carrier_label.text.contains("抓举完成"), "Wearing the practice crown should visibly complete the lesson.")
	game.free()
	await process_frame

func _lesson() -> void:
	set_meta(Flow.ACTIVE, true)
	var game := Practice.instantiate()
	root.add_child(game)
	for frame in 80:
		await physics_frame
	var coach = game.get_node("HUD/Root/ActionCoach")
	_check(coach.visible and "靠近" in coach._verb.text, "Public practice opens with a movement prompt, without waiting four seconds.")
	var crown_in_view := root.get_camera_3d().unproject_position(game.king_head.global_position)
	_check(coach.size == Vector2(1280, 720), "The coach uses the requested viewport for layout checks.")
	_check(not coach._bubble.get_global_rect().has_point(crown_in_view), "The opening bubble leaves the target crown visible.")
	var trigger := InputEventJoypadMotion.new()
	trigger.device = 33
	trigger.axis = JOY_AXIS_LEFT_Y
	trigger.axis_value = -1
	root.push_input(trigger, true)
	for frame in 60:
		await physics_frame
		if "抓" in coach._verb.text:
			break
	trigger.axis_value = 0
	root.push_input(trigger, true)
	_check(coach.visible and "抓" in coach._verb.text, "The guided approach changes to a grip when in reach.")
	trigger.axis = JOY_AXIS_TRIGGER_LEFT
	trigger.axis_value = 1
	root.push_input(trigger, true)
	for frame in 15:
		await physics_frame
	var controller := game.get_node("PlayerController")
	_check(controller.device_id == 33 and controller._held_head() == game.king_head, "A pad can take over practice and grip using LT.")
	var previous := Bindings._overrides
	Bindings._overrides = ConfigFile.new()
	Bindings._overrides.set_value("pad", "lift_arms", JOY_BUTTON_RIGHT_SHOULDER)
	await physics_frame
	await physics_frame
	_check(coach.visible and coach._key.text == "RB" and "举头" in coach._verb.text, "An existing grip reflects the remapped pad lift key.")
	var button := InputEventJoypadButton.new()
	button.device = 33
	button.pressed = true
	button.button_index = JOY_BUTTON_RIGHT_SHOULDER
	root.push_input(button, true)
	for frame in 600:
		await physics_frame
		if game.player.is_carrier:
			print("Pad LT + remapped RB wore the crown %.2fs after lift." % (float(frame + 1) / 60.0))
			break
	Bindings._overrides = previous
	await physics_frame
	_check(game.player.is_carrier and coach.visible and not coach._bubble.visible, "Manual pad grip and lift advance to scoring before offering a dive.")
	var lesson := coach.get_node_or_null("Lesson") as Label
	_check(lesson != null and "每秒" in lesson.text and "+1" in lesson.text, "The practice lesson explains scoring without advancing the match clock.")
	for frame in 135:
		await physics_frame
	_check(lesson != null and "得分 2" in lesson.text and game.match_controller.scores.player == 0, "Practice scoring is a live preview only.")
	_check(coach._bubble.visible and "飞扑" in coach._verb.text and "掉冠" in coach._verb.text, "The dive lesson warns crowned players about losing the crown.")
	button.button_index = JOY_BUTTON_START
	root.push_input(button, true)
	await physics_frame
	await physics_frame
	_check(paused and not coach.visible, "The practice menu hides the active lesson.")
	var skip := game.get_node("PauseMenu").find_child("SkipLesson", true, false) as Button
	_check(skip != null and skip.is_visible_in_tree(), "The host can skip the lesson from pause.")
	if skip != null:
		skip.pressed.emit()
	await physics_frame
	_check(not paused and not coach.visible, "Skipping removes the lesson and resumes free practice.")
	paused = false
	game.free()
	await process_frame
	game = Practice.instantiate()
	root.add_child(game)
	await process_frame
	coach = game.get_node("HUD/Root/ActionCoach")
	coach._physics_process(30.1)
	_check(not coach.visible, "A fresh lesson automatically ends after 30 seconds.")
	game.free()
	remove_meta(Flow.ACTIVE)
	await process_frame

func _contest() -> void:
	var game := Team.instantiate()
	root.add_child(game)
	var players: LocalPlayers = game.local_players
	players.join_device(32)
	for frame in 80:
		await physics_frame
	var actor: CharacterActor = players.members[1].actor
	var coach = players.members[1].label.get_parent().get_node("ActionCoach")
	var other = players.members[0].label.get_parent().get_node("ActionCoach")
	var rig := actor.get_node("PhysicalRig") as PhysicalRig
	var hand := rig.get_node("LeftHandGrabber") as HandGrabber
	game.king_head.mark_landed()
	game.king_head.global_position = rig.get_hand_position("left") + Vector3.FORWARD * 0.08
	await physics_frame
	_check(hand.grab(game.king_head), "The pad seat has a real grip on the loose crown.")
	var rules: MatchController = game.match_controller
	rules.set_held_participants([actor.participant_id, "bot_1"])
	coach._physics_process(0.016)
	other._physics_process(0.016)
	_check(coach.visible and "计分暂停" in coach._verb.text and not other.visible, "Only involved seats get the contest prompt.")
	rules.set_held_participants([actor.participant_id, "player"])
	coach._physics_process(0.016)
	_check(coach.visible and "松手" in coach._verb.text and "拦" in coach._verb.text, "Allied holders are prompted to split roles.")
	rules.set_held_participants([actor.participant_id])
	coach._physics_process(0.016)
	_check(coach.visible and coach._key.text == Bindings.display_binding("pad", "lift_arms", 32), "A sole holder gets the lift prompt back.")
	hand.release()
	game._sync_held_head_participants()
	coach._physics_process(0.016)
	_check(not coach.visible, "Releasing the head removes the grip prompt immediately.")
	game.free()
	await process_frame

func _photo() -> void:
	var game := Photo.instantiate()
	root.add_child(game)
	for frame in 60:
		await physics_frame
	var coach = game.local_players._single_layer.get_node("ActionCoach")
	game.round_objective.station_index = 2
	game.player.get_node("Loadout").set_part("head", "cat")
	game.player.abilities.state.stored_species = "cat"
	coach._physics_process(0.016)
	_check(coach.visible and "黄框" in coach._verb.text, "Wearing a photo head immediately points toward the yellow frame.")
	game.free()
	await process_frame

func _bowling() -> void:
	var game := Bowling.instantiate()
	root.add_child(game)
	for frame in 80:
		await physics_frame
	var manager: LocalPlayers = game.local_players
	_check(manager.join_device(32), "Bowling should support separate local coaching.")
	var seat := manager.members[1]
	var coach = seat.label.get_parent().get_node("ActionCoach")
	coach.set_physics_process(false)
	# The player camera is copied into the new SubViewport on the following frame.
	await process_frame
	await process_frame
	var ball: AnimalHead = game.get_node("RoyalBowling").get_heads()[0]
	ball.global_position = seat.actor.global_position - seat.actor.global_basis.z * 2.2
	coach._physics_process(4.1)
	_check(coach.visible and coach._verb.text == "飞扑" and coach._key.text == Bindings.display_binding("pad", "lunge", 32), "A pad seat facing a nearby ball should get its own lunge binding.")
	seat.actor.action_state = CharacterActor.ActionState.FALLEN
	coach._physics_process(8)
	_check(not coach.visible, "A fallen player must not be asked to lunge.")
	var enemy: CharacterActor = game.get_node("Bot")
	var teammate: CharacterActor = game.get_node("Player")
	var center := Vector3(0, 2.5, 32)
	enemy.reset_from_out_of_bounds(center)
	teammate.reset_from_out_of_bounds(center + Vector3.RIGHT * 1.6)
	enemy.set_facing_yaw(0)
	enemy.abilities.state.stored_species = "crab"
	_check(enemy.request_ultra() and teammate.has_meta(&"held_by_crab"), "A real crab throw should attach the test subject.")
	var camera: Camera3D = seat.view_camera
	camera.global_position = center + Vector3(0.5, 2, -6)
	camera.look_at(center + Vector3(0.5, 1, 0))
	coach._physics_process(0.016)
	var tagged := {}
	for tag: Dictionary in coach._tags:
		tagged[tag.actor] = tag.grabbing
	_check(tagged.get(enemy) == true and tagged.get(teammate) == false, "The crab and its lifted teammate get separate labels in the observing seat.")
	game.free()
	await process_frame

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
