extends SceneTree

const ArenaScene := preload("res://scenes/Arena.tscn")
const CharacterScene := preload("res://scenes/Character.tscn")

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var arena := ArenaScene.instantiate()
	root.add_child(arena)
	var art := arena.get_node("RevolutionSquareArt")
	await _check_platform(art, "EaglePlatformA", Vector3(-9.0, 0.25, 26.0), Vector3(0.32, 0, -1))
	await _check_platform(art, "EaglePlatformB", Vector3(8.8, 0.25, 35.5), Vector3(-0.32, 0, -1))
	for failure in failures:
		push_error(failure)
	if failures.is_empty():
		print("PASS test_eagle_platforms")
	quit(0 if failures.is_empty() else 1)

func _check_platform(art: Node3D, node_name: String, expected: Vector3, flight: Vector3) -> void:
	var platform := art.get_node_or_null(node_name) as StaticBody3D
	if platform == null:
		failures.append("Missing " + node_name)
		return
	if not platform.global_position.is_equal_approx(expected) or not platform.has_node("Visual"):
		failures.append(node_name + " must have its planned location and a visual.")
	for animal in ["cat", "eagle"]:
		var actor := CharacterScene.instantiate() as CharacterActor
		art.add_child(actor)
		var loadout := actor.get_node("Loadout")
		for slot in ["head", "fore_left", "fore_right", "hind_left", "hind_right"]:
			loadout.set_part(slot, animal)
		actor.reset_from_out_of_bounds(platform.to_global(Vector3(0, 1, 7.0)))
		for frame in 20:
			await physics_frame
		actor.set_move_direction(-platform.global_basis.z)
		var climbed := false
		for frame in 160:
			await physics_frame
			if platform.to_local(actor.global_position).z < 0.45:
				climbed = actor.is_on_floor() and actor.global_position.y > expected.y + 2.6
				break
		if not climbed:
			failures.append("%s: %s could not walk onto the deck (%s)." % [node_name, animal, actor.global_position])
		elif animal == "eagle":
			await _measure_glide(platform, actor, flight.normalized(), false)
			actor.reset_from_out_of_bounds(platform.to_global(Vector3(0, 3.8, 0)))
			for frame in 24:
				await physics_frame
			await _measure_glide(platform, actor, flight.normalized(), true)
		actor.queue_free()
		await process_frame

func _measure_glide(platform: StaticBody3D, actor: CharacterActor, flight: Vector3, jump: bool) -> void:
	actor.set_move_direction(flight)
	actor.set_jump_held(true)
	if jump:
		actor.request_jump()
	var launch_type := "jump" if jump else "walk-off"
	var left_deck := false
	var spread_wings := false
	var start := Vector3.ZERO
	for frame in 260:
		await physics_frame
		if not actor.is_on_floor():
			if not left_deck:
				left_deck = true
				start = actor.global_position
			spread_wings = spread_wings or actor.get_node("PhysicalRig").gliding
		elif left_deck:
			var finish := actor.global_position
			var distance := Vector2(finish.x - start.x, finish.z - start.z).length()
			print("%s %s glide %.2f m | launch %s | landing %s" % [platform.name, launch_type, distance, start, finish])
			if not spread_wings or distance < 4.0:
				failures.append("%s %s did not provide a usable glide." % [platform.name, launch_type])
			return
	failures.append(str(platform.name) + " glide did not land within the measurement window.")
