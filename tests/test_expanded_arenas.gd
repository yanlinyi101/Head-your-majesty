extends SceneTree

const ArenaScene: PackedScene = preload("res://scenes/Arena.tscn")
const TeamScene: PackedScene = preload("res://scenes/TeamMain.tscn")
const PracticeArenaScene: PackedScene = preload("res://scenes/AbilityTestArena.tscn")
const PracticeScene: PackedScene = preload("res://scenes/AbilityPlaytest.tscn")

var failures: Array[String] = []

func _initialize() -> void:
	await _check_match_platform_dimensions()
	await _check_practice_floor_and_markers()
	await _check_team_spawns_and_runes()
	await _check_ramp_traversal_both_directions()
	await _check_front_edge_recovery()
	await _check_front_edge_knockout()
	if failures.is_empty():
		print("EXPANDED ARENA TESTS PASSED")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)

func _check_match_platform_dimensions() -> void:
	var arena: Node3D = ArenaScene.instantiate()
	root.add_child(arena)
	await physics_frame
	var central := arena.get_node("CentralPlatform")
	var lower := arena.get_node("LowerPlatform")
	var central_mesh := central.get_node("MeshInstance3D").mesh as BoxMesh
	var lower_mesh := lower.get_node("MeshInstance3D").mesh as BoxMesh
	var central_shape := central.get_node("CollisionShape3D").shape as BoxShape3D
	var lower_shape := lower.get_node("CollisionShape3D").shape as BoxShape3D
	if central_mesh.size.x != 30.0 or central_mesh.size.z != 30.0 or central_shape.size.x != 30.0 or central_shape.size.z != 30.0:
		failures.append("Team/Main central platform visual and collision floor should each be 30x30.")
	if lower_mesh.size.x != 30.0 or lower_mesh.size.z != 30.0 or lower_shape.size.x != 30.0 or lower_shape.size.z != 30.0:
		failures.append("Team/Main lower platform visual and collision floor should each be 30x30.")
	if not _unit_scale(central) or not _unit_scale(lower) or not _unit_scale(arena):
		failures.append("Arena floor bodies and root should use unit scale.")
	var ground_x := _raycast(arena, Vector3(14.5, 5.0, 0.0), Vector3(14.5, -2.0, 0.0))
	var void_x := _raycast(arena, Vector3(15.5, 5.0, 0.0), Vector3(15.5, -2.0, 0.0))
	var lower_ground_x := _raycast(arena, Vector3(14.5, 5.0, 24.0), Vector3(14.5, -2.0, 24.0))
	var lower_void_x := _raycast(arena, Vector3(15.5, 5.0, 24.0), Vector3(15.5, -2.0, 24.0))
	if ground_x.is_empty() or void_x.has("collider") or lower_ground_x.is_empty() or lower_void_x.has("collider"):
		failures.append("Expanded match floor should collide at x=14.5 and leave void beyond x=15.")
	if not is_equal_approx(float(lower.position.z), 24.0):
		failures.append("Lower match platform should remain centered at z=24.")
	for ramp_name in ["RampA", "RampCenter", "RampB"]:
		var ramp := arena.get_node_or_null(ramp_name) as StaticBody3D
		if ramp == null:
			failures.append("Arena needs a walkable ramp at %s." % ramp_name)
			continue
		var ramp_shape := ramp.get_node("CollisionShape3D").shape as BoxShape3D
		var ramp_mesh := ramp.get_node("MeshInstance3D").mesh as BoxMesh
		var half_length := ramp_shape.size.z * 0.5
		var half_thickness := ramp_shape.size.y * 0.5
		var high_end: Vector3 = ramp.global_transform * Vector3(0.0, half_thickness, -half_length)
		var low_end: Vector3 = ramp.global_transform * Vector3(0.0, half_thickness, half_length)
		if ramp_mesh.size != ramp_shape.size or ramp.rotation.x <= 0.0 or not _unit_scale(ramp):
			failures.append("Arena ramp %s should use the same dimensions for its mesh and collider." % ramp_name)
		if absf(high_end.y - 1.45) > 0.01 or absf(high_end.z - 15.0) > 0.01 or absf(low_end.y - 0.25) > 0.01:
			failures.append("Arena ramp %s top should meet the central and lower platform surfaces without a lip." % ramp_name)
		var high_seam := _raycast(arena, high_end + Vector3.UP, high_end - Vector3.UP)
		var low_seam := _raycast(arena, low_end + Vector3.UP, low_end - Vector3.UP)
		if high_seam.is_empty() or absf(high_seam.position.y - 1.45) > 0.02 or low_seam.is_empty() or absf(low_seam.position.y - 0.25) > 0.02:
			failures.append("Arena ramp %s should have collision seams aligned at both platform surfaces." % ramp_name)
	for x in [-1, 1]:
		for z in [-12.0, 0.0, 14.0, 16.0, 24.0, 38.0]:
			_expect_wall(arena, Vector3(14.0 * x, 2.0, z), Vector3(16.0 * x, 2.0, z))
		_expect_wall(arena, Vector3(14.0 * x, 12.0, 24.0), Vector3(16.0 * x, 12.0, 24.0))
		_expect_wall(arena, Vector3(10.0 * x, 1.0, 38.0), Vector3(10.0 * x, 1.0, 40.0))
		_expect_wall(arena, Vector3(10.0 * x, 12.0, 38.0), Vector3(10.0 * x, 12.0, 40.0))
		_expect_wall(arena, Vector3(5.0 * x, 1.0, 41.0), Vector3(7.0 * x, 1.0, 41.0))
		_expect_wall(arena, Vector3(5.0 * x, 12.0, 41.0), Vector3(7.0 * x, 12.0, 41.0))
		_expect_wall(arena, Vector3(6.0 * x, 2.3, -6.0), Vector3(6.0 * x, 2.3, -9.0))
	for x in [-14.0, 0.0, 14.0]:
		_expect_wall(arena, Vector3(x, 3.5, -14.0), Vector3(x, 3.5, -16.0))
		_expect_wall(arena, Vector3(x, 12.0, -14.0), Vector3(x, 12.0, -16.0))
	for y in [1.0, 12.0]:
		if not _raycast(arena, Vector3(0.0, y, 38.0), Vector3(0.0, y, 44.0)).is_empty():
			failures.append("The middle of the front edge should be open at y=%s." % y)
	var apron := _raycast(arena, Vector3(0.0, 3.0, 41.0), Vector3(0.0, -2.0, 41.0))
	if apron.is_empty() or absf(apron.position.y - 0.25) > 0.02:
		failures.append("The front opening needs a runway on the lower floor before the drop.")
	arena.free()
	await process_frame

func _check_practice_floor_and_markers() -> void:
	var arena: Node3D = PracticeArenaScene.instantiate()
	root.add_child(arena)
	await physics_frame
	var floor := arena.get_node("FlatFloor")
	var floor_shape := floor.get_node("CollisionShape3D").shape as BoxShape3D
	var floor_mesh := floor.get_node("MeshInstance3D").mesh as BoxMesh
	if floor_shape.size != Vector3(96.0, 1.0, 72.0) or floor_mesh.size != Vector3(96.0, 1.0, 72.0):
		failures.append("Practice floor visual and collision dimensions should be 96x72.")
	if not _unit_scale(arena) or not _unit_scale(floor):
		failures.append("Practice floor root/body should use unit scale.")
	var inside := _raycast(arena, Vector3(47.5, 5.0, 0.0), Vector3(47.5, -2.0, 0.0))
	var outside := _raycast(arena, Vector3(48.5, 5.0, 0.0), Vector3(48.5, -2.0, 0.0))
	if inside.is_empty() or outside.has("collider"):
		failures.append("Practice floor should collide inside x=48 and leave void outside it.")
	for marker_name in ["HeadTestStart", "LandingArea", "LowWallSpawn", "PillarSpawn", "WallKickSpawn"]:
		var marker := arena.get_node(marker_name) as Marker3D
		if absf(marker.position.x) >= 48.0 or absf(marker.position.z) >= 36.0:
			failures.append("Practice marker %s should remain within floor bounds." % marker_name)
	arena.free()
	await process_frame

func _check_team_spawns_and_runes() -> void:
	var team: Node3D = TeamScene.instantiate()
	root.add_child(team)
	team.get_node("PlayerController").set_physics_process(false)
	for brain in team.get_tree().get_nodes_in_group("bot_brains"):
		brain.set_physics_process(false)
	for _frame in range(15):
		await physics_frame
	var runes = team.get_node("RuneSpawner")
	for actor in team.actors:
		if absf(actor.position.x) >= 15.0 or absf(actor.position.z) >= 15.0:
			failures.append("Team actor %s spawn should remain on the expanded central platform." % actor.participant_id)
		if actor.position.x * (-1 if actor.team_id == "coral" else 1) < 5.0:
			failures.append("Team actor %s should spawn outside the central contest zone, on its team's side." % actor.participant_id)
	for position: Vector3 in runes.spawn_positions:
		if absf(position.x) >= 15.0 or absf(position.z) >= 15.0 or position.y < 1.45:
			failures.append("Team rune spawn %s should stay above the central platform." % position)
	for rune in runes.get_active_runes():
		if absf(rune.global_position.x) >= 15.0 or absf(rune.global_position.z) >= 15.0 or rune.global_position.y < 1.45:
			failures.append("The initial team rune should spawn above a platform.")
	if not team.get_node("Player").is_on_floor() or absf(team.get_node("Player").global_position.y - 2.45) > 0.2:
		failures.append("Team player spawn should settle on the expanded central platform.")
	var head = team.get_node("KingHead")
	if absf(head.drop_origin.x) >= 15.0 or absf(head.drop_origin.z) >= 15.0:
		failures.append("Default King-head drop should remain within the central platform.")
	team.free()
	await process_frame
	var practice: Node3D = PracticeScene.instantiate()
	root.add_child(practice)
	practice.get_node("PlayerController").set_physics_process(false)
	for _frame in range(45):
		await physics_frame
	var player: CharacterActor = practice.get_node("Player")
	if absf(player.position.x) >= 48.0 or absf(player.position.z) >= 36.0:
		failures.append("Practice player spawn should remain within the expanded floor.")
	if not player.is_on_floor() or absf(player.global_position.y - 1.0) > 0.2:
		failures.append("Practice player spawn should settle on the expanded floor.")
	for position: Vector3 in practice.get_node("RuneSpawner").spawn_positions:
		if absf(position.x) >= 48.0 or absf(position.z) >= 36.0 or position.y < 0.0:
			failures.append("Practice rune spawn %s should remain on or above the floor." % position)
	practice.free()
	await process_frame

func _check_ramp_traversal_both_directions() -> void:
	var team: Node3D = TeamScene.instantiate()
	root.add_child(team)
	var walker: CharacterActor = team.get_node("Player")
	team.get_node("PlayerController").set_physics_process(false)
	for actor in team.actors:
		if actor != walker:
			actor.set_physics_process(false)
	for slot in CharacterLoadout.SLOTS:
		walker.get_node("Loadout").set_part(slot, "cat")
	for x in [-10.5, 0.0, 10.5]:
		walker.reset_from_out_of_bounds(Vector3(x, 2.45, 14.5))
		for _frame in range(10):
			await physics_frame
		walker.set_move_direction(Vector3.BACK)
		for _frame in range(120):
			await physics_frame
		if not walker.is_on_floor() or walker.global_position.z < 22.0 or absf(walker.global_position.y - 1.25) > 0.2:
			failures.append("A character should walk down the ramp at x=%s: %s." % [x, walker.global_position])
		walker.set_move_direction(Vector3.FORWARD)
		for _frame in range(150):
			await physics_frame
		if not walker.is_on_floor() or walker.global_position.z >= 15.0 or absf(walker.global_position.y - 2.45) > 0.2:
			failures.append("A character should walk back up the ramp at x=%s: %s." % [x, walker.global_position])
	team.free()
	await process_frame

func _check_front_edge_recovery() -> void:
	var team = TeamScene.instantiate()
	root.add_child(team)
	team.get_node("PlayerController").set_physics_process(false)
	for brain in get_nodes_in_group("bot_brains"):
		brain.set_physics_process(false)
	var walker: CharacterActor = team.get_node("Player")
	var head: HeadSystem = team.get_node("KingHead")
	await physics_frame
	for x in [-10.0, 0.0]:
		walker.reset_from_out_of_bounds(Vector3(x, 1.25, 37.0))
		walker.set_move_direction(Vector3.BACK)
		var head_start := Vector3(x + 2.0, 0.85, 37.0)
		head.reset_to_drop()
		head.mark_landed()
		head.global_position = head_start
		PhysicsServer3D.body_set_state(head.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, head.global_transform)
		head.linear_velocity = Vector3.BACK * 11.0
		head.sleeping = false
		for _frame in range(145):
			await physics_frame
		if x == 0.0:
			var spawn: Vector3 = team.spawn_positions[walker]
			if walker.global_position.distance_to(spawn) > 4.0 or head.global_position.distance_to(head.drop_origin) > 5.0:
				failures.append("The player and King head should recover after going over the open front edge. Player=%s, head=%s." % [walker.global_position, head.global_position])
		elif walker.global_position.z < 38.0 or not walker.is_on_floor() or head.global_position.z < 30.0 or head.global_position.z > 39.0:
			failures.append("The solid front flank should stop both the player and King head.")
	team.free()
	await process_frame

func _check_front_edge_knockout() -> void:
	var team = TeamScene.instantiate()
	root.add_child(team)
	team.get_node("PlayerController").set_physics_process(false)
	for brain in get_nodes_in_group("bot_brains"):
		brain.set_physics_process(false)
	var attacker: CharacterActor = team.get_node("Player")
	var target: CharacterActor = team.get_node("Bot")
	await physics_frame
	attacker.reset_from_out_of_bounds(Vector3(0.0, 1.25, 37.9))
	target.reset_from_out_of_bounds(Vector3(0.0, 1.25, 41.1))
	for _frame in range(12):
		await physics_frame
	attacker.set_facing_yaw(PI)
	attacker.request_lunge()
	var hit := false
	var fell := false
	for _frame in range(120):
		await physics_frame
		hit = hit or target.action_state == CharacterActor.ActionState.FALLEN
		fell = fell or target.global_position.y < 0.0
	var spawn: Vector3 = team.spawn_positions[target]
	if not hit or not fell or target.global_position.distance_to(spawn) > 0.25:
		failures.append("An enemy lunge near the front lip should knock the target off and back to spawn. Hit=%s, fell=%s, target=%s." % [hit, fell, target.global_position])
	if not attacker.is_on_floor() or attacker.global_position.z < 39.0 or attacker.global_position.z >= 42.0:
		failures.append("The attacker should be able to land the edge knockout while staying on the apron: %s." % attacker.global_position)
	team.free()
	await process_frame

func _expect_wall(arena: Node3D, inside: Vector3, outside: Vector3) -> void:
	if _raycast(arena, inside, outside).is_empty():
		failures.append("Expected a solid wall between %s and %s." % [inside, outside])

func _raycast(world_root: Node3D, from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to)
	return world_root.get_world_3d().direct_space_state.intersect_ray(query)

func _unit_scale(node: Node3D) -> bool:
	return node.scale.is_equal_approx(Vector3.ONE)
