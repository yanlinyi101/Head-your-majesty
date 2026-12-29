extends SceneTree

const BowlingScene := preload("res://scenes/RoyalBowling.tscn")

var failures: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	change_scene_to_packed(BowlingScene)
	await scene_changed
	var game := current_scene
	var field = game.get_node("RoyalBowling")
	var player: CharacterActor = game.player
	var center: Vector3 = field.LANE_ORIGIN
	var lane_shape := field.get_node("Lane/CollisionShape3D").shape as BoxShape3D
	var lane_mesh := field.get_node("Lane/Timber").mesh as BoxMesh
	_check(lane_shape.size == Vector3(56, 0.10, 16), "F4 bowling floor is exactly double length and width")
	_check(lane_mesh.size == Vector3(56, 0.10, 16), "F4 bowling visual floor matches the doubled collision floor")
	_check(is_equal_approx(field.PIN_X, 23.0), "PIN_X remains the defensive reference")
	for brain in get_nodes_in_group("bot_brains"):
		brain.set_physics_process(false)
		brain.actor.reset_from_out_of_bounds(center + Vector3(-3 + 2 * brain.get_index(), 1, -8))
	if field.get_heads().size() != 3 or field.get_pins().size() != 20:
		push_error("Bowling must open with three balls and twenty guards")
		quit(1)
		return
	var ball: AnimalHead = field.get_heads()[1]
	var cues: Array[StringName] = []
	game.get_node("MatchAudio").cue_played.connect(func(cue): cues.append(cue))
	for head: AnimalHead in field.get_heads():
		_check(absf(head.global_position.x) < 0.1 and head.get_node("Visual").mesh != null, "Actual animal head at midfield")
	# Kick the same midfield ball twice, once towards the opponent, once into our own guards.
	for forward: float in [1.0, -1.0]:
		var lane := center
		player.reset_from_out_of_bounds(lane + Vector3(-forward * 2.15, 1.06, 0))
		game.get_node("PlayerController")._yaw = -forward * PI / 2.0
		ball.freeze = true
		var radius: float = ball.get_node("CollisionShape3D").shape.radius
		_place_ball(ball, lane + Vector3.UP * (radius + 0.02), Vector3.ZERO)
		await _frames(50)
		ball.freeze = false
		if forward < 0:
			ball.linear_velocity = Vector3.RIGHT
		var before: Dictionary = game.match_controller.team_scores.duplicate()
		var personal: Dictionary = game.match_controller.scores.duplicate()
		cues.clear()
		_press_c()
		var max_forward_speed := 0.0
		var beneficiary := "coral" if forward > 0 else "teal"
		for frame in 240:
			await physics_frame
			max_forward_speed = maxf(max_forward_speed, ball.linear_velocity.x * forward)
			if game.match_controller.team_scores[beneficiary] != before[beneficiary]:
				break
		print("SHOT dir=", forward, " speed=", max_forward_speed, " result=", game.match_controller.team_scores)
		_check(max_forward_speed > 6, "A fresh C lunge must kick this ball in the new direction")
		_check(cues.count(&"heavy_hit") == 1 and not cues.has(&"miss"), "Each actual ball strike sounds once without a miss")
		_check(cues.count(&"pins") == 1, "A scoring pin needs its own clatter after the launch")
		_check(game.match_controller.team_scores[beneficiary] == before[beneficiary] + 1, "Guard belongs to the defending team, including own goals")
		_check(game.match_presentation.current_cue.contains("乌龙") == (forward < 0), "Only striking our own guard should announce an own goal")
		# Clear the impact site and verify the physical fall and reset.
		ball.freeze = true
		_place_ball(ball, lane + Vector3(-4, 1, 2.8), Vector3.ZERO)
		await _frames(30)
		var pin: RigidBody3D = null
		for candidate: RigidBody3D in field.get_pins():
			if candidate.get_meta("knocked", false):
				pin = candidate
				break
		_check(pin != null and pin.global_basis.y.dot(Vector3.UP) < 0.85, "Scoring guard physically topples")
		await _frames(30)
		_check(pin != null and pin.get_meta("knocked"), "Guard remains knocked until the shared reset deadline")
		await _frames(210)
		var all_reset := true
		for candidate: RigidBody3D in field.get_pins():
			all_reset = all_reset and not candidate.get_meta("knocked") and candidate.global_position.distance_to(candidate.get_meta("standing_pose").origin) < 0.1
		_check(all_reset, "All guards return to their standing marks")
		_check(not ball.has_meta("bowling_striker") and pin != null and not pin.has_meta("bowling_striker"), "A stopped ball and a reset guard forget the previous shot")
		if forward > 0:
			personal.player += game.match_controller.team_scores.coral - before.coral
		_check(game.match_controller.scores == personal, "Credit the striker for opponent guards only, including chained pins")
	# A head dropped by the player uses the same ball rules as a reserve.
	player.get_node("Loadout").set_part("head", "frog")
	var dropped: AnimalHead = game._drop_equipped_animal_head(player)
	await _frames(2)
	_check(dropped != null and dropped in field.get_heads(), "A dropped ordinary head becomes a match ball")
	var scores_before: Dictionary = game.match_controller.team_scores.duplicate()
	var credits_before: Dictionary = game.match_controller.scores.duplicate()
	var target_pin: RigidBody3D = null
	for candidate: RigidBody3D in field.get_pins():
		if is_equal_approx(candidate.global_position.x, field.get_rack_tip_x("teal")):
			target_pin = candidate
			break
	if target_pin == null:
		failures.append("A standing guard remains available for dropped-head scoring")
		_finish(game)
		return
	var shot_from := target_pin.global_position - Vector3(2.5, 0.3, 0)
	_place_ball(dropped, target_pin.global_position + Vector3.UP * 2.3, Vector3.DOWN * 5)
	await _frames(30)
	_check(game.match_controller.team_scores == scores_before, "Dropping a head vertically onto a guard cannot score")
	dropped.set_meta("held_by_crab", player)
	_place_ball(dropped, shot_from, Vector3.RIGHT * 8)
	await _frames(45)
	_check(game.match_controller.team_scores == scores_before, "A carried head cannot score")
	dropped.remove_meta("held_by_crab")
	_place_ball(dropped, shot_from, Vector3.RIGHT * 8)
	await _frames(45)
	var expected_team := "teal" if target_pin.get_meta("team_id") == "coral" else "coral"
	_check(game.match_controller.team_scores[expected_team] >= scores_before[expected_team] + 1, "The same loose dropped head can score")
	_check(game.match_controller.scores == credits_before, "An unclaimed ball must not reward the former wearer")
	# Wearing loose heads must leave the midfield playable.
	for head: AnimalHead in field.get_heads():
		head.queue_free()
	await _frames(205)
	if field.get_heads().is_empty():
		failures.append("An empty lane did not get another playable reserve")
		_finish(game)
		return
	var reserve: AnimalHead = field.get_heads()[0]
	var species := reserve.species
	player.reset_from_out_of_bounds(center + Vector3(-5, 1.06, -2))
	await _frames(45)
	var palm: Vector3 = player.get_node("PhysicalRig").get_hand_position("left")
	_place_ball(reserve, palm - player.global_basis.z * 0.15, Vector3.ZERO)
	Input.action_press("grab_left")
	await _frames(6)
	_check(field.is_ball_held(reserve), "A reserve can be picked up from the lane")
	Input.action_press("lift_arms")
	for frame in 160:
		await physics_frame
		if player.get_node("Loadout").get_part("head") == species:
			break
	Input.action_release("lift_arms")
	Input.action_release("grab_left")
	_check(player.get_node("Loadout").get_part("head") == species, "A held reserve can be worn")
	var initial_energy := player.get_ultra_energy()
	Input.action_press("move_forward")
	await _frames(45)
	Input.action_release("move_forward")
	_check(player.get_ultra_energy() > initial_energy, "Moving with a worn ordinary head charges Ultra")
	_finish(game)

func _finish(game: Node) -> void:
	game.free()
	await preload("res://tests/audio_teardown.gd").drain(self)
	for reason in failures:
		push_error(reason)
	if failures.is_empty():
		print("BOWLING PHYSICS PASSED: C launch and re-kick, own goal, guard reset, dropped heads, restock, grab, wear and movement Ultra")
	quit(0 if failures.is_empty() else 1)

func _press_c() -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_C
		event.physical_keycode = KEY_C
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()

func _place_ball(ball: AnimalHead, at: Vector3, velocity: Vector3) -> void:
	ball.global_position = at
	ball.force_update_transform()
	ball.linear_velocity = velocity
	ball.angular_velocity = Vector3.ZERO
	ball.sleeping = false

func _frames(count: int) -> void:
	for frame in count:
		await physics_frame

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
