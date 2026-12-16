extends SceneTree

const TEAM := preload("res://scenes/TeamMain.tscn")
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var game := TEAM.instantiate()
	root.add_child(game)
	await process_frame
	var viewer: CharacterActor = game.player
	var first: CharacterActor = game.bot
	var other: CharacterActor = game.get_node("bot_2")
	var ally: CharacterActor = game.get_node("ally_1")
	var overlay = game.local_players.members[0].overlay
	var strip = game.hud.get_node("Root/BroadcastScore")
	_check(strip.status.contains("国王头"), "Opening must identify the unclaimed crown before anyone grabs it")
	game.hud.set_team_scores({"coral": 42, "teal": 39})
	game.hud.set_time(78.0)
	_check(strip.is_visible_in_tree() and strip.left_score == 42 and strip.right_score == 39
		and strip.clock == "01:18", "The live strip must display the match scores and clock")
	_check(overlay.is_visible_in_tree() and overlay._actor == viewer and not game.hud.ability_card.is_visible_in_tree()
		and not game.hud.get_node("Root/TopBar").is_visible_in_tree(), "Each local view should have one visible HUD")
	ally.abilities.state.stored_species = "eagle"
	_check(overlay._choose_opponent() == null, "An allied or uncharged Ultra must never appear as a threat")
	other.abilities.state.stored_species = "frog"
	overlay._process(0.0)
	first.abilities.state.stored_species = "crab"
	_check(overlay._choose_opponent() == other, "Equal-priority stored Ultras must keep the same opponent")
	first.abilities.state.release()
	first.abilities.ram_crab._lift_remaining = 0.20
	overlay._process(0.0)
	_check(overlay._choose_opponent() == first, "An active threat must take priority over a stored one")
	_check(is_equal_approx(overlay._remaining_fraction(first), 0.5), "Crab uses its actual lift timer and 0.4 s limit")
	viewer.set_meta(&"ultra_wheel_visible", 1)
	_check(not overlay._personal_visible(), "The private card must give way until the complete wheel has gone")
	overlay.pulse_selection()
	overlay._process(0.1)
	_check(overlay._pulse_left > 0.0, "An early release should continue the same landing feedback")
	viewer.remove_meta(&"ultra_wheel_visible")
	_check(overlay._personal_visible(), "The private indicator must return when the wheel clears")
	overlay._process(0.5)
	_check(is_zero_approx(overlay._pulse_left), "Scale and highlight must restore after the card reappears")
	viewer.set_meta(&"ultra_wheel_visible", 1)
	overlay.pulse_selection()
	overlay._process(1.1)
	viewer.remove_meta(&"ultra_wheel_visible")
	_check(is_zero_approx(overlay._pulse_left), "A normal wheel dismissal must not trigger a second pulse")
	first.abilities.state.end_active_effect()
	first.abilities.ram_crab.reset()
	game.local_players.join_device(10)
	game.local_players.join_device(11)
	game._wear_head(first)
	game._sync_held_head_participants()
	print("Public score after crown: ", strip.status, " wearer=", game.king_head.carrier_id)
	_check(game.king_head.carrier_node == first, "Fixture must wear the crown")
	_check(strip.status.contains("青绿队 P3 戴冠"), "The shared scoreboard must name the team and current seat, not a relative opponent")
	_check(strip.get("target") == "先到 90", "Crown target must remain on the live strip")
	game.local_players.leave_device(10)
	print("Pad left: ", strip.status)
	_check(strip.status.contains("青绿队 P2 戴冠"), "A live crown must be renumbered when an earlier pad leaves")
	game.local_players.join_device(12, ally)
	game.local_players.leave_device(11)
	_check(strip.status.contains("青绿队 P3 戴冠"), "Controller-to-BOT handoff must refresh the live seat")
	game.local_players.join_device(13, other)
	print("A pad claimed the other teal player: ", strip.status)
	_check(strip.status.contains("青绿队 P4 戴冠"), "A different actor taking seat three must renumber the bot wearer")
	game.king_head.detach_from_carrier(Vector3.ZERO)
	var hand = viewer.get_node("PhysicalRig/LeftHandGrabber")
	var second = ally.get_node("PhysicalRig/LeftHandGrabber")
	hand.held_body = game.king_head
	game._sync_held_head_participants()
	game.match_controller._hold_stability_time = 0.5
	game._sync_held_head_participants()
	print("Solo hold: ", strip.status)
	_check(strip.status.contains("珊瑚队 P1") and strip.status.contains("半速"), "Solo hold must identify the half-speed scoring seat")
	viewer.abilities.state.active_species = "cat"
	game._sync_held_head_participants()
	_check(strip.status.contains("暂停") and not strip.status.contains("半速"), "An active Ultra holder cannot score")
	viewer.abilities.state.end_active_effect()
	second.held_body = game.king_head
	game._sync_held_head_participants()
	print("Joint hold: ", strip.status)
	_check(strip.status.contains("争持") and strip.status.contains("暂停") and not strip.status.contains("P1"), "Joint hold pauses scoring for both players")
	hand.held_body = null
	second.held_body = null
	game.free()
	for scene in ["RoyalPhoto", "HeadDelivery", "RoyalBowling"]:
		var prelim: Node = load("res://scenes/%s.tscn" % scene).instantiate()
		root.add_child(prelim)
		await process_frame
		_check(prelim.hud.get_node("Root/BroadcastScore").get("target") == "", scene + " should never display the crown target")
		prelim.free()
	OS.delay_msec(400)
	await process_frame
	if failures.is_empty():
		print("PASS test_tv_player_overlay")
	for message in failures:
		push_error(message)
	quit(0 if failures.is_empty() else 1)

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)
