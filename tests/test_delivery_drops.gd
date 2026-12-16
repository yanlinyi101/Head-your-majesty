extends SceneTree

var failures: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	change_scene_to_file("res://scenes/HeadDelivery.tscn")
	await scene_changed
	var game := current_scene
	var supplies := game.get_node("AnimalHeadSpawner")
	var desk := game.get_node("RoundObjective")
	supplies._random.seed = 20261208
	seed(20261208)
	desk.set_physics_process(false)
	for brain in get_nodes_in_group("bot_brains"):
		brain.set_physics_process(false)
	await physics_frame
	var seen := {}
	var bounds := Rect2()
	var upper := 0
	var lower := 0
	var minimum_spacing := INF
	for wave in 4:
		# Keep half the previous wave on the ground while replenishing the rest.
		if wave > 0:
			var previous := get_nodes_in_group("animal_heads")
			for index in 4:
				previous[index].free()
		desk._restock()
		var stock := get_nodes_in_group("animal_heads")
		if stock.size() != 8:
			push_error("Expected eight parcels in wave %d, found %d" % [wave, stock.size()])
			quit(1)
			return
		var fresh: Array[AnimalHead] = []
		for head: AnimalHead in stock:
			if seen.has(head.get_instance_id()):
				continue
			fresh.append(head)
			seen[head.get_instance_id()] = true
			for other: AnimalHead in stock:
				if other != head:
					var offset := head.global_position - other.global_position
					minimum_spacing = minf(minimum_spacing, Vector2(offset.x, offset.z).length())
		for frame in 150:
			await physics_frame
		for head in fresh:
			var landed := head.global_position
			var ground := PhysicsRayQueryParameters3D.create(landed, landed + Vector3.DOWN * 2.0, 1, [head.get_rid()])
			var hit := head.get_world_3d().direct_space_state.intersect_ray(ground)
			if hit.is_empty() or hit.collider not in [game.get_node("Arena/CentralPlatform"), game.get_node("Arena/LowerPlatform")]:
				failures.append("Head did not land on a playable deck at %s" % landed)
				continue
			var xz := Vector2(landed.x, landed.z)
			bounds = Rect2(xz, Vector2.ZERO) if upper + lower == 0 else bounds.expand(xz)
			if hit.collider == game.get_node("Arena/CentralPlatform"):
				upper += 1
			else:
				lower += 1
	if upper + lower != 20 or upper < 3 or lower < 3 or bounds.size.x < 16.0 or bounds.size.y < 32.0 or minimum_spacing < desk.SUPPLY_MIN_SEPARATION - 0.01:
		failures.append("Expected 20 scattered landings across both decks")

	# Four worn and four claimed parcels exhaust the supply. A held matching
	# head remains a valid order even though it cannot score until worn.
	for head: AnimalHead in get_nodes_in_group("animal_heads"):
		head.free()
	var claimed: Array[AnimalHead] = []
	for actor: CharacterActor in game.actors:
		actor.get_node("Loadout").set_part("head", "cat")
		var held: AnimalHead = supplies.spawn_at("eagle", actor.global_position + Vector3.UP)
		held.set_meta("talon_holder", actor)
		claimed.append(held)
	for order in ["eagle", "cat", "frog"]:
		desk.requested_species = order
		desk._restock()
		if supplies.count_animal_heads() != 8 or desk.requested_species not in ["cat", "eagle"]:
			failures.append("A full claimed inventory needs an existing target and exactly eight heads")
		if order != "frog" and desk.requested_species != order:
			failures.append("Holding or wearing the last matching parcel must preserve the order")
	for head in claimed:
		if not is_instance_valid(head) or head.is_queued_for_deletion() or not head.is_claimed():
			failures.append("A claimed parcel was replaced")
	game.queue_free()
	await game.tree_exited
	for frame in 20:
		await process_frame
		OS.delay_msec(12)
	for reason in failures:
		push_error(reason)
	if failures.is_empty():
		print("DELIVERY SUPPLY PASSED: 8 opening, 3 half-stock refills, 20 landings; upper=", upper, " lower=", lower, " span=",bounds.size, " minimum spacing=",minimum_spacing,"; 4 worn + 4 claimed; full-stock order fallback")
	quit(0 if failures.is_empty() else 1)
