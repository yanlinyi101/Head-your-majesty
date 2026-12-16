extends SceneTree

var failures: Array[String] = []

func _initialize() -> void:
	if not ResourceLoader.exists("res://scenes/RoyalBowling.tscn"):
		_fail("RoyalBowling.tscn is required for the BOT physics test.")
		_finish()
		return
	var change_error := change_scene_to_file("res://scenes/RoyalBowling.tscn")
	if change_error != OK:
		_fail("RoyalBowling.tscn could not be loaded: %s" % change_error)
		_finish()
		return
	await scene_changed
	var game := current_scene
	await process_frame
	await physics_frame
	var bowling := game.get_node_or_null("RoyalBowling")
	if bowling == null or not bowling.has_method("get_attack_target"):
		_fail("RoyalBowling must expose get_attack_target(team_id, from_position).")
		_finish()
		return
	var brains := get_nodes_in_group("bot_brains")
	if brains.size() != 3:
		_fail("RoyalBowling should start all three BOT brains.")
	var teal_defender = null
	for brain in brains:
		if brain.actor != null and brain.actor.team_id == "teal":
			teal_defender = brain
			break
	if teal_defender == null or not teal_defender.has_method("_bowling_defensive_target"):
		_fail("Bowling BOTs must expose projected defensive coverage.")
	var stats := {"bot_lunges": 0}
	for brain in brains:
		if brain.actor == null or not brain.actor.is_bot:
			_fail("Every bowling brain must control a BOT actor.")
		else:
			brain.actor.lunge_started.connect(func(_actor: CharacterActor): stats["bot_lunges"] += 1)
	if teal_defender != null:
		var incoming_ball: AnimalHead = bowling.get_heads()[0]
		var opening_position := incoming_ball.global_position
		var opening_velocity := incoming_ball.linear_velocity
		incoming_ball.global_position = bowling.LANE_ORIGIN + Vector3(-2.0, 0.86, -1.0)
		incoming_ball.linear_velocity = Vector3(8.0, 0.0, 8.0 / (bowling.get_rack_tip_x("teal") - incoming_ball.global_position.x))
		var defensive_target: Vector3 = teal_defender._bowling_defensive_target(incoming_ball)
		if not defensive_target.is_finite() or absf(defensive_target.z - bowling.LANE_ORIGIN.z) > 0.5:
			_fail("Projected defense should cover the incoming lane trajectory (target=%s ball=%s velocity=%s)." % [defensive_target, incoming_ball.global_position, incoming_ball.linear_velocity])
		for pin: RigidBody3D in bowling.get_pins():
			pin.set_meta("knocked", pin.get_meta("team_id") == "teal")
		if teal_defender._bowling_defensive_target(incoming_ball).is_finite():
			_fail("No standing teal pins remain to defend")
		for pin: RigidBody3D in bowling.get_pins():
			pin.set_meta("knocked", false)
		incoming_ball.global_position = opening_position
		incoming_ball.linear_velocity = opening_velocity
	var max_ball_speed := 0.0
	var max_ball_velocity := Vector3.ZERO
	var min_ball_x := INF
	var max_ball_x := -INF
	var knocked_pin_seen := false
	for _frame in 3600:
		await physics_frame
		for ball in bowling.get_heads():
			if is_instance_valid(ball):
				max_ball_speed = maxf(max_ball_speed, Vector2(ball.linear_velocity.x, ball.linear_velocity.z).length())
				if Vector2(ball.linear_velocity.x, ball.linear_velocity.z).length() >= Vector2(max_ball_velocity.x, max_ball_velocity.z).length():
					max_ball_velocity = ball.linear_velocity
				min_ball_x = minf(min_ball_x, ball.global_position.x)
				max_ball_x = maxf(max_ball_x, ball.global_position.x)
		for pin in bowling.get_pins():
			if is_instance_valid(pin) and bool(pin.get_meta("knocked", false)):
				knocked_pin_seen = true
		var live_scores: Dictionary = game.get_node("MatchController").team_scores
		if knocked_pin_seen or int(live_scores.get("coral", 0)) > 0 or int(live_scores.get("teal", 0)) > 0:
			break
	var scores: Dictionary = game.get_node("MatchController").team_scores
	if int(stats["bot_lunges"]) == 0:
		_fail("No BOT entered a real lunge during the bowling simulation.")
	if max_ball_speed < 1.5:
		_fail("A BOT lunge did not produce rolling ball motion.")
	if not knocked_pin_seen and int(scores.get("coral", 0)) == 0 and int(scores.get("teal", 0)) == 0:
		_fail("BOT bowling produced neither a knocked pin nor a natural team score (lunges=%d max_horizontal_speed=%.2f velocity=%s x=[%.1f,%.1f])." % [int(stats["bot_lunges"]), max_ball_speed, max_ball_velocity, min_ball_x, max_ball_x])
	game.queue_free()
	await game.tree_exited
	for frame in 12:
		await process_frame
		OS.delay_msec(12)
	_finish()

func _fail(message: String) -> void:
	failures.append(message)

func _finish() -> void:
	if failures.is_empty():
		print("BOWLING BOT PHYSICS TESTS PASSED")
		quit(0)
		return
	for failure in failures:
		push_error(failure)
	quit(1)
