extends SceneTree

const TEAM := "res://scenes/TeamMain.tscn"
const BOWLING := "res://scenes/RoyalBowling.tscn"
const PHOTO := "res://scenes/RoyalPhoto.tscn"
const DELIVERY := "res://scenes/HeadDelivery.tscn"

var failures: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	await _load_scene(BOWLING)
	var bowling_game := current_scene
	var bowling_rules: MatchController = bowling_game.match_controller
	_check(bowling_rules.match_mode == "bowling", "RoyalBowling preliminary opens")
	var local_players: Node = bowling_game.local_players
	var original_seats: int = local_players.members.size()
	_check(local_players.join_device(17), "First extra controller seat joins the preliminary")
	_check(local_players.join_device(18), "Second extra controller seat joins the preliminary")
	local_players.leave_device(17)
	var retained_actor_name: StringName = local_players.members[1].actor.name
	_check(local_players.members.size() == original_seats + 1, "One of two extra controller seats can leave cleanly")
	bowling_rules.award_bowling_pin("teal")
	var bowling_result := bowling_rules.finish_match("time")
	_check(bowling_result.winners == ["coral"] and not bowling_result.is_tie, "Coral wins the bowling preliminary")
	# Cross directly from Bowling into another preliminary; only after that
	# result should the Enter/button handoff enter TeamMain.
	await _switch_from(bowling_game, KEY_F2, PHOTO)
	var photo_game := current_scene
	var photo_rules: MatchController = photo_game.match_controller
	photo_rules.award_objective_points("teal", 3)
	var photo_result := photo_rules.finish_match("time")
	_check(photo_result.winners == ["teal"], "Teal wins the photo preliminary")
	await _press_result_enter(photo_game, TEAM)
	if current_scene == null or current_scene.scene_file_path != TEAM:
		_finish()
		return
	var final_game := current_scene
	var rewards: Node = final_game.get_node_or_null("VictoryRewards")
	var player: CharacterActor = final_game.player
	var ally: CharacterActor = final_game.get_node("ally_1")
	var photo_actor: CharacterActor = final_game.bot
	var photo_teammate: CharacterActor = final_game.get_node("bot_2")
	photo_actor.reset_from_out_of_bounds(Vector3(1.5, 1.27, 0.0))
	photo_teammate.reset_from_out_of_bounds(Vector3(3.0, 1.27, 0.0))
	for _i in 5:
		await physics_frame
	photo_actor.action_state = CharacterActor.ActionState.STANDING
	photo_actor.velocity = Vector3.ZERO
	photo_teammate.action_state = CharacterActor.ActionState.STANDING
	photo_teammate.velocity = Vector3.ZERO
	_check(rewards != null and rewards.winners.get("bowling", "") == "coral" and rewards.winners.get("photo", "") == "teal", "Different preliminary winners coexist in the final handoff: %s" % (rewards.winners if rewards != null else {}))
	if rewards != null:
		var rules: MatchController = final_game.match_controller
		rules.set_process(false)
		var clock_before := rules.match_time_remaining
		_check(float(rewards.remaining(player, "bowling")) > 29.0, "Personal bowling reward starts with a 30 second charge")
		rules.advance_match_time(30.0)
		_check(is_zero_approx(float(rewards.remaining(player, "bowling"))), "Bowling reward becomes ready after 30 seconds")
		var first_hint: String = rewards.status_for(player, "keyboard")
		_check(first_hint.contains("4") and first_hint.contains("预备") and first_hint.contains("飞扑"), "Show how to arm the first bowling roll")
		_check(rewards.status_for(photo_actor, "pad").contains("+X") and rewards.status_for(photo_actor, "pad").contains("队友"), "Show the shared freeze warning with the controller chord")
		rules.advance_match_time(4.0)
		_check(not rewards.status_for(player, "keyboard").contains("预备"), "The first-use instruction expires even without using the reward")
		_press_reward(KEY_4)
		_check(bool(rewards._armed.get(player, false)), "Keyboard 4 reaches the real player-controller reward entry")
		var charge_after_arm := float(rewards.remaining(player, "bowling"))
		_press_reward(KEY_4)
		_check(bool(rewards._armed.get(player, false)) and is_equal_approx(float(rewards.remaining(player, "bowling")), charge_after_arm), "Same-frame repeated bowling input does not double-consume")
		_check(rules.match_time_remaining < clock_before, "Match clock continues while reward charge advances")
		_check(rewards.activate(ally, "bowling"), "A teammate has an independent personal bowling authorization")
		_check(bool(rewards._armed.get(ally, false)), "Teammate bowling authorization is tracked independently")
		_check(not rewards.consume_roll(player, ally), "Friendly contact preserves the armed reward")
		_check(rewards.consume_roll(player, photo_teammate), "Armed bowling reward consumes on an opponent")
		_check(float(rewards.remaining(player, "bowling")) > 29.0, "Consumed personal reward restarts its charge")
		rules.advance_match_time(30.0)
		_check(is_zero_approx(float(rewards.remaining(player, "bowling"))), "Consumed bowling reward can recharge")
		_check(not rewards.status_for(player, "keyboard").contains("预备"), "Later charges skip the first-use instruction")
		_check(rewards.activate(player, "photo") == false, "A non-winning team cannot activate the shared photo reward")
		rules.advance_match_time(30.0)
		_check(rewards.activate(photo_actor, "photo"), "Winning player can activate the shared photo reward: can_act=%s state=%s gameplay=%s remaining=%.2f frozen=%s" % [photo_actor.can_act(), photo_actor.action_state, photo_actor.get("_gameplay_enabled"), rewards.remaining(photo_actor, "photo"), photo_actor.has_meta("photo_frozen")])
		_check(not rewards.activate(photo_teammate, "photo"), "Shared photo reward cannot be activated twice by a teammate in the same window")
		_check(is_equal_approx(rewards.remaining(photo_teammate, "photo"), rewards.remaining(photo_actor, "photo")), "Both seats display the same team cooldown")
		for _i in 90:
			await physics_frame
		_check(not player.has_meta("photo_frozen"), "Photo freeze expires before a later reward can be used")
		_check(not rewards.activate(photo_actor, "photo"), "Shared photo charge is consumed once for the team")
		rules.advance_match_time(60.0)
		_check(rewards.activate(photo_actor, "photo") and rewards.remaining(photo_teammate, "photo") >= 29.99, "Waiting two recharge periods still gives only one shared use")

		var previous_final_id := final_game.get_instance_id()
		final_game._request_quick_reset()
		for _i in 50:
			await process_frame
			if current_scene != null and current_scene.scene_file_path == TEAM and current_scene.get_instance_id() != previous_final_id:
				break
		_check(current_scene != null and current_scene.scene_file_path == TEAM, "F5 reloads the final after rewards have been used")
		if current_scene != null and current_scene.scene_file_path == TEAM:
			final_game = current_scene
			rewards = final_game.get_node_or_null("VictoryRewards")
			player = final_game.player
			photo_actor = final_game.bot
			photo_teammate = final_game.get_node("bot_2")
			_check(rewards != null, "F5 preserves the preliminary winner handoff")
		_check(rewards != null and rewards.remaining(photo_actor, "photo") > 29.0, "F5 restarts shared reward charging cleanly")
		_check(rewards.remaining(player, "bowling") > 29.0 and not rewards._armed.get(player, false) and not rewards._armed.get(final_game.get_node("ally_1"), false), "Replay clears armed skills and personal cooldowns")
		var seats: Array = final_game.local_players.members
		_check(seats.size() == 2 and seats[1].device_id == 18 and seats[1].actor.name == retained_actor_name, "Remaining controller keeps the same character and team after the final replay")

	# A tie carries no winner and therefore no reward, while reset clears stale
	# stage state rather than creating a reward from the old preliminary.
	await _switch_from(final_game, KEY_F3, DELIVERY)
	var delivery_game := current_scene
	var delivery_rules: MatchController = delivery_game.match_controller
	delivery_rules.award_objective_points("teal", 3)
	# Leaving a leading but unfinished preliminary through its current mode key
	# is the supported abandon/reset path; it must not mint a delivery reward.
	await _switch_from(delivery_game, KEY_F3, TEAM)
	if current_scene != null and current_scene.scene_file_path == TEAM:
		var abandoned_rewards: Node = current_scene.get_node_or_null("VictoryRewards")
		_check(abandoned_rewards == null or not abandoned_rewards.winners.has("delivery"), "An abandoned preliminary does not create a delivery reward: %s" % (abandoned_rewards.winners if abandoned_rewards != null else {}))
		current_scene._request_quick_reset()
		for _i in 40:
			await process_frame
		_check(current_scene != null and current_scene.scene_file_path == TEAM, "F5/reset returns to a clean TeamMain")

	await _switch_from(current_scene, KEY_F3, DELIVERY)
	current_scene.match_controller.finish_match("time")
	await _press_result_enter(current_scene, TEAM)
	_check(not current_scene.has_node("VictoryRewards"), "A tied preliminary grants no final skills")
	current_scene.queue_free()
	await preload("res://tests/audio_teardown.gd").drain(self)
	_finish()

func _load_scene(path: String) -> void:
	change_scene_to_file(path)
	await scene_changed
	for _i in 8:
		await process_frame

func _switch_from(game: Node, key: Key, path: String) -> void:
	var previous := game.get_instance_id()
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = true
	root.push_input(event, true)
	for _i in 45:
		await process_frame
		if current_scene != null and current_scene.get_instance_id() != previous and current_scene.scene_file_path == path:
			return
	_check(false, "Key %s opens %s" % [OS.get_keycode_string(key), path])

func _press_result_enter(game: Node, expected_path: String) -> void:
	var show: Node = game.match_presentation.get_node_or_null("PresentationRoot/VictoryShow")
	if show != null:
		show._process(show.DURATION)
	await _switch_from(game, KEY_ENTER, expected_path)

func _press_reward(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = true
	root.push_input(event, true)

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)

func _finish() -> void:
	for failure in failures:
		push_error(failure)
	if failures.is_empty():
		print("VICTORY REWARD FLOW PASSED")
	quit(0 if failures.is_empty() else 1)
