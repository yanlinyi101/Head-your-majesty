extends SceneTree

const Team := preload("res://scenes/TeamMain.tscn")
const Replica := preload("res://scripts/network/world_replica.gd")
const Wire := preload("res://scripts/network/playtest_wire.gd")
var failures: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_check_room_ids()
	_check(not Wire.valid_payload("welcome", [1, "test", [0, 1, 1], 2], -1), "Reject duplicate seats")
	_check(not Wire.valid_payload("welcome", [0, "test", [0], 1], -1), "LAN must reserve P1 for the host")
	_check(Wire.valid_payload("welcome", [0, "test", [0], 1], -1, 1), "Spectator host must free P1")
	_check(Wire.valid_payload("welcome", [3, "test", [3], 3], -1, 4), "P4 can join first")
	_check(not Wire.valid_payload("welcome", [2, "test", [0, 2], 2], -1, 4), "P4 worker rejected another seat")
	_check(Wire.valid_payload("welcome", [5, "test", [0, 5], 3], -1), "P6 can join a 3v3 room")
	_check(not Wire.valid_payload("welcome", [5, "test", [0, 5], 2], -1), "P6 cannot join a 2v2 room")
	_check(not Wire.valid_payload("seats", [[0, 1, 4], 1], 1), "No overflow after downsizing")
	for invalid in [0, 4, "2", 1.5]:
		_check(not Wire.valid_payload("seats", [[0, 1], invalid], 1), "Invalid team size")
	for size in [1, 3]:
		_check(Wire.valid_payload("seats", [[0, 1], size], 1), "Size change with two players")
		set_meta(preload("res://scripts/game/playtest_flow.gd").HANDOFF, {"winners": {}, "seats": [], "team_size": size})
		var match_scene := Team.instantiate()
		root.add_child(match_scene)
		var payload := [0, Replica.new().capture(match_scene)]
		for kind in ["state", "crown"]:
			_check(Wire.valid_payload(kind, payload, 1, 0, size), "Accept %dv%d snapshot" % [size, size])
			_check(not Wire.valid_payload(kind, payload, 1, 0, 2), "Reject mismatched roster")
		var result: Dictionary = match_scene.match_controller._build_result()
		_check(Wire.valid_payload("result", [payload[1], result], 1, 0, size), "Accept each participant's favorite head")
		result.favorite_heads["player"] = "king"
		_check(not Wire.valid_payload("result", [payload[1], result], 1, 0, size), "Reject a crown as a favorite animal head")
		match_scene.free()
	for host_defends in [false, true]:
		_check_lunge(5.0, host_defends, false, "身体命中 · 未掉冠", "受到撞击 · 稳住")
		_check_lunge(8.0, host_defends, true, "命中 · 倒地掉冠", "受撞 · 倒地掉冠")
		_check_lunge(10.0, host_defends, true, "重击 · 直接掉冠", "被重击 · 掉冠")
	var host := Team.instantiate()
	root.add_child(host)
	var writer := Replica.new()
	var actor: CharacterActor = host.actors[1]
	var loadout: CharacterLoadout = actor.get_node("Loadout")
	loadout.equip_limb_pair("fore", "crab")
	loadout.set_part("head", "eagle")
	var rune_position: Vector3 = host.get_node("RuneSpawner").get_active_runes()[0].global_position
	var animal: AnimalHead = host.get_node("AnimalHeadSpawner").spawn_at("frog", Vector3(2, 4, -1))
	var rig := actor.get_node("PhysicalRig") as PhysicalRig
	var hand := rig.get_node("LeftHandGrabber") as HandGrabber
	hand.held_body = animal
	rig.raised = true
	actor.abilities.state.energy = 56.0
	actor.abilities.state.active_species = "crab"
	actor.abilities.ram_crab._lift_remaining = 0.6
	var opening := _wire(writer.capture(host))
	actor.abilities.state.end_active_effect()
	actor.abilities.ram_crab.end_ultra()
	hand.held_body = null
	animal.queue_free()
	host.get_node("RuneSpawner").stop_spawning()
	host._wear_head(actor)
	_check(host.king_head.carrier_node == actor, "Host validly wears king head before transmission")
	host.match_controller.advance_match_time(2.1)
	actor.global_position += Vector3.RIGHT
	rig.get_upper_body().global_position += Vector3.RIGHT
	actor.abilities.ram_crab.contact_blocked.emit(host.player, actor)
	host.player.abilities.ram_crab.skill_hit.emit(host.player, actor, 10.5)
	var crowned := _wire(writer.capture(host))
	var scores: Dictionary = host.match_controller.team_scores.duplicate()
	var clock: float = host.match_controller.match_time_remaining
	var position := actor.global_position
	var upper := rig.get_upper_body().global_position
	actor.receive_lunge(host.player, 18.0)
	host.lunge_double_head_drop.emit(host.player, actor)
	actor.abilities.frog._show_tongue(position, position + Vector3.LEFT)
	_check(host.king_head.state == HeadSystem.State.LOOSE, "Host impact knocks off the king head")
	hand.held_body = host.king_head
	host._sync_held_head_participants()
	var dropped := _wire(writer.capture(host))
	hand.held_body = null
	for index in 7:
		var species: String = CharacterLoadout.SPECIES[index % CharacterLoadout.SPECIES.size()]
		var extra: AnimalHead = host.get_node("AnimalHeadSpawner").spawn_at(species, Vector3(index * 2 - 6, 7, -6))
		extra.angular_velocity = Vector3(1.2, index, -0.8)
	for tick in 20:
		await physics_frame
	var motion := _wire(writer.capture(host))
	var pose: Transform3D = rig.get_hand_body("left").global_transform
	host.free()

	var game := Team.instantiate()
	root.add_child(game)
	game.get_node("PlayerController").set_physics_process(false)
	var reader := Replica.new()
	reader.setup(game)
	var cues: Array[StringName] = []
	game.get_node("MatchAudio").cue_played.connect(func(cue): cues.append(cue))
	actor = game.actors[1]
	rig = actor.get_node("PhysicalRig")
	hand = rig.get_node("LeftHandGrabber")
	for repeat in 3:
		reader.apply(game, opening)
	_check(rig.raised and hand.held_body is AnimalHead and hand.held_body.species == "frog", "Held animal identity")
	_check(hand.held_body.freeze and hand.held_body.global_position.is_equal_approx(Vector3(2, 4, -1)), "Replica animal is passive")
	_check(actor.get_node("Loadout").get_part("fore_right") == "crab" and actor.get_node("Loadout").get_part("head") == "eagle", "Equipment")
	_check(actor.get_ultra_energy() == 56.0 and is_equal_approx(actor.abilities.active_seconds_remaining(), 0.6), "Ultra and crab timer")
	_check(cues.count(&"ultra") == 1, "Repeated snapshots cannot replay the Ultra release")
	var rune: EnergyRune = game.get_node("RuneSpawner").get_active_runes()[0]
	_check(not rune.is_physics_processing() and rune.global_position == rune_position, "Only host runes may award points")
	var worn: Array = []
	game.king_head.worn.connect(func(id): worn.append(id))
	var effects := []
	actor.abilities.ram_crab.contact_blocked.connect(func(source, target): effects.append(["block", source, target]))
	game.player.abilities.ram_crab.skill_hit.connect(func(source, target, speed): effects.append(["skill", source, target, speed]))
	game.lunge_double_head_drop.connect(func(source, target): effects.append(["double", source, target]))
	var impacts := []
	actor.lunge_hit.connect(func(_source, _target, speed): impacts.append(speed))
	var points := []
	game.match_controller.score_changed.connect(func(id, amount): points.append([id, amount]))
	reader.apply(game, crowned)
	reader.interpolate(0.025)
	_check(actor.global_position.x > position.x - 1.0 and actor.global_position.x < position.x, "Smooth partial movement")
	reader.interpolate(0.05)
	reader.apply(game, crowned)
	_check(worn == [actor.participant_id], "Repeated snapshots cannot replay wear")
	_check(points == [[actor.participant_id, 2]], "One personal credit for two identical score snapshots")
	_check(is_equal_approx(game.match_controller._point_accumulators[actor.participant_id], 0.1), "Personal progress follows the host")
	_check(effects == [["block", game.player, actor], ["skill", game.player, actor, 10.5]] and impacts.is_empty(), "Skill and block replay once without faking a lunge")
	_check(game.king_head.carrier_node == actor and actor.is_carrier and game.king_head.freeze, "Crown ownership")
	_check(game.get_node("AnimalHeadSpawner").count_animal_heads() == 1 and hand.held_body == null, "No duplicated animal on crown")
	_check(game.get_node("RuneSpawner").get_active_runes().is_empty(), "Rune despawns")
	for tick in 15:
		await physics_frame
	_check(game.match_controller.team_scores == scores and scores.teal > 0 and is_equal_approx(game.match_controller.match_time_remaining, clock), "No local score or clock drift")
	_check(actor.global_position.distance_to(position) < 0.01 and rig.get_upper_body().global_position.distance_to(upper) < 0.01, "No local physics drift")
	_check(not game.get_node("BotBrain").is_physics_processing() and not game.is_physics_processing(), "No local BOT or wear simulation")
	var bursts := []
	game.impact_confirmed.connect(func(_source, _target, speed): bursts.append(speed))
	reader.apply(game, dropped)
	reader.apply(game, dropped)
	_check(impacts == [18.0], "Duplicate hit cues suppressed")
	_check(game.has_node("ImpactBurst") and bursts == [18.0], "Replica must render one hit without replaying gameplay")
	_check(actor.abilities.frog.get_child_count() == 1, "Short-lived tongue effect is shown once")
	_check(not actor.is_carrier and game.king_head.carrier_node == null and game.king_head.is_grabbed() and hand.held_body == game.king_head, "Drop and grip")
	_check(game.match_controller._held_participants == [actor.participant_id], "Holder HUD")
	reader.apply(game, motion)
	reader.interpolate(0.1)
	await physics_frame
	_check(impacts == [18.0], "Later frames with repeated hits do not replay impacts")
	_check(effects.size() == 3 and effects.back() == ["double", game.player, actor], "Double drop replays once even with repeated snapshots")
	_check(cues.count(&"cheer") == 1 and cues.count(&"block") == 1, "Replica crowd and guard sound once")
	_check(game.get_node("AnimalHeadSpawner").count_animal_heads() == 8, "All eight heads survive a missed snapshot")
	var hand_pose := rig.get_hand_body("left").global_transform
	_check(hand_pose.origin.distance_to(pose.origin) < 0.01 and hand_pose.basis.y.distance_to(pose.basis.y) < 0.002, "Moving hand physics pose")
	game.free()
	await preload("res://tests/audio_teardown.gd").drain(self)
	for reason in failures:
		push_error(reason)
	print("WORLD REPLICA PASSED" if failures.is_empty() else "WORLD REPLICA FAILED")
	quit(0 if failures.is_empty() else 1)

func _check_room_ids() -> void:
	_check(Wire.valid_payload("ids", [{0: "玩家1", 3: "客人"}], 1), "Allow a partially confirmed roster")
	for invalid in [{0: ""}, {0: "    "}, {0: "a".repeat(11)}, {4: "P5"}, {"1": "P2"}, {0: 1}]:
		_check(not Wire.valid_payload("ids", [invalid], 1), "Reject an invalid ID or seat")
	# Use an unopened transport to exercise the room gate without a network connection.
	var session := root.get_node("OnlineSession")
	session.transport = session.lan
	session.hosting = true
	session.phase = session.Phase.ROOM
	session.seat = 0
	session.seats = [0, 3]
	session._peers[42] = 3
	session.confirm_id(" 玩家1 ")
	session._handle_request(42, Wire.request(Wire.Request.CONFIRM_ID, 0, 1, ["   "]))
	session.start_round()
	_check(session.phase == session.Phase.ROOM and not session.ids_ready(), "An unconfirmed guest blocks launch")
	session._handle_request(42, Wire.request(Wire.Request.CONFIRM_ID, 0, 2, ["小青蛙"]))
	_check(session.ids_ready() and session.player_ids == {0: "玩家1", 3: "小青蛙"}, "Only the assigned seat receives the guest ID")
	session._handle_request(42, Wire.request(Wire.Request.CLEAR_STREAM_ID, 0, 3))
	_check(session.ids_ready(), "A stream disconnect cannot clear an ordinary guest ID")
	session.stream_slots = 1
	session._handle_request(42, Wire.request(Wire.Request.CLEAR_STREAM_ID, 0, 4))
	_check(not session.ids_ready() and session.player_ids == {0: "玩家1"}, "Disconnecting the browser blocks launch")
	session._handle_request(42, Wire.request(Wire.Request.CONFIRM_ID, 0, 5, ["新客人"]))
	_check(session.ids_ready() and session.player_ids[3] == "新客人", "The next browser must confirm its own ID")
	session.phase = session.Phase.PLAYING
	session._handle_request(42, Wire.request(Wire.Request.CONFIRM_ID, 0, 6, ["重连客人"]))
	_check(session.player_ids[3] == "重连客人", "A reconnected browser supplies its own ID during play")
	session.stream_slots = 0
	session._handle_request(42, Wire.request(Wire.Request.CONFIRM_ID, 0, 7, ["改名"]))
	_check(session.player_ids[3] == "重连客人", "Ordinary guests cannot change their ID during play")
	session.phase = session.Phase.ROOM
	session._left(42)
	_check(session.player_ids == {0: "玩家1"}, "A vacated slot cannot hand an ID to the next occupant")
	session.leave()
	_check(session.player_ids.is_empty(), "Leaving clears room IDs")

func _check_lunge(speed: float, host_defends: bool, lost: bool, hit: String, received: String) -> void:
	var host := Team.instantiate()
	root.add_child(host)
	host.bot.is_bot = false
	var attacker: CharacterActor = host.bot if host_defends else host.player
	var target: CharacterActor = host.player if host_defends else host.bot
	var writer := Replica.new()
	host._wear_head(target)
	var before := _wire(writer.capture(host))
	# The reliable drop can reach the client before the next world update.
	var changes := []
	host.king_head.loosened.connect(func(_id): changes.append(_wire(writer.capture(host))))
	target.receive_lunge(attacker, speed)
	var after := _wire(writer.capture(host))
	var expected_id := "" if lost else target.participant_id
	var label := "impact=%s host_defends=%s" % [speed, host_defends]
	_check(host.hud.prompt_label.text == (received if host_defends else hit), label + " host feedback")
	_check(host.match_controller.hits.get(attacker.participant_id) == 1, label + " host credits one hit")
	_check(host.king_head.carrier_id == expected_id and changes.size() == int(lost), label + " host crown")
	host.free()

	var client := Team.instantiate()
	root.add_child(client)
	client.online = root.get_node("OnlineSession")
	client.player = client.bot
	var reader := Replica.new()
	reader.setup(client)
	reader.apply(client, before)
	var hits := []
	var drops := []
	client.impact_confirmed.connect(func(_source, _target, impact): hits.append(impact))
	client.king_head.loosened.connect(func(id): drops.append(id))
	for change in changes:
		reader.apply(client, change)
	reader.apply(client, after)
	print(label, " replica=", client.hud.prompt_label.text)
	_check(client.hud.prompt_label.text == (hit if host_defends else received), label + " replica feedback")
	_check(client.hud._context_feedback_kind == ("knockoff" if lost else "hit"), label + " replica cue")
	client.hud.set_context_feedback("next")
	reader.apply(client, after)
	_check(client.hud.prompt_label.text == "next" and hits == [speed], label + " no replay")
	_check(client.match_controller.hits.is_empty(), label + " no local hit credit")
	_check(client.king_head.carrier_id == expected_id and drops.size() == int(lost), label + " replica crown")
	client.free()
	for invalid in ["unknown", 42]:
		after[11].back()[1] = invalid
		_check(not Wire.valid_payload("state", [0, after], 1), label + " reject invalid outcome")

func _wire(snapshot: Array) -> Array:
	var packet := Wire.message(["state", 1, 1, [0, snapshot]])
	print("World packet ", packet.size(), " bytes")
	_check(packet.size() < 1200, "World update fits in one ordinary datagram")
	var data: Array = Wire.read_message(packet)[3]
	_check(Wire.valid_payload("state", data, 1), "Accept well formed snapshot")
	_check(not Wire.valid_payload("state", [0, []], 1), "Reject truncated snapshot")
	return data[1]

func _check(ok: bool, reason: String) -> void:
	if not ok:
		failures.append(reason)
