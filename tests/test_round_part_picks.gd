extends SceneTree

const TeamScene := preload("res://scenes/TeamMain.tscn")
const CaptureDir := "res://artifacts/part-picks-2026-11-27"
var failures: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	root.size = Vector2i(1280, 720)
	root.gui_disable_input = false
	var game := TeamScene.instantiate()
	root.add_child(game)
	current_scene = game
	var picks = game.get_node("PartPicks")
	var clock = game.match_controller
	clock.set_process(false)
	for brain in get_nodes_in_group("bot_brains"):
		brain.set_physics_process(false)
	await process_frame
	_check(picks.pending == {"player": 1, "bot_1": 1, "ally_1": 1, "bot_2": 1}, "Each seat receives one pair at the start.")
	_check(picks.panel._entries.size() == 1 and not paused, "Only the keyboard player's choices appear during solo play.")
	_check(picks.panel._root.get_child_count() == 1, "The keyboard player's card strip is mounted.")
	_check_cards(picks, game.player)
	_check_all_pair_kinds(picks, game.player)
	await _capture("opening")
	for device in 3:
		_pad(device, JOY_BUTTON_START)
	_check(game.local_players.members.size() == 4 and picks.panel._entries.size() == 4, "All four players can join and see their opening choices.")
	_check(picks.panel._root.get_child_count() == 4, "Every local view actually renders its own choices.")
	await _capture("four-players")
	var previous: Array = picks.offers.player.duplicate(true)
	_pad(87, JOY_BUTTON_DPAD_LEFT)
	_check(picks.pending.player == 1, "An unregistered pad cannot pick.")
	var index := _new_pair_index(picks.offers.ally_1)
	var p2_card: Dictionary = picks.offers.ally_1[index]
	var cues: Array[StringName] = []
	game.get_node("MatchAudio").cue_played.connect(func(cue): cues.append(cue))
	_pad(0, [JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_RIGHT][index])
	_check(cues.count(&"equip") == 1, "An equipped pair should make one snap for both limbs.")
	_check(not picks.pending.has("ally_1") and picks.pending.player == 1 and picks.pending.bot_1 == 1, "A pad spends only its own opportunity.")
	_check_pair(game.get_node("ally_1"), p2_card)
	_check(picks.offers.player == previous, "Another seat cannot change the keyboard player's cards.")
	_key(KEY_1, true)
	_check(picks.pending.player == 1, "Keyboard auto-repeat does not spend a pick.")
	_pad(2, JOY_BUTTON_DPAD_LEFT)
	game.local_players.controllers_by_device[1].pad_profile = "joycon"
	picks._sync_seats()
	_pad(1, JOY_BUTTON_A)
	_check(picks.pending.bot_1 == 1, "Single Joy-Con gameplay buttons alone do not spend a card.")
	_pad_state(1, JOY_BUTTON_START, true)
	_pad(1, JOY_BUTTON_B)
	_pad_state(1, JOY_BUTTON_START, false)
	_check(not picks.pending.has("bot_1"), "The Joy-Con modifier and a face button select its pair.")
	_check(picks.pending.size() == 1 and game.event_log.count("part_picked") == 3, "Three local seats have independently spent one opening opportunity.")
	clock.advance_match_time(59.99)
	_check(picks.pending.size() == 1 and picks.pending.player == 1, "No early 1:00 offer.")
	clock.advance_match_time(0.01)
	_check(picks.pending.size() == 4 and picks.pending.player == 2 and picks.offers.player == previous, "1:00 grants everyone a pair, preserving the unspent opening hand.")
	clock.advance_match_time(60.0)
	_check(picks.pending.player == 2 and picks.offers.player == previous and picks.pending.ally_1 == 1, "There is no 2:00 grant or reroll.")
	game.local_players.leave_device(1)
	_check(not picks.pending.has("bot_1") and picks.pending.player == 2, "A BOT inherited and spent the disconnected player's pending picks.")
	var count_before: int = game.event_log.count("part_picked")
	_check(game.local_players.join_device(1), "The disconnected device can rejoin.")
	_check(not picks.pending.has("bot_1") and game.event_log.count("part_picked") == count_before, "Rejoining cannot grant extra picks.")
	_key(KEY_F6)
	_key(KEY_2)
	_check(paused and picks.pending.player == 2 and not picks.panel.visible, "F6 hides the cards and owns inputs while paused.")
	_check_pair_icons(game.get_node("AssemblyPanel"))
	_key(KEY_F6)
	_check(not paused and picks.panel.visible, "Returning to play restores the pending choices.")
	_key(KEY_F8)
	_key(KEY_1)
	_check(paused and not picks.panel.visible and picks.pending.player == 2, "F8 settings takes priority over selection.")
	_key(KEY_F8)
	game.king_head.attach_to_carrier("player", game.player)
	await process_frame
	_check_cards(picks, game.player)
	index = _new_pair_index(picks.offers.player)
	var selected: Dictionary = picks.offers.player[index]
	_key([KEY_1, KEY_2, KEY_3][index])
	_check_pair(game.player, selected)
	_check(game.player.is_carrier and picks.pending.player == 1, "Wearing the crown still permits a limb pick without losing it.")
	for id: String in ["player", "bot_1", "bot_2", "ally_1"]:
		_check(_granted(game, id) == 2, "A full round grants exactly two pairs to " + id)
	clock.advance_match_time(60.0)
	_key(KEY_1)
	_check(clock._finished and picks.pending.is_empty() and picks.panel._entries.is_empty(), "Settlement expires all unspent opportunities.")
	print("Full round: four seats x two pair grants; 2:00 silent, queued opportunity, local rejoin and crown verified.")
	_key(KEY_F5)
	await scene_changed
	game = current_scene
	picks = game.get_node("PartPicks")
	clock = game.match_controller
	clock.set_process(false)
	_check(picks.pending.player == 1 and game.local_players.members.size() == 4, "F5 should refresh the round and preserve its local seats.")
	for device in 3:
		_check(game.local_players.controllers_by_device.has(device), "The reloaded round should restore pad %d." % device)
		game.local_players.leave_device(device)
	_check(game.local_players.members.size() == 1, "After three pads leave, their actors should be available to the BOTs.")
	for brain in get_nodes_in_group("bot_brains"):
		brain.set_physics_process(false)
	# The opening draw has already been checked. Use a known skill for this physical glide check.
	var early_card := {"limbs": "fore", "species": "eagle", "current": false}
	picks.offers.player[0] = early_card
	picks._sync_seats()
	_key(KEY_1)
	for frame in 195:
		await physics_frame
	_check_pair(game.player, early_card)
	_check(game.event_log.count("part_picked") == 4, "Three unclaimed BOTs choose their opening pairs even without human input.")
	var visual: Node = game.player.get_node("CatVisual")
	var prefix := "Eagle_Front_" if early_card.limbs == "fore" else "Eagle_Hind_"
	for side: String in ["L", "R"]:
		var mesh: MeshInstance3D = visual.find_child(prefix + side, true, false)
		_check(mesh.is_visible_in_tree() == (early_card.species == "eagle"), "The chosen pair updates the visible mesh on " + side)
	await _exercise_skill(game, early_card)
	game.king_head.attach_to_carrier("player", game.player)
	clock.advance_match_time(90.0)
	_check(clock._finished and clock.team_scores.coral == 90 and is_equal_approx(clock.match_time_remaining, 90.0), "A wearer actually wins the team round at 1:30.")
	for actor: CharacterActor in game.actors:
		_check(_granted(game, actor.participant_id) == 2, "The 1:30 finish grants two pairs to " + actor.participant_id)
	_check(game.event_log.count("part_picked") == 7, "All three BOTs picked both rewards; the human took one.")
	_check(picks.panel._entries.is_empty() and picks.pending.is_empty(), "Early settlement closes cards.")
	print("Early win: 90 legitimacy at 1:30, two pairs offered per participant; unspent opportunities expired.")
	_key(KEY_F7)
	await scene_changed
	_check(current_scene.practice_mode and not current_scene.has_node("PartPicks"), "F7 practice stays available for free assembly.")
	current_scene.free()
	await preload("res://tests/audio_teardown.gd").drain(self)
	if failures.is_empty():
		print("ROUND PART PICKS PASSED")
	else:
		for failure in failures:
			push_error(failure)
	quit(0 if failures.is_empty() else 1)

func _granted(game: Node, id: String) -> int:
	var total := 0
	for event: Dictionary in game.event_log.events:
		if event.type == "part_pick_granted" and event.participant == id:
			total += int(event.count)
	return total

func _check_cards(picks: Node, actor: CharacterActor) -> void:
	var unique := []
	var cards: Array = picks.offers[actor.participant_id]
	_check(cards.size() == 3, "Each offer has three choices.")
	for card: Dictionary in cards:
		_check(card.limbs in ["fore", "hind"] and card.species in CharacterLoadout.SPECIES, "A card equips two limbs, never a head.")
		_check(card not in unique, "Offered pairs are distinct.")
		unique.append(card)

func _check_all_pair_kinds(picks: Node, actor: CharacterActor) -> void:
	var seen := {}
	for _attempt in 40:
		for card: Dictionary in picks._cards_for(actor):
			seen[card.species + ":" + card.limbs] = true
	for species in CharacterLoadout.SPECIES:
		_check(seen.has(species + ":fore") and seen.has(species + ":hind"), "Pair pool exposes both %s limb cards" % species)

func _check_pair_icons(panel: Node) -> void:
	var regions := []
	for option: OptionButton in panel.find_children("*", "OptionButton", true, false):
		for i in range(1, option.item_count):
			var icon := option.get_item_icon(i)
			_check(icon != null, "Every animal option has an icon.")
			if option.get_meta("slot") != "head" and icon is AtlasTexture:
				var bounds := Rect2(Vector2.ZERO, icon.atlas.get_size())
				_check(bounds.encloses(icon.region) and icon.region.has_area(), "The limb illustration lies inside its atlas.")
				if icon.region not in regions:
					regions.append(icon.region)
	_check(regions.size() == 10, "Each of the five animals has different front and hind limb art.")

func _new_pair_index(cards: Array) -> int:
	for i in cards.size():
		if not cards[i].get("current", false):
			return i
	return 0

func _check_pair(actor: CharacterActor, card: Dictionary) -> void:
	var loadout := actor.get_node("Loadout") as CharacterLoadout
	_check(loadout.get_part(card.limbs + "_left") == card.species and loadout.get_part(card.limbs + "_right") == card.species, "One choice equips both sides on " + actor.participant_id)

func _exercise_skill(game: Node, card: Dictionary) -> void:
	var player: CharacterActor = game.player
	var rig: PhysicalRig = player.get_node("PhysicalRig")
	player.global_position = Vector3(-2, 13, 3)
	player.velocity = Vector3.DOWN * 3.0
	rig.reset_pose()
	for frame in 3:
		await physics_frame
	if card.limbs == "fore":
		Input.action_press("jump")
		for frame in 12:
			await physics_frame
		var glide_speed := -1.5 + player.get_gravity().y * player.get_physics_process_delta_time()
		_check(rig.gliding and is_equal_approx(player.velocity.y, glide_speed), "One selection enables the ordinary two-wing glide at the expected falling speed.")
		Input.action_release("jump")
		print("Wing selection: gliding=%s, vertical velocity=%.3f" % [rig.gliding, player.velocity.y])
	else:
		var foot: RigidBody3D = rig.get_node("LeftLeg")
		game.king_head.reset_to_drop()
		game.king_head.mark_landed()
		game.king_head.global_position = foot.global_transform * Vector3(0, -0.4, 0) + Vector3.DOWN * 0.25
		_key(KEY_F)
		var grabbed: bool = player.abilities.head_abilities.held_head == game.king_head
		_check(grabbed, "One selection enables the ordinary airborne talon grab.")
		player.abilities.head_abilities.release_carry()
		print("Talon selection: caught the loose king head=%s" % grabbed)

func _key(code: Key, echo := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.echo = echo
	event.pressed = true
	root.push_input(event, true)
	event.pressed = false
	event.echo = false
	root.push_input(event, true)

func _pad(device: int, button: JoyButton) -> void:
	_pad_state(device, button, true)
	_pad_state(device, button, false)

func _pad_state(device: int, button: JoyButton, pressed: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.device = device
	event.button_index = button
	event.pressed = pressed
	root.push_input(event, true)

func _capture(label: String) -> void:
	if "--capture" in OS.get_cmdline_user_args():
		await process_frame
		await RenderingServer.frame_post_draw
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CaptureDir))
		_check(root.get_texture().get_image().save_png(CaptureDir + "/" + label + ".png") == OK, "Saved " + label)

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)
