extends SceneTree

const CharacterScene := preload("res://scenes/Character.tscn")

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	await _test_single_cat_fore_hooks_and_orbits()
	await _test_eagle_wing_does_not_hook_and_rigid_grab_remains()
	if failures.is_empty():
		print("PASS test_surface_hooks")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)

func _make_world() -> Node3D:
	var world := Node3D.new()
	root.add_child(world)
	var floor_body := StaticBody3D.new()
	world.add_child(floor_body)
	floor_body.position.y = -0.5
	var floor_shape := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(20.0, 1.0, 20.0)
	floor_shape.shape = floor_box
	floor_body.add_child(floor_shape)
	var floor_visual := MeshInstance3D.new()
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(20.0, 20.0)
	floor_visual.mesh = floor_mesh
	floor_visual.position.y = -0.01
	var floor_material := StandardMaterial3D.new()
	floor_material.albedo_color = Color("334753")
	floor_material.roughness = 1.0
	floor_visual.material_override = floor_material
	world.add_child(floor_visual)
	var wall := StaticBody3D.new()
	wall.name = "Pillar"
	wall.position = Vector3(-0.4, 0.45, -0.95)
	world.add_child(wall)
	var wall_shape := CollisionShape3D.new()
	var wall_box := BoxShape3D.new()
	wall_box.size = Vector3(0.8, 0.9, 0.2)
	wall_shape.shape = wall_box
	wall.add_child(wall_shape)
	var wall_visual := MeshInstance3D.new()
	var wall_mesh := BoxMesh.new()
	wall_mesh.size = wall_box.size
	wall_visual.mesh = wall_mesh
	wall_visual.position = wall.position
	var wall_material := StandardMaterial3D.new()
	wall_material.albedo_color = Color("a78053")
	wall_visual.material_override = wall_material
	world.add_child(wall_visual)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-45.0, -30.0, 0.0)
	light.light_energy = 1.3
	world.add_child(light)
	var camera := Camera3D.new()
	camera.name = "CaptureCamera"
	camera.position = Vector3(4.0, 4.0, 6.0)
	camera.current = true
	world.add_child(camera)
	camera.look_at(Vector3(0.0, 1.0, -0.4), Vector3.UP)
	var actor := CharacterScene.instantiate()
	actor.name = "Actor"
	world.add_child(actor)
	actor.position.y = 0.6
	await physics_frame
	for _frame in 10:
		await physics_frame
	return world

func _test_single_cat_fore_hooks_and_orbits() -> void:
	var world := await _make_world()
	var actor = world.get_node("Actor")
	var loadout = actor.get_node("Loadout")
	if not loadout.set_part("fore_right", "eagle") or loadout.get_part("fore_right") != "eagle":
		failures.append("Could not configure the single-cat-forelimb fixture.")
	var rig = actor.get_node("PhysicalRig")
	var left = rig.get_node("LeftHandGrabber")
	if not left.has_method("hook_surface"):
		failures.append("HandGrabber does not expose static-surface hook acquisition.")
	else:
		var platform := StaticBody3D.new()
		world.add_child(platform)
		platform.position = Vector3(-0.4, 0.82, -0.4)
		var platform_shape := CollisionShape3D.new()
		var platform_box := BoxShape3D.new()
		platform_box.size = Vector3(1.5, 0.12, 0.5)
		platform_shape.shape = platform_box
		platform.add_child(platform_shape)
		await physics_frame
		if left.hook_surface():
			failures.append("A horizontal platform top was accepted as a surface hook.")
		platform.queue_free()
		await physics_frame
		if not left.hook_surface():
			failures.append("Single cat forelimb could not hook the real low pillar.")
		elif left.hooked_surface != world.get_node("Pillar") or left._joint == null:
			failures.append("Static hook did not retain its surface and PinJoint3D.")
		else:
			for _frame in 45:
				await physics_frame
			if rig.get_hand_position("left").distance_to(left.hook_position) > 0.25:
				failures.append("Cat hand tip did not settle onto the physical surface pin anchor.")
		var first_hook_joint: PinJoint3D = left._joint
		Input.action_press("grab_left")
		await physics_frame
		Input.action_release("grab_left")
		await physics_frame
		if left.hooked_surface != null or is_instance_valid(first_hook_joint):
			failures.append("Button release did not free the static surface joint.")
		if not left.hook_surface():
			failures.append("Cat forelimb could not re-hook at the same wall after release.")
		loadout.set_part("fore_left", "eagle")
		if left.hooked_surface != null or left._joint != null:
			failures.append("Changing the forelimb slot did not release its surface hook.")
		loadout.set_part("fore_left", "cat")
		await physics_frame
		if not left.hook_surface():
			failures.append("Cat forelimb could not re-hook after switching back at the same pose.")
		var initial_angle := atan2(actor.global_position.x - left.hook_position.x, actor.global_position.z - left.hook_position.z)
		var initial_radius := Vector2(actor.global_position.x - left.hook_position.x, actor.global_position.z - left.hook_position.z).length()
		actor.set_move_direction(Vector3.FORWARD)
		for _frame in 45:
			await physics_frame
		var final_angle := atan2(actor.global_position.x - left.hook_position.x, actor.global_position.z - left.hook_position.z)
		await _capture_hook_pose(world, actor, left.hook_position)
		if absf(wrapf(final_angle - initial_angle, -PI, PI)) < 0.05:
			failures.append("Hooked actor did not orbit around the surface anchor under tangential movement.")
		var hook_radial: Vector3 = actor.global_position - left.hook_position
		hook_radial.y = 0.0
		var outward_speed := Vector2(actor.velocity.x, actor.velocity.z).dot(Vector2(hook_radial.x, hook_radial.z).normalized())
		if outward_speed > 1.0:
			failures.append("Hooked actor retained outward radial velocity %.2f (velocity=%s radial=%s)." % [outward_speed, actor.velocity, hook_radial])
		var outward := Vector3(actor.global_position.x - left.hook_position.x, 0.0, actor.global_position.z - left.hook_position.z).normalized()
		actor.set_move_direction(outward)
		for _frame in 120:
			await physics_frame
		var radius_after_outward_walk := Vector2(actor.global_position.x - left.hook_position.x, actor.global_position.z - left.hook_position.z).length()
		if radius_after_outward_walk > initial_radius + 0.5:
			failures.append("Walking outward stretched the hook radius from %.2fm to %.2fm." % [initial_radius, radius_after_outward_walk])
		var joint: PinJoint3D = left._joint
		Input.action_press("grab_left")
		await physics_frame
		Input.action_release("grab_left")
		await physics_frame
		await process_frame
		if left.hooked_surface != null or is_instance_valid(joint):
			failures.append("Releasing the held grab button left its pin joint or surface reference active.")
	world.free()
	await process_frame

func _capture_hook_pose(world: Node3D, actor: CharacterActor, anchor: Vector3) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var camera := world.get_node("CaptureCamera") as Camera3D
	var focus := (actor.global_position + anchor) * 0.5
	camera.global_position = focus + Vector3(4.0, 2.2, 4.0)
	camera.look_at(focus, Vector3.UP)
	await RenderingServer.frame_post_draw
	var output_dir := ProjectSettings.globalize_path("res://artifacts/animal-motion")
	DirAccess.make_dir_recursive_absolute(output_dir)
	get_root().get_texture().get_image().save_png(output_dir.path_join("cat-surface-hook.png"))

func _test_eagle_wing_does_not_hook_and_rigid_grab_remains() -> void:
	var world := await _make_world()
	var actor = world.get_node("Actor")
	var loadout = actor.get_node("Loadout")
	loadout.set_part("fore_left", "eagle")
	var rig = actor.get_node("PhysicalRig")
	var left = rig.get_node("LeftHandGrabber")
	if left.hook_surface():
		failures.append("Eagle forewing incorrectly acquired a cat surface hook.")
	var block := RigidBody3D.new()
	block.name = "GrabbableBlock"
	block.add_to_group("grabbable")
	world.add_child(block)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.3, 0.3, 0.3)
	shape.shape = box
	block.add_child(shape)
	block.global_position = rig.get_hand_position("left")
	await physics_frame
	if not left.grab(block) or left.held_body != block:
		failures.append("Existing RigidBody grab path stopped working with surface hooks enabled.")
	left.release()
	world.free()
	await process_frame
