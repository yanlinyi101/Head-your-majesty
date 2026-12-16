extends SceneTree

const MainScene := preload("res://scenes/Main.tscn")
const HeadSystem := preload("res://scripts/game/head_system.gd")

var failures: Array[String] = []
var initial_mouse_mode: int

func _initialize() -> void:
	initial_mouse_mode = Input.mouse_mode
	await _natural_observation()
	await _controlled_input_flow()
	Input.mouse_mode = initial_mouse_mode
	if failures.is_empty():
		print("MAIN SCENE TESTS PASSED")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)

func _natural_observation() -> void:
	var main := MainScene.instantiate()
	root.add_child(main)
	await process_frame
	var head: HeadSystem = main.get_node("KingHead")
	var player = main.get_node("Player")
	var bot = main.get_node("Bot")
	var initial_bot_position: Vector3 = bot.global_position
	var bot_picked_up := false
	var landed_seen := false
	var player_out_of_bounds := false
	var bot_out_of_bounds := false
	var head_out_of_bounds := false
	var first_bot_pickup_seconds := -1.0
	var first_player_oob_seconds := -1.0
	var first_bot_oob_seconds := -1.0
	var first_head_oob_seconds := -1.0
	for frame in range(10800): # 180 simulated seconds at fixed-fps 60.
		await physics_frame
		var simulated_seconds := float(frame + 1) / 60.0
		landed_seen = landed_seen or head.state == HeadSystem.State.LOOSE or head.state == HeadSystem.State.WORN
		if bot.is_carrier and first_bot_pickup_seconds < 0.0:
			bot_picked_up = true
			first_bot_pickup_seconds = simulated_seconds
		if _outside_play_area(player.global_position) and not player_out_of_bounds:
			player_out_of_bounds = true
			first_player_oob_seconds = simulated_seconds
		if _outside_play_area(bot.global_position) and not bot_out_of_bounds:
			bot_out_of_bounds = true
			first_bot_oob_seconds = simulated_seconds
		if _outside_play_area(head.global_position) and not head_out_of_bounds:
			head_out_of_bounds = true
			first_head_oob_seconds = simulated_seconds
	if not landed_seen:
		failures.append("Natural observation: head did not land within 180 simulated seconds.")
	if not bot_picked_up:
		failures.append("Natural observation: BOT did not pick up the landed head within 180 simulated seconds.")
	if player_out_of_bounds or bot_out_of_bounds:
		failures.append("Natural observation: player or BOT left the play area during the 180-second match.")
	if head_out_of_bounds:
		failures.append("Natural observation: head left the play area during the 180-second match.")
	if not main.get_node("MatchController")._finished:
		failures.append("Natural observation: match did not finish after 180 simulated seconds.")
	var result: Dictionary = main.get_node("MatchController").finish_match()
	print("NATURAL OBSERVATION simulated_seconds=180.00 landed_seen=%s bot_picked_up=%s first_bot_pickup_seconds=%.2f player_out_of_bounds=%s first_player_oob_seconds=%.2f bot_out_of_bounds=%s first_bot_oob_seconds=%.2f head_out_of_bounds=%s first_head_oob_seconds=%.2f bot_start=%s bot_end=%s winner=%s scores=%s reversals=%d" % [landed_seen, bot_picked_up, first_bot_pickup_seconds, player_out_of_bounds, first_player_oob_seconds, bot_out_of_bounds, first_bot_oob_seconds, head_out_of_bounds, first_head_oob_seconds, initial_bot_position, bot.global_position, result.get("winners", []), main.get_node("MatchController").scores, main.event_log.count("reversal")])
	main.free()
	await process_frame

func _outside_play_area(position: Vector3) -> bool:
	# Expanded decks cover x=-15..15 and z=-15..39; retain a 10 m fall/recovery buffer.
	return absf(position.x) > 25.0 or position.y < -8.0 or position.y > 20.0 or position.z < -25.0 or position.z > 49.0

func _controlled_input_flow() -> void:
	var main := MainScene.instantiate()
	root.add_child(main)
	await process_frame
	var player = main.get_node("Player")
	var bot = main.get_node("Bot")
	var head: HeadSystem = main.get_node("KingHead")
	var match_controller = main.get_node("MatchController")
	var brain = main.get_node("BotBrain")
	brain.set_physics_process(false) # Test fixture: hold the opponent still.
	for _frame in range(180):
		await physics_frame
	if head.state != HeadSystem.State.LOOSE:
		failures.append("Controlled fixture: head did not reach LOOSE before pickup.")
	# Keep the real held-prop fixture in the open central lane; the Revolution
	# Square frame occupies z=-1.5 and would legitimately block this cube.
	player.reset_from_out_of_bounds(Vector3(0, 2.5, 6))
	for _frame in range(120):
		await physics_frame
		if player.is_on_floor() and player.velocity.length() < 0.1:
			break
	var rig = player.get_node("PhysicalRig")
	head.global_position = rig.get_hand_position("left") + Vector3(0, 0, -0.25)
	Input.action_press("grab_left")
	for _frame in range(12):
		await physics_frame
	var left = player.get_node("PhysicalRig/LeftHandGrabber")
	if not left.is_holding(head):
		failures.append("Controlled input: real left mouse input did not grab the head.")
	_send_key(KEY_R, 0, true)
	for _frame in range(600):
		await physics_frame
	_send_key(KEY_R, 0, false)
	Input.action_release("grab_left")
	await physics_frame
	if not player.is_carrier or head.state != HeadSystem.State.WORN:
		failures.append("Controlled input: real grab + R lift did not wear the head.")
	if match_controller.current_carrier_id != "player":
		failures.append("Main wiring: pickup did not set MatchController carrier to player.")
	var score_before_carry := int(match_controller.scores.get("player", 0))
	match_controller.advance_match_time(2.0)
	if int(match_controller.scores.get("player", 0)) != score_before_carry + 2:
		failures.append("Main wiring: player did not score 2 points after carrying for 2 seconds.")
	main.call("_drop_head", player, Vector3.ZERO)
	if head.state != HeadSystem.State.LOOSE or match_controller.current_carrier_id != "":
		failures.append("Main wiring: dropping the head did not clear the carrier.")
	bot.set_physics_process(true)
	brain.set_physics_process(true)
	bot.global_position = head.global_position
	for _frame in range(5):
		await physics_frame
	if not bot.is_carrier or match_controller.current_carrier_id != "bot_1":
		failures.append("Main wiring: BOT did not take the dropped head.")
	if main.event_log.count("reversal") != 1:
		failures.append("Main wiring: player-to-BOT handoff did not log one reversal.")
	# Establish a real held prop before ending the match; finish must release it.
	var block: RigidBody3D = main.get_node("CarryBlockA")
	var player_rig = player.get_node("PhysicalRig")
	block.global_position = player_rig.get_hand_position("left") + Vector3(0, 0, -0.2)
	Input.action_press("grab_left")
	for _frame in range(12):
		await physics_frame
	if not player.get_node("PhysicalRig/LeftHandGrabber").is_holding(block):
		failures.append("Match finish: could not establish real held cube fixture.")
	player.set_move_direction(Vector3.ZERO)
	for _frame in range(120):
		await physics_frame
		if player.is_on_floor() and player.velocity.length() < 0.1:
			break
	match_controller.match_time_remaining = 0.01
	await physics_frame
	await physics_frame
	if not match_controller._finished:
		failures.append("Match timing: match did not finish when the timer reached zero.")
	var result: Dictionary = match_controller.finish_match()
	if result.get("winners", []).is_empty():
		failures.append("Match timing: finished result did not contain a winner or tie list.")
	for side in ["Left", "Right"]:
		var grabber = player.get_node("PhysicalRig/%sHandGrabber" % side)
		if grabber.held_body != null:
			failures.append("Match finish: %s hand still held an object immediately after finish." % side)
		if player.get_node("PhysicalRig").get_node_or_null("%sGrabJoint" % side) != null:
			failures.append("Match finish: %s GrabJoint still active immediately after finish." % side)
	var finished_position: Vector3 = player.global_position
	var finished_score := int(match_controller.scores.get("player", 0))
	Input.action_press("grab_left")
	_send_key(KEY_R, 0, true)
	_send_key(KEY_SPACE, 0, true)
	_send_key(KEY_C, KEY_C, true)
	for _frame in range(5):
		await physics_frame
	Input.action_release("grab_left")
	_send_key(KEY_R, 0, false)
	_send_key(KEY_SPACE, 0, false)
	_send_key(KEY_C, KEY_C, false)
	if player.get_node("PhysicalRig/LeftHandGrabber").held_body != null:
		failures.append("Match finish: input re-grabbed an object after the match ended.")
	if player.get_node("PhysicalRig/RightHandGrabber").held_body != null:
		failures.append("Match finish: input grabbed an object with the right hand after the match ended.")
	if int(match_controller.scores.get("player", 0)) != finished_score or player.global_position.distance_to(finished_position) > 0.1:
		failures.append("Match finish: input changed score or player position after the match ended.")
	print("CONTROLLED FLOW player_score=%s bot_score=%s reversal_count=%d finished=%s winners=%s" % [match_controller.scores.get("player", 0), match_controller.scores.get("bot_1", 0), main.event_log.count("reversal"), match_controller._finished, result.get("winners", [])])
	main.free()
	await process_frame

func _send_key(keycode: Key, physical_keycode: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = physical_keycode
	event.pressed = pressed
	Input.parse_input_event(event)
