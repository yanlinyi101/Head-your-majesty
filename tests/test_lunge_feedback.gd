extends SceneTree

const Team := preload("res://scenes/TeamMain.tscn")
var failures: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	for impact in [5.0, 8.0, 10.0]:
		await _hit(impact)
	await _hit(8.0, true)
	# The audio mixer runs on wall time even when the impact frames are accelerated.
	OS.delay_msec(300)
	await process_frame
	await process_frame
	for failure in failures:
		push_error(failure)
	if failures.is_empty():
		print("LUNGE FEEDBACK PASSED")
	quit(0 if failures.is_empty() else 1)

func _hit(impact: float, split := false) -> void:
	var game := Team.instantiate()
	root.add_child(game)
	await process_frame
	for brain in get_nodes_in_group("bot_brains"):
		brain.set_physics_process(false)
	var attacker: CharacterActor = game.player
	var target: CharacterActor = game.bot
	if split:
		game.local_players.join_device(6, target)
		game.local_players.join_device(7)
		attacker = game.bot
		target = game.player
	var head: HeadSystem = game.king_head
	var drops: Array[String] = []
	var reactions: Array[String] = []
	head.loosened.connect(func(id): drops.append(id))
	game.get_node("SpectatorDirector").reaction_started.connect(func(kind): reactions.append(kind))
	game._wear_head(target)
	if head.state != HeadSystem.State.WORN or target.action_state != CharacterActor.ActionState.STANDING:
		failures.append("Expected a standing carrier before impact")
	target.receive_lunge(attacker, impact)
	var burst := game.get_node_or_null("ImpactBurst") as MeshInstance3D
	if burst == null or burst.material_override.get_shader_parameter("heavy") != (impact >= Tuning.KNOCKOFF_IMPACT_THRESHOLD):
		failures.append("Missing or wrong strength contact burst at %s" % impact)
	var seats: Array = game.local_players.members
	if is_zero_approx(seats[0].source_camera.v_offset):
		failures.append("No camera impulse on contact")
	if split:
		game.local_players._sync_view_cameras()
		if seats[0].view_camera.v_offset * seats[1].view_camera.v_offset >= 0.0 or not is_zero_approx(seats[2].view_camera.v_offset):
			failures.append("Attacker and defender should recoil oppositely without disturbing spectators")
	await process_frame
	await process_frame
	var message: String = game.hud._context_feedback
	if split:
		message = game.local_players.members[1].label.text
	var lost := impact >= 8.0
	var expected := "未掉冠" if not lost else ("倒地掉冠" if impact == 8.0 else "重击")
	print("impact=", impact, " split=", split, " before=STANDING/WORN after=", CharacterActor.ActionState.keys()[target.action_state], "/", HeadSystem.State.keys()[head.state], " attacker=", message, " HUD=", game.hud._context_feedback, " drops=", drops, " reactions=", reactions)
	if target.is_carrier == lost or head.state != (HeadSystem.State.LOOSE if lost else HeadSystem.State.WORN):
		failures.append("Wrong crown state after impact %s" % impact)
	if not message.contains(expected) or (lost and not message.contains("掉冠")):
		failures.append("Attacker feedback disagrees with impact %s" % impact)
	if split and not game.local_players.members[0].label.text.contains("掉冠"):
		failures.append("Defending player must see the loss in their own view")
	if drops.size() != int(lost) or reactions.count("drop") != int(lost):
		failures.append("Wrong number of crown releases or broadcasts")
	if game.has_node("CrownChips") != lost:
		failures.append("Wood chips must follow the actual crown loss")
	await create_timer(0.38).timeout
	if game.has_node("ImpactBurst") or not is_zero_approx(seats[0].source_camera.v_offset):
		failures.append("Impact feedback must expire and restore camera framing")
	game.free()
	await process_frame
