extends SceneTree

var failures: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	change_scene_to_file("res://scenes/HeadDelivery.tscn")
	await scene_changed
	var game := current_scene
	var desk := game.get_node("RoundObjective")
	var cues: Array[StringName] = []
	game.get_node("MatchAudio").cue_played.connect(func(cue): cues.append(cue))
	var credits := []
	game.match_controller.score_changed.connect(func(id, total): credits.append([id, total]))
	var supplies := game.get_node("AnimalHeadSpawner")
	var player: CharacterActor = game.player
	var loadout: CharacterLoadout = player.get_node("Loadout")
	var rig: PhysicalRig = player.get_node("PhysicalRig")
	var hand: HandGrabber = rig.get_node("LeftHandGrabber")
	for brain in get_nodes_in_group("bot_brains"):
		brain.set_physics_process(false)
	player.reset_from_out_of_bounds(desk.global_position + Vector3(-1.55, 1.06, 0))
	game.get_node("PlayerController")._yaw = -PI / 2.0
	await _frames(40)
	_check(supplies.count_animal_heads() == supplies.MAX_HEADS, "Delivery starts with eight total heads")
	_check(supplies.nearest_loose_head(desk.global_position, desk.requested_species) != null, "Opening supply includes the requested species")
	var original: AnimalHead = supplies.nearest_loose_head(player.global_position, desk.requested_species)
	_place_at_hand(original, rig, "left")
	_mouse(true)
	await _frames(3)
	_check(hand.is_holding(original), "Left mouse should grasp the matching reserve")
	var replacement: AnimalHead = supplies.nearest_loose_head(player.global_position, desk.requested_species)
	_check(replacement != null and replacement != original, "Claiming the last matching reserve must supply a loose replacement")
	_check(desk.delivered_count == 0 and hand.is_holding(original), "Holding the order inside the ring earns zero")
	_mouse(false)
	await _frames(8)
	_check(desk.delivered_count == 0 and game.match_controller.team_scores.coral == 0, "A held matching head must not submit")
	_check(loadout.get_part("head") == "", "Held-only attempt must not equip or consume the head")
	_check(not cues.has(&"delivery"), "No bell until a worn parcel is accepted")
	game._equip_animal_head(player, original)
	await _frames(8)
	_check(desk.delivered_count == 1 and game.match_controller.team_scores.coral == 1, "A worn matching head should auto-submit in the yellow circle")
	_check(cues.count(&"delivery") == 1 and cues.count(&"equip") == 1, "Distinct head attachment and counter confirmation")
	_check(supplies.count_animal_heads() == 8, "Refill the spent parcel even if the next order is already on the field")
	_check(desk.get_node("InstalledHead").visible and loadout.get_part("head") == "", "The delivered head should appear on the statue")

	var wanted: String = desk.requested_species
	loadout.set_part("head", "frog")
	await _approach_desk(game, player, desk)
	await _frames(6)
	_check(desk.delivered_count == 1 and loadout.get_part("head") == "frog", "A wrong worn head must stay on the player")
	await _frames(3)
	player.reset_from_out_of_bounds(desk.global_position + Vector3(-4.5, 1.06, 0))
	await _frames(4)
	var wearable: AnimalHead = supplies.nearest_loose_head(player.global_position, wanted)
	game._equip_animal_head(player, wearable)
	await _frames(2)
	_check(desk.delivered_count == 1 and loadout.get_part("head") == wanted, "Outside the ring the matching head stays equipped")
	_check(supplies.count_animal_heads() == 8, "Equipped and loose parcels share one inventory")
	_check(supplies.nearest_loose_head(player.global_position, wanted) != null, "Wearing the last matching head must leave a loose spare")
	await _approach_desk(game, player, desk)
	await _frames(12)
	_check(desk.delivered_count == 2 and loadout.get_part("head") == "", "Entering the yellow circle should transfer the worn matching head")

	# Acquire two real joints on one head. Settle gameplay only after checking
	# the simultaneous claims, so a physics yank cannot clear the fixture first.
	var contested: AnimalHead = supplies.nearest_loose_head(player.global_position, desk.requested_species)
	await _approach_desk(game, player, desk)
	var enemy_rig: PhysicalRig = game.bot.get_node("PhysicalRig")
	var enemy_hand: HandGrabber = enemy_rig.get_node("LeftHandGrabber")
	_place_at_hand(contested, rig, "left")
	_check(hand.grab(contested), "First grip on contested parcel")
	_place_at_hand(contested, enemy_rig, "left")
	_check(enemy_hand.grab(contested), "Opponent grip on contested parcel")
	_check(supplies.count_animal_heads() == 8, "Two enemy grips on one head still count as one parcel")
	_place_at_hand(contested, rig, "left")
	rig.set_raised(true)
	_check(not desk.try_deliver(player) and desk.delivered_count == 2, "A held head cannot score, even while contested")
	_check(not desk.try_deliver(game.bot) and game.match_controller.team_scores.teal == 0, "The opposing holder gains no points")
	enemy_hand.release()
	_check(not desk.try_deliver(player) and desk.delivered_count == 2, "An uncontested held head still cannot score")
	desk.set_physics_process(false)
	game._equip_animal_head(player, contested)
	await _frames(3)
	var right: HandGrabber = rig.get_node("RightHandGrabber")
	var left_parcel: AnimalHead = supplies.spawn_at("cat", rig.get_hand_position("left"))
	var right_parcel: AnimalHead = supplies.spawn_at("frog", rig.get_hand_position("right"))
	_place_at_hand(left_parcel, rig, "left")
	_place_at_hand(right_parcel, rig, "right")
	var grabbed_left := hand.grab(left_parcel)
	var grabbed_right := right.grab(right_parcel)
	_check(grabbed_left and grabbed_right, "Both hands hold other parcels")
	_check(desk.try_deliver(player) and desk.delivered_count == 3, "Only the worn head is consumed, even with both hands full")
	_check(hand.is_holding(left_parcel) and right.is_holding(right_parcel), "Delivering leaves both grips intact")
	_check(not desk.try_deliver(player), "A spent order cannot be satisfied twice")
	_check(cues.count(&"delivery") == 3, "Only accepted orders ring the bell")
	var result: Dictionary = game.match_controller.finish_match()
	loadout.set_part("head", desk.requested_species)
	rig.set_raised(true)
	_check(not desk.try_deliver(player), "No handoffs after the final whistle")
	_check(credits == [["player", 1], ["player", 2], ["player", 3]] and result.scores.player == 3, "Only delivered orders credit their wearer, once each, with the running total")
	game.queue_free()
	await game.tree_exited
	await _check_simultaneous_orders()
	await preload("res://tests/audio_teardown.gd").drain(self)
	for failure in failures:
		push_error(failure)
	if failures.is_empty():
		print("HEAD DELIVERY PASSED: held-only negative, worn auto-submit, wrong species, contested held head, matching spares, no duplicates or late points")
	quit(0 if failures.is_empty() else 1)

func _check_simultaneous_orders() -> void:
	for size in [1, 2, 3]:
		for distance in [1.8, 1.5]:
			var outcomes := []
			for reverse in [false, true]:
				set_meta(preload("res://scripts/game/playtest_flow.gd").HANDOFF, {"team_size": size, "winners": {}, "seats": []})
				var game := preload("res://scenes/HeadDelivery.tscn").instantiate()
				root.add_child(game)
				var desk := game.get_node("RoundObjective")
				var wanted: String = desk.requested_species
				var a: CharacterActor = game.player
				var b: CharacterActor = game.bot
				a.reset_from_out_of_bounds(desk.global_position + Vector3(-1.8, 1.06, 0))
				b.reset_from_out_of_bounds(desk.global_position + Vector3(distance, 1.06, 0))
				for actor in [a, b]:
					actor.get_node("Loadout").set_part("head", wanted)
					_check(desk._at_counter(actor), "Both wearers must be inside the ring")
				if reverse:
					game.actors.reverse()
				var personal := []
				var teams := []
				game.match_controller.score_changed.connect(func(id, total): personal.append([id, total]))
				game.match_controller.team_score_changed.connect(func(id, total): teams.append([id, total]))
				seed(20261229)
				desk._physics_process(1.0 / 60.0)
				var winner := a if game.match_controller.team_scores.coral == 1 else b
				var loser := b if winner == a else a
				outcomes.append(winner.participant_id)
				_check(desk.delivered_count == 1 and personal == [[winner.participant_id, 1]] and teams == [[winner.team_id, 1]], "Exactly one order, one wearer and one team credited")
				_check(winner.get_node("Loadout").get_part("head") == "" and loser.get_node("Loadout").get_part("head") == wanted, "Only the winning head is consumed")
				if distance < 1.8:
					_check(winner == b, "The nearest wearer must win in %dv%d" % [size, size])
				game.queue_free()
				await game.tree_exited
			print("Delivery %dv%d rival_x=%.2f normal/reversed=" % [size, size, distance], outcomes)
			_check(outcomes[0] == outcomes[1], "Changing actor order must not change the winner in %dv%d at %.2f" % [size, size, distance])

func _place_at_hand(head: AnimalHead, rig: PhysicalRig, side: String) -> void:
	head.global_position = rig.get_hand_position(side) - rig.get_parent().global_basis.z * 0.15
	head.linear_velocity = Vector3.ZERO
	head.angular_velocity = Vector3.ZERO
	head.force_update_transform()

func _approach_desk(game: Node, player: CharacterActor, desk: Node3D) -> void:
	var direction := desk.global_position - player.global_position
	game.get_node("PlayerController")._yaw = atan2(-direction.x, -direction.z)
	Input.action_press("move_forward")
	for frame in 100:
		await physics_frame
		if desk._at_counter(player):
			break
	Input.action_release("move_forward")
	_check(desk._at_counter(player), "Walk into the statue's delivery ring")

func _mouse(pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _frames(count: int) -> void:
	for frame in count:
		await physics_frame

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
