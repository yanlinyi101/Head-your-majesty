extends SceneTree

const ActorScene: PackedScene = preload("res://scenes/Character.tscn")
const PracticeArenaScene: PackedScene = preload("res://scenes/AbilityTestArena.tscn")

var failures: Array[String] = []

class ProbeCapsule extends CharacterBody3D:
	var move_direction := Vector3.ZERO
	var jump_requested := false

	func _physics_process(delta: float) -> void:
		if is_on_floor():
			velocity.y = 0.0
			if jump_requested:
				velocity.y = 5.0
				jump_requested = false
		else:
			velocity.y -= 24.0 * delta
		velocity.x = move_direction.x * 6.0
		velocity.z = move_direction.z * 6.0
		move_and_slide()

func _initialize() -> void:
	await _run_probe("old-32x24", "old", true, 0.0, 4.0)
	await _run_probe("new-96x72-center", "single", true, 0.0, 4.0)
	await _run_probe("new-96x72-edge", "single", true, -25.0, 4.0)
	await _run_probe("new-96x72-edge-simple", "single", false, -25.0, 4.0)
	await _run_probe("new-96x72-edge-tiled", "tiled", true, -25.0, 4.0)
	await _run_probe("team-old-10x10", "team-old", true, 2.5, -2.0, 2.5, Vector3(-0.78, 0.0, 0.62), false)
	await _run_probe("team-new-30x30", "team-new", true, 2.5, -2.0, 2.5, Vector3(-0.78, 0.0, 0.62), false)
	await _run_practice_scene_probe("practice-center", false, false)
	await _run_practice_scene_probe("practice-edge-initial", true, false)
	await _run_practice_scene_probe("practice-edge-teleport", true, false, true)
	await _run_practice_scene_probe("practice-edge-teleport-reset-rig", true, true, true)
	if failures.is_empty():
		print("LARGE FLOOR COLLISION TESTS PASSED")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)

func _run_probe(label: String, floor_mode: String, use_actor: bool, x: float, z: float, start_y := 1.5, move_direction := Vector3.RIGHT, jump_after_move := true) -> void:
	var world := Node3D.new()
	world.name = "ProbeWorld"
	root.add_child(world)
	if floor_mode == "tiled":
		_add_tiled_floor(world)
	else:
		var floor := StaticBody3D.new()
		floor.name = "TestFloor_%s" % label
		floor.position.y = 1.2 if floor_mode.begins_with("team-") else -0.5
		floor.collision_layer = 1
		var collision := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		if floor_mode == "old":
			shape.size = Vector3(32.0, 1.0, 24.0)
		elif floor_mode == "team-old":
			shape.size = Vector3(10.0, 0.5, 10.0)
		elif floor_mode == "team-new":
			shape.size = Vector3(30.0, 0.5, 30.0)
		else:
			shape.size = Vector3(96.0, 1.0, 72.0)
		collision.shape = shape
		floor.add_child(collision)
		world.add_child(floor)
	var body: CharacterBody3D = ActorScene.instantiate() if use_actor else _new_probe_capsule()
	body.name = "Actor" if use_actor else "SimpleCapsule"
	body.collision_layer = 2
	body.collision_mask = 1
	body.position = Vector3(x, start_y, z)
	world.add_child(body)
	if body is CharacterActor:
		(body as CharacterActor).set_move_direction(Vector3.ZERO)
	for _frame in range(90):
		await physics_frame
	var settled_position := body.global_position
	var grounded := body.is_on_floor()
	var settled_collisions: Array[String] = []
	for index in range(body.get_slide_collision_count()):
		var collision := body.get_slide_collision(index)
		settled_collisions.append("%s n=%s p=%s travel=%s remainder=%s depth=%.5f" % [str(collision.get_collider().name), collision.get_normal(), collision.get_position(), collision.get_travel(), collision.get_remainder(), collision.get_depth()])
	var before_move := body.global_position
	if body is CharacterActor:
		var actor := body as CharacterActor
		actor.set_move_direction(move_direction)
		if jump_after_move:
			actor.request_jump()
	else:
		var capsule := body as ProbeCapsule
		capsule.move_direction = move_direction
		capsule.jump_requested = jump_after_move
	for _frame in range(24):
		await physics_frame
	var after_move := body.global_position
	var collision_log: Array[String] = []
	for index in range(body.get_slide_collision_count()):
		var collision := body.get_slide_collision(index)
		collision_log.append("%s n=%s p=%s travel=%s remainder=%s depth=%.5f" % [str(collision.get_collider().name), collision.get_normal(), collision.get_position(), collision.get_travel(), collision.get_remainder(), collision.get_depth()])
	var displacement := after_move - before_move
	print("FLOOR_PROBE %s type=%s start=%s settled=%s grounded=%s settle_collisions=%s delta24=%s velocity=%s floor=%s collisions=%s" % [label, "actor+rig" if use_actor else "simple-capsule", Vector3(x, start_y, z), settled_position, grounded, settled_collisions, displacement, body.velocity, body.is_on_floor(), collision_log])
	if not grounded or Vector2(displacement.x, displacement.z).length() < 0.5:
		failures.append("%s did not settle grounded and move over 24 frames." % label)
	if jump_after_move and displacement.y < 0.15:
		failures.append("%s did not jump from the grounded state." % label)
	world.free()
	await process_frame

func _run_practice_scene_probe(label: String, at_edge: bool, reset_rig_after_teleport: bool, teleport: bool = false) -> void:
	var arena: Node3D = PracticeArenaScene.instantiate()
	root.add_child(arena)
	var actor: CharacterActor = ActorScene.instantiate()
	actor.name = "Player"
	actor.position = Vector3(-25.0 if at_edge and not teleport else 0.0, 1.5, 4.0)
	arena.add_child(actor)
	for _frame in range(90):
		await physics_frame
	if teleport:
		actor.global_position = Vector3(-25.0, 1.5, 4.0)
		actor.velocity = Vector3.ZERO
		actor.desired_direction = Vector3.ZERO
		if reset_rig_after_teleport:
			actor.get_node("PhysicalRig").reset_pose()
		for _frame in range(90):
			await physics_frame
	var before_move := actor.global_position
	var was_grounded := actor.is_on_floor()
	var settled_collisions: Array[String] = []
	for index in range(actor.get_slide_collision_count()):
		var collision := actor.get_slide_collision(index)
		settled_collisions.append("%s n=%s p=%s travel=%s remainder=%s depth=%.5f" % [str(collision.get_collider().name), collision.get_normal(), collision.get_position(), collision.get_travel(), collision.get_remainder(), collision.get_depth()])
	actor.set_move_direction(Vector3.RIGHT)
	actor.request_jump()
	for _frame in range(24):
		await physics_frame
	var collision_log: Array[String] = []
	for index in range(actor.get_slide_collision_count()):
		var collision := actor.get_slide_collision(index)
		collision_log.append("%s n=%s p=%s travel=%s remainder=%s depth=%.5f" % [str(collision.get_collider().name), collision.get_normal(), collision.get_position(), collision.get_travel(), collision.get_remainder(), collision.get_depth()])
	var displacement := actor.global_position - before_move
	print("FLOOR_PROBE %s type=practice-actor initial_edge=%s teleported=%s reset_rig=%s grounded_before=%s settle_collisions=%s delta24=%s velocity=%s grounded_after=%s collisions=%s" % [label, at_edge, teleport, reset_rig_after_teleport, was_grounded, settled_collisions, displacement, actor.velocity, actor.is_on_floor(), collision_log])
	if not was_grounded or Vector2(displacement.x, displacement.z).length() < 0.5 or displacement.y < 0.15:
		failures.append("%s failed grounded movement and jump on the expanded practice floor." % label)
	arena.free()
	await process_frame

func _new_probe_capsule() -> ProbeCapsule:
	var body := ProbeCapsule.new()
	var collision := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.45
	capsule.height = 1.1
	collision.shape = capsule
	collision.position.y = -0.45
	body.add_child(collision)
	return body

func _add_tiled_floor(world: Node3D) -> void:
	for x_index in range(8):
		for z_index in range(6):
			var tile := StaticBody3D.new()
			tile.name = "FloorTile_%d_%d" % [x_index, z_index]
			tile.position = Vector3(-42.0 + 12.0 * x_index, -0.5, -30.0 + 12.0 * z_index)
			var collision := CollisionShape3D.new()
			var shape := BoxShape3D.new()
			shape.size = Vector3(12.0, 1.0, 12.0)
			collision.shape = shape
			tile.add_child(collision)
			world.add_child(tile)
