extends SceneTree

const MainScene := preload("res://scenes/Main.tscn")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	for yaw in [0.0, PI * 0.5]:
		var main := MainScene.instantiate()
		root.add_child(main)
		await process_frame
		main.get_node("BotBrain").set_physics_process(false)
		main.get_node("Bot").set_physics_process(false)
		var player := main.get_node("Player") as CharacterActor
		player.set_facing_yaw(yaw)
		var rig := player.get_node("PhysicalRig")
		rig.set_raised(true)
		for _frame in 20:
			await physics_frame
		main.call("_wear_head", player)
		await physics_frame
		var animal := _find_animal_head(main)
		if animal == null:
			_fail("King wear did not spawn an animal head at yaw %s" % yaw)
			return
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = animal.get_node("CollisionShape3D").shape
		query.transform = animal.get_node("CollisionShape3D").global_transform
		query.collision_mask = 3
		query.exclude = [animal.get_rid()]
		var hits := animal.get_world_3d().direct_space_state.intersect_shape(query, 32)
		if not hits.is_empty():
			var names: Array[String] = []
			for hit in hits:
				var body := hit.get("collider") as Node
				if body != null:
					names.append(body.name)
			_fail("Animal head spawn overlaps bodies at yaw %s: %s" % [yaw, names])
			return
		main.free()
		await process_frame
	print("ANIMAL HEAD SPAWN CLEARANCE TESTS PASSED")
	quit(0)

func _find_animal_head(main: Node) -> RigidBody3D:
	for child in main.get_children():
		if child.is_in_group("animal_heads"):
			return child as RigidBody3D
	return null

func _fail(message: String) -> void:
	push_error(message)
	quit(1)
