extends SceneTree

const ArenaScene: PackedScene = preload("res://scenes/Arena.tscn")
const TeamScene: PackedScene = preload("res://scenes/TeamMain.tscn")
const HeadSystem = preload("res://scripts/game/head_system.gd")

var failures: Array[String] = []

func _initialize() -> void:
	await _check_art_contract()
	await _check_bowling_streets()
	await _check_scene_physics_contract()
	await _check_head_drop_and_team_spawns()
	await preload("res://tests/audio_teardown.gd").drain(self)
	if failures.is_empty():
		print("REVOLUTION SQUARE TESTS PASSED")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)

func _check_art_contract() -> void:
	var arena := ArenaScene.instantiate()
	root.add_child(arena)
	await process_frame
	var art := arena.get_node_or_null("RevolutionSquareArt") as Node3D
	if art == null:
		failures.append("Arena must instance RevolutionSquareArt as a child of the shared arena.")
	else:
		if not art.scale.is_equal_approx(Vector3.ONE):
			failures.append("RevolutionSquareArt must use unit scale so V2 metres remain gameplay metres.")
		var visual := art.get_node_or_null("Visual") as Node
		if visual == null or not String(visual.scene_file_path).to_lower().ends_with("revolution-square-v2.glb"):
			failures.append("RevolutionSquareArt must reference the V2 revolution-square GLB.")
		if visual != null:
			var frame := visual.get_node_or_null("PROP_WoodFrame") as Node3D
			if frame == null or frame.visible:
				failures.append("The shared art should keep the replaced guillotine frame hidden")
			_check_ribbons(visual)
			for tiles in visual.find_children("*Paving_LogicalMesh", "MeshInstance3D", false, false):
				if tiles.is_visible_in_tree():
					failures.append("Raised tiles would cover objective markings: %s" % tiles.name)
			for wheel in ["Cart", "Cart_001"]:
				var bottom := _bounds(visual.get_node("PROP_Cart/%s/%s" % [wheel, wheel])).position.y
				if absf(bottom - _bounds(visual.get_node("LowerPlatform")).end.y) > 0.005:
					failures.append("Cart wheel does not meet the paving: %s" % wheel)
			if not art.get_node("Dressing/QuayStreet").is_visible_in_tree():
				failures.append("The shared arena is missing the quay and platform details.")
			for curtain: Node3D in visual.find_children("CurtainPanel_*", "Node3D", false, false):
				if curtain.is_visible_in_tree():
					failures.append("Unsupported curtain or rail still visible: %s" % curtain.name)
					break
			for side: String in ["Left", "Right"]:
				var facade := side + "ParisFacade_"
				var arch := _bounds(visual.get_node(facade + "DoorArch_1"))
				var window := _bounds(visual.get_node(facade + "Window_1_2_Shadow"))
				if window.position.y <= arch.end.y:
					failures.append(side + " facade windows cut through the arches")
				var pillar := _bounds(visual.get_node(facade + "Pillar_1"))
				if pillar.position.y > _bounds(visual.get_node(facade + "BaseCourse")).end.y:
					failures.append(side + " facade columns float above the plinth")
		var tripo_roots := 0
		for node in visual.get_children() if visual != null else []:
			if String(node.name).begins_with("TRIPO_"):
				tripo_roots += 1
		if tripo_roots != 8:
			failures.append("V2 should expose eight placed TRIPO roots; found %d." % tripo_roots)
		_check_removed_rear_right_crate_stack(art, visual)
		var old_floor := arena.get_node_or_null("CentralPlatform/MeshInstance3D") as MeshInstance3D
		if old_floor == null or old_floor.visible:
			failures.append("The old gray CentralPlatform floor mesh must be hidden after V2 art integration.")
		var short_walls := [arena.get_node_or_null("LeftShortWall"), arena.get_node_or_null("RightShortWall")]
		for wall in short_walls:
			var wall_mesh := wall.get_node_or_null("MeshInstance3D") as MeshInstance3D if wall != null else null
			if wall_mesh == null or not wall_mesh.visible:
				failures.append("Existing short walls must remain visible in the V2 arena.")
				break
	arena.free()
	await process_frame

func _bounds(mesh: MeshInstance3D) -> AABB:
	return mesh.global_transform * mesh.get_aabb()

func _check_bowling_streets() -> void:
	var bowling := preload("res://scenes/RoyalBowling.tscn").instantiate()
	root.add_child(bowling)
	await process_frame
	var art := bowling.get_node("Arena/RevolutionSquareArt")
	if art.get_node("Dressing/QuayStreet").is_visible_in_tree():
		failures.append("Platform fittings and pennants cannot remain on the bowling lane.")
	var rail := _bounds(bowling.get_node("RoyalBowling/Lane/North/Rail"))
	for side: String in ["Left", "Right"]:
		var edge := _bounds(art.get_node("Buildings/" + side + "LaneApproach")).end.z
		if edge < rail.position.z or edge >= rail.get_center().z:
			failures.append(side + " street should meet the back half of the rail without covering its face")
	var paving: Array[AABB] = []
	for mesh: MeshInstance3D in art.find_children("*", "MeshInstance3D", true, false):
		var box := _bounds(mesh)
		if mesh.is_visible_in_tree() and is_equal_approx(box.end.y, 1.4):
			paving.append(box)
	for side in [-1, 1]:
		for point in [Vector3(side * 20, 1.39, 0), Vector3(side * 28, 1.39, 8), Vector3(side * 41, 1.39, 36)]:
			if not paving.any(func(box: AABB): return box.has_point(point)):
				failures.append("Missing street beneath bowling backdrop at %s" % point)
	bowling.free()

func _check_removed_rear_right_crate_stack(art: Node3D, visual: Node) -> void:
	var barricades := art.get_node_or_null("Barricades") as StaticBody3D
	for crate_name in ["CrateA", "CrateB", "CrateC"]:
		if barricades != null and barricades.get_node_or_null(crate_name) != null:
			failures.append("Rear-right floating crate collision %s must be removed." % crate_name)
	if visual != null:
		for object_name in ["Barricade_Crate_0", "Barricade_Crate_1", "Barricade_Crate_2", "Barricade_CrateCross_0", "Barricade_CrateCross_1", "Barricade_CrateCross_2"]:
			if visual.find_child(object_name, true, false) != null:
				failures.append("Rear-right floating crate visual %s must be removed from the V2 GLB." % object_name)
	for barrier_name in ["Barrier", "BarrierB", "BarrierC"]:
		if barricades == null or barricades.get_node_or_null(barrier_name) == null:
			failures.append("Remaining barricade collision %s must stay in the square." % barrier_name)

func _check_ribbons(visual: Node) -> void:
	var ribbons := visual.find_children("*Feston_*", "MeshInstance3D", false, false)
	var ties := visual.find_children("RibbonAnchor_*_Tie", "MeshInstance3D", false, false)
	if ribbons.size() != 18 or ties.size() != 12:
		failures.append("Expected six tricolor festoons attached at twelve endpoints in the imported scene")
		return
	var bounds: Array[AABB] = []
	for tie: MeshInstance3D in ties:
		bounds.append((tie.global_transform * tie.get_aabb()).grow(0.015))
	for ribbon: MeshInstance3D in ribbons:
		var box := ribbon.global_transform * ribbon.get_aabb()
		var endpoint_y := -INF
		for local_point in ribbon.mesh.get_faces():
			var point: Vector3 = ribbon.to_global(local_point)
			if absf(point.x - box.position.x) < 0.01 or absf(point.x - box.end.x) < 0.01:
				endpoint_y = maxf(endpoint_y, point.y)
				if not bounds.any(func(tie: AABB): return tie.has_point(point)):
					failures.append("%s has an untied end at %s" % [ribbon.name, point])
					break
		if endpoint_y - box.position.y < 0.18:
			failures.append("%s does not drape below its ties" % ribbon.name)

func _check_scene_physics_contract() -> void:
	var arena := ArenaScene.instantiate()
	root.add_child(arena)
	await physics_frame
	var art := arena.get_node_or_null("RevolutionSquareArt") as Node3D
	if art == null:
		arena.free()
		return
	for obstacle_name in ["Fountain", "Cart", "FrameCollision"]:
		var obstacle := art.get_node_or_null(obstacle_name) as StaticBody3D
		if obstacle == null:
			failures.append("V2 art must provide a collision body named %s." % obstacle_name)
			continue
		var shapes := obstacle.find_children("*", "CollisionShape3D", true, false)
		if shapes.is_empty():
			failures.append("V2 art obstacle %s must have simple collision shapes." % obstacle_name)
		if obstacle_name == "FrameCollision":
			for shape_node in shapes:
				var shape := (shape_node as CollisionShape3D).shape
				if shape is BoxShape3D and maxf((shape as BoxShape3D).size.x, (shape as BoxShape3D).size.z) > 4.5:
					failures.append("Central frame collision must use local posts/parts, not a monolithic box across the frame.")
					break
	for sample in [
		[Vector3(-14.0, 1.8, 7.0), Vector3(-10.0, 1.8, 7.0), "fountain"],
		[Vector3(9.0, 1.8, 29.0), Vector3(13.0, 1.8, 29.0), "cart"],
		[Vector3(-2.5, 1.8, -1.5), Vector3(2.5, 1.8, -1.5), "central frame"],
	]:
		var hit := _raycast(arena, sample[0], sample[1])
		if hit.is_empty():
			failures.append("A clearance ray must meet the %s collision proxy." % sample[2])
	arena.free()
	await process_frame
	await _check_actor_blocked_by_obstacle(Vector3(-14.0, 2.45, 7.0), Vector3(-10.0, 2.45, 7.0), "fountain")
	await _check_actor_blocked_by_obstacle(Vector3(9.0, 1.25, 29.0), Vector3(13.0, 1.25, 29.0), "cart")
	await _check_actor_blocked_by_obstacle(Vector3(-2.4, 2.45, -1.5), Vector3(2.4, 2.45, -1.5), "central frame")

func _check_actor_blocked_by_obstacle(start: Vector3, target: Vector3, label: String) -> void:
	var team := TeamScene.instantiate()
	root.add_child(team)
	team.get_node("PlayerController").set_physics_process(false)
	for actor in team.actors:
		if actor.name != "Player":
			actor.set_physics_process(false)
	var walker: CharacterBody3D = team.get_node("Player")
	walker.reset_from_out_of_bounds(start)
	await physics_frame
	var travel := (target - start).normalized()
	walker.set_move_direction(travel)
	for _frame in range(100):
		await physics_frame
	walker.set_move_direction(travel)
	walker.set_move_direction(Vector3.ZERO)
	var progress := walker.global_position.distance_to(start)
	var full_distance := start.distance_to(target)
	var blocked_contact := false
	for collision_index in walker.get_slide_collision_count():
		var collider := walker.get_slide_collision(collision_index).get_collider()
		if collider is StaticBody3D:
			blocked_contact = true
	if not blocked_contact or progress > full_distance - 0.55:
		failures.append("Actor walked through the %s collision proxy (progress %.2f/%.2f)." % [label, progress, full_distance])
	team.free()
	await process_frame

func _check_head_drop_and_team_spawns() -> void:
	var team := TeamScene.instantiate()
	root.add_child(team)
	team.get_node("PlayerController").set_physics_process(false)
	for brain in get_nodes_in_group("bot_brains"):
		brain.set_physics_process(false)
	await physics_frame
	var head := team.get_node("KingHead")
	var drop_origin: Vector3 = head.drop_origin
	for _frame in range(240):
		await physics_frame
	if head.state != HeadSystem.State.LOOSE and head.state != HeadSystem.State.WORN:
		failures.append("Central head drop did not settle into a playable loose/worn state.")
	if head.state == HeadSystem.State.WORN or head.global_position.distance_to(drop_origin) > 8.0 or head.global_position.y < 1.6 or head.global_position.y > 2.6:
		failures.append("Central head drop was caught/redirected by the central frame: state=%s position=%s origin=%s." % [head.state, head.global_position, drop_origin])
	var actors: Array = team.actors
	if actors.size() < 4:
		failures.append("TeamMain must provide four spawn capsules for the team playtest.")
	for actor in actors:
		var capsule := actor.get_node_or_null("CollisionShape3D") as CollisionShape3D
		if capsule == null or not capsule.shape is CapsuleShape3D:
			failures.append("Team actor %s must have a capsule collision at spawn." % actor.name)
		if absf(actor.global_position.x) >= 14.0 or actor.global_position.z < -14.0 or actor.global_position.z > 14.0:
			failures.append("Team actor %s spawn capsule is outside the central playable platform: %s." % [actor.name, actor.global_position])
	var space: PhysicsDirectSpaceState3D = team.get_world_3d().direct_space_state
	for actor in actors:
		var capsule := actor.get_node_or_null("CollisionShape3D") as CollisionShape3D
		if capsule == null or not capsule.shape is CapsuleShape3D:
			continue
		var probe := capsule.shape.duplicate() as CapsuleShape3D
		probe.radius = maxf(0.05, probe.radius - 0.08)
		probe.height = maxf(probe.radius * 2.0, probe.height - 0.16)
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = probe
		query.transform = capsule.global_transform.translated_local(Vector3.UP * 0.04)
		query.exclude = [actor.get_rid()]
		var hits: Array[Dictionary] = space.intersect_shape(query, 16)
		for hit in hits:
			var collider: Object = hit.get("collider")
			if collider is CharacterBody3D:
				failures.append("Spawn capsule %s overlaps another actor at startup." % actor.name)
				break
	team.free()
	await process_frame

func _raycast(world_root: Node3D, from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to)
	return world_root.get_world_3d().direct_space_state.intersect_ray(query)

