extends SceneTree

const TeamScene := preload("res://scenes/TeamMain.tscn")
var failures: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var game := TeamScene.instantiate()
	root.add_child(game)
	current_scene = game
	var spawner := game.get_node("AnimalHeadSpawner")
	# Seed 10 yields all five registered species across the first eight real drops.
	spawner._random.seed = 10
	for brain in get_nodes_in_group("bot_brains"):
		brain.set_physics_process(false)
	for actor: CharacterActor in game.actors:
		_check(actor.get_node("Loadout").get_parts().values().all(func(part): return part == ""), "Each seat opens headless, on wood limbs")
		_check(not actor.has_node("TeamLabel") and not actor.has_node("TeamRing"), "Team identity is on the uniform")
	_check(spawner.count_animal_heads() == 0, "Opening animal count")
	var times: Array[float] = []
	var species := {}
	var levels := {}
	for frame in 3000:
		await physics_frame
		var heads := get_nodes_in_group("animal_heads")
		if heads.size() == times.size():
			continue
		var elapsed := float(MatchController.Tuning.MATCH_SECONDS) - float(game.match_controller.match_time_remaining)
		var animal := heads.back() as AnimalHead
		var pos := animal.drop_origin
		var surface: Vector3 = pos - Vector3.UP * spawner.DROP_HEIGHT
		species[animal.species] = true
		levels[snappedf(surface.y, 0.01)] = true
		_check(absf(pos.x) < 14 and pos.z > -14 and pos.z < 38, "Release point inside playable bounds")
		_check(animal.get_node("Visual").mesh != null and animal.get_node("CollisionShape3D").shape is ConvexPolygonShape3D, "Falling item has animal mesh and fitted collision")
		_check(animal.species in CharacterLoadout.SPECIES, "Falling item uses a registered species")
		if times.is_empty():
			_check(absf(elapsed - 5.0) <= 0.05, "First head at five seconds")
			game.get_node("AssemblyPanel").open_panel()
			var paused_time: float = game.match_controller.match_time_remaining
			for tick in 370:
				await physics_frame
			_check(paused and game.match_controller.match_time_remaining == paused_time and spawner.count_animal_heads() == 1, "F6 pauses the clock and drops")
			game.get_node("AssemblyPanel").close_panel()
		else:
			_check(elapsed - times.back() >= 2.98 and elapsed - times.back() <= 6.05, "Three to six seconds between drops")
		times.append(elapsed)
		if times.size() == 8:
			break
	print("ROUND DROPS seconds=", times, " species=", species.keys(), " floor elevations=", levels.keys())
	_check(times.size() == 8 and species.size() >= 3 and levels.size() == 2, "Multiple registered species and both platform levels sampled")
	var source_visual: Node = game.player.get_node("CatVisual")
	for candidate in CharacterLoadout.SPECIES:
		_check(source_visual.call("get_head_mesh_for_species", candidate) != null, "All five registered head meshes are available to the drop spawner: " + candidate)
	if times.size() == 8:
		await _exercise_cap(game, spawner)
	game.match_controller.finish_match()
	var before := spawner.get_child_count()
	await physics_frame
	await physics_frame
	_check(not spawner.is_physics_processing() and spawner.get_child_count() == before, "Settlement stops drops")
	var curtain: AudioStreamPlayer = game.get_node("MatchAudio")._players[&"curtain"]
	if curtain.playing:
		await curtain.finished
	game.queue_free()
	await game.tree_exited
	await process_frame
	for reason in failures:
		push_error(reason)
	print("ROUND ANIMAL HEADS PASSED" if failures.is_empty() else "ROUND ANIMAL HEADS FAILED")
	quit(0 if failures.is_empty() else 1)

func _exercise_cap(game: Node, spawner: Node) -> void:
	var actor: CharacterActor = game.player
	var rig: PhysicalRig = actor.get_node("PhysicalRig")
	var hand: HandGrabber = rig.get_node("LeftHandGrabber")
	var panel := game.get_node("AssemblyPanel")
	panel.open_panel()
	var head_option: OptionButton
	for option in panel.find_children("*", "OptionButton", true, false):
		if option.get_meta("slot") == "head":
			head_option = option
	_check(head_option.is_item_disabled(1) and head_option.is_item_disabled(2), "F6 cannot add a ninth head through the dropdown")
	panel._set_all_parts("cat")
	panel.close_panel()
	_check(actor.get_node("Loadout").get_part("head") == "" and actor.get_node("Loadout").get_part("fore_left") == "cat", "F6 preset respects head capacity and equips limbs")
	# Replacing hands releases their grip until the next unpressed input tick.
	await physics_frame
	await physics_frame
	var animal := get_nodes_in_group("animal_heads")[0] as AnimalHead
	_check(animal.global_position.y < animal.drop_origin.y - 1.0, "A naturally spawned head actually falls")
	animal.global_position = rig.get_hand_position("left")
	var picked_up := hand.grab(animal)
	_check(picked_up, "Pickup at the palm failed (input_active=%s, release_required=%s, can_interact=%s, candidate_valid=%s)" % [
		game.get_node("PlayerController").input_active, hand._blocked_until_release, actor.can_interact(), hand._is_valid_candidate(animal)])
	_check(spawner.count_animal_heads() == 8, "A held head counts once")
	var bot_rig := game.get_node("Bot/PhysicalRig") as PhysicalRig
	var bot_brain := game.get_node("BotBrain")
	animal.global_position = bot_rig.get_hand_position("left")
	bot_brain._try_nearby_animal_head()
	_check(hand.is_holding(animal), "BOT cannot take another player's held animal head")
	var worn_species := animal.species
	animal.global_position = rig.get_crown_position()
	game._physics_process(0.0)
	_check(actor.get_node("Loadout").get_part("head") == worn_species and hand.held_body == null, "Grab and lift equips the dropped head")
	_check(spawner.count_animal_heads() == 8, "Worn and loose total remains eight on the equip frame")
	panel.open_panel()
	var replacement := 1 if worn_species == "eagle" else 2
	panel._on_part_selected(replacement, "head", head_option)
	_check(not head_option.is_item_disabled(replacement) and actor.get_node("Loadout").get_part("head") != worn_species and spawner.count_animal_heads() == 8, "F6 can exchange a worn head at capacity")
	panel.close_panel()
	await process_frame
	game.match_controller.advance_match_time(7.0)
	await physics_frame
	await physics_frame
	_check(spawner.count_animal_heads() == 8 and get_nodes_in_group("animal_heads").size() == 7, "Seven loose plus one worn blocks the next drop")
	game._wear_head(actor)
	_check(actor.is_carrier and spawner.count_animal_heads() == 8, "Crowning returns the worn head without changing the total")
	var lost := get_nodes_in_group("animal_heads")[0] as AnimalHead
	lost.global_position.y = -100
	game._recover_out_of_bounds()
	_check(lost.global_position.distance_to(lost.drop_origin) < 0.01 and spawner.count_animal_heads() == 8, "A rescued head occupies the same slot")
	lost.queue_free()
	await process_frame
	game.match_controller.advance_match_time(7.0)
	await physics_frame
	await physics_frame
	_check(spawner.count_animal_heads() == 8, "A free slot is replenished at the next scheduled drop")
	var nearby := get_nodes_in_group("animal_heads").back() as AnimalHead
	nearby.global_position = bot_rig.get_hand_position("left")
	bot_brain._try_nearby_animal_head()
	_check(nearby.is_queued_for_deletion() and game.get_node("Bot/Loadout").get_part("head") == nearby.species and spawner.count_animal_heads() == 8, "BOT can wear an unclaimed animal head within hand reach")

func _check(valid: bool, message: String) -> void:
	if not valid:
		failures.append(message)
