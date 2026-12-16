extends SceneTree

const CharacterScene := preload("res://scenes/Character.tscn")
const MainScene := preload("res://scenes/Main.tscn")

var failures: Array[String] = []

func _initialize() -> void:
	get_root().size = Vector2i(1280, 720)
	get_root().content_scale_size = Vector2i(1280, 720)
	call_deferred("_run")

func _run() -> void:
	await _test_focus_loss_clears_flight()
	await _test_cat_hind_jump_and_air_recovery()
	await _test_cat_wall_kick_requires_hind_leg()
	await _test_eagle_wing_glide()
	await _test_eagle_glide_landing()
	if failures.is_empty():
		print("PASS test_animal_motion")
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
	floor_box.size = Vector3(30.0, 1.0, 30.0)
	floor_shape.shape = floor_box
	floor_body.add_child(floor_shape)
	var floor_visual := MeshInstance3D.new()
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(30.0, 30.0)
	floor_visual.mesh = floor_mesh
	floor_visual.position.y = -0.01
	var floor_material := StandardMaterial3D.new()
	floor_material.albedo_color = Color("334753")
	floor_material.roughness = 1.0
	floor_visual.material_override = floor_material
	world.add_child(floor_visual)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-45.0, -30.0, 0.0)
	light.light_energy = 1.3
	world.add_child(light)
	var camera := Camera3D.new()
	camera.name = "CaptureCamera"
	camera.position = Vector3(8.0, 7.0, 12.0)
	camera.current = true
	world.add_child(camera)
	camera.look_at(Vector3(0.0, 1.0, 0.0), Vector3.UP)
	var actor := CharacterScene.instantiate()
	actor.name = "Actor"
	world.add_child(actor)
	actor.position.y = 0.6
	await physics_frame
	for _frame in 4:
		await physics_frame
	return world

func _test_focus_loss_clears_flight() -> void:
	var world := MainScene.instantiate()
	root.add_child(world)
	await process_frame
	var actor = world.get_node("Player")
	var controller = world.get_node("PlayerController")
	actor.set_flight_direction(Vector3.FORWARD)
	controller._deactivate_input()
	if actor._flight_direction.length_squared() > 0.0001:
		failures.append("Focus loss left Eagle flight direction active.")
	world.free()
	await process_frame

func _test_cat_hind_jump_and_air_recovery() -> void:
	var world := await _make_world()
	var actor = world.get_node("Actor")
	actor.get_node("Loadout").set_part("hind_left", "eagle")
	actor.get_node("Loadout").set_part("hind_right", "eagle")
	actor.get_node("Loadout").set_part("head", "")
	actor.global_position = Vector3(0.0, 100.0, 0.0)
	actor.velocity = Vector3(0.0, -1.0, 0.0)
	actor.action_state = 2
	actor.basis = Basis(Vector3.RIGHT, -1.0)
	for _frame in 120:
		await physics_frame
	if actor.action_state != 2:
		failures.append("Headless actor auto-recovered from a tilted airborne fall.")
	actor.get_node("Loadout").set_part("head", "eagle")
	actor.global_position = Vector3(0.0, 100.0, 0.0)
	actor.velocity = Vector3(0.0, -1.0, 0.0)
	actor.action_state = 2
	for _frame in 120:
		await physics_frame
	if actor.action_state != 2:
		failures.append("Eagle head auto-recovered from a tilted airborne fall.")
	# Cat-head air flip is retired; an airborne fallen cat remains fallen.
	actor.get_node("Loadout").set_part("hind_left", "cat")
	actor.get_node("Loadout").set_part("head", "cat")
	actor.global_position = Vector3(0.0, 20.0, 0.0)
	actor.velocity = Vector3(0.0, -1.0, 0.0)
	actor.action_state = 1
	actor.basis = Basis(Vector3.RIGHT, -1.0)
	for _frame in 60:
		await physics_frame
	if actor.action_state == 0:
		failures.append("Retired cat-head air flip still recovered an airborne fall.")
	actor.reset_from_out_of_bounds(Vector3(0.0, 0.6, 0.0))
	actor.get_node("Loadout").set_part("hind_left", "eagle")
	actor.get_node("Loadout").set_part("hind_right", "eagle")
	for _frame in 5:
		await physics_frame
	if not actor.is_on_floor() or actor.get_node("Loadout").get_part("hind_left") != "eagle":
		failures.append("No-cat ground-jump fixture did not settle with eagle hind legs.")
	actor.request_jump()
	await physics_frame
	var no_cat_jump: float = actor.velocity.y
	actor.reset_from_out_of_bounds(Vector3(0.0, 0.6, 0.0))
	actor.get_node("Loadout").set_part("hind_left", "cat")
	for _frame in 5:
		await physics_frame
	if not actor.is_on_floor() or actor.get_node("Loadout").get_part("hind_left") != "cat":
		failures.append("Cat ground-jump fixture did not settle with a cat hind leg.")
	actor.request_jump()
	await physics_frame
	if no_cat_jump <= 0.0 or actor.velocity.y <= no_cat_jump * 1.1:
		failures.append("Cat hind leg did not provide the stronger ground jump.")
	actor.reset_from_out_of_bounds(Vector3(0.0, 0.6, 0.0))
	var attacker := CharacterScene.instantiate()
	world.add_child(attacker)
	attacker.global_position = Vector3(10.0, 20.0, 0.0)
	actor.global_position = Vector3(0.0, 20.0, 0.0)
	actor.velocity = Vector3.ZERO
	var severe_falls := [0]
	actor.severe_fall.connect(func(_fallen_actor): severe_falls[0] += 1)
	actor.receive_lunge(attacker, 10.0)
	for _frame in 30:
		await physics_frame
	actor.receive_lunge(attacker, 10.0)
	if severe_falls[0] < 1:
		failures.append("Severe fall signal was not emitted after the cat-head recovery removal.")
	world.free()
	await process_frame

func _test_eagle_wing_glide() -> void:
	var world := await _make_world()
	var actor = world.get_node("Actor")
	var loadout = actor.get_node("Loadout")
	loadout.set_part("fore_left", "eagle")
	if not actor.has_method("set_jump_held"):
		failures.append("CharacterActor does not expose held-jump glide input.")
	else:
		actor.global_position = Vector3(0.0, 15.0, 0.0)
		actor.velocity = Vector3(0.0, -3.0, 0.0)
		actor.set_jump_held(true)
		for _frame in 36:
			await physics_frame
		if actor.velocity.y < -3.0 or actor.velocity.y > 0.0:
			failures.append("Single eagle wing did not slow descent without creating upward velocity.")
		var rig = actor.get_node("PhysicalRig")
		var upper: RigidBody3D = rig.get_upper_body()
		var left_wing_target: Vector3 = upper.to_local(rig._arm_target(actor, "left"))
		var right_paw_target: Vector3 = upper.to_local(rig._arm_target(actor, "right"))
		if left_wing_target.x > -0.8 or right_paw_target.x < 0.3 or right_paw_target.x > 0.7:
			failures.append("Single-wing glide did not spread only the eagle forelimb.")
		await _capture_pose("eagle-glide-single", world, actor)
		loadout.set_part("fore_right", "eagle")
		actor.global_position = Vector3(0.0, 15.0, 0.0)
		actor.velocity = Vector3(0.0, -3.0, 0.0)
		for _frame in 150:
			await physics_frame
		if actor.velocity.y < -2.0 or actor.velocity.y > 0.0:
			failures.append("Two eagle wings did not sustain a stable descending glide.")
		if not actor.get_node("PhysicalRig").gliding:
			failures.append("Two eagle wings did not keep the physical arms spread while gliding.")
		var both_left_target: Vector3 = upper.to_local(rig._arm_target(actor, "left"))
		var both_right_target: Vector3 = upper.to_local(rig._arm_target(actor, "right"))
		if both_left_target.x > -0.8 or both_right_target.x < 0.8:
			failures.append("Two-wing glide did not spread both eagle forelimbs.")
		await _capture_pose("eagle-glide", world, actor)
		actor.set_jump_held(false)
	world.free()
	await process_frame

func _test_cat_wall_kick_requires_hind_leg() -> void:
	for cat_hind in [false, true]:
		var world := await _make_world()
		var wall := StaticBody3D.new()
		world.add_child(wall)
		wall.position = Vector3(0.0, 1.5, -0.7)
		var wall_shape := CollisionShape3D.new()
		var wall_box := BoxShape3D.new()
		wall_box.size = Vector3(5.0, 3.0, 0.2)
		wall_shape.shape = wall_box
		wall.add_child(wall_shape)
		var actor = world.get_node("Actor")
		var loadout = actor.get_node("Loadout")
		loadout.set_part("hind_left", "cat" if cat_hind else "eagle")
		loadout.set_part("hind_right", "eagle")
		actor.global_position = Vector3(0.0, 3.0, -0.15)
		actor.velocity = Vector3(0.0, -0.2, -2.0)
		for _frame in 6:
			await physics_frame
			if actor.is_on_wall():
				break
		if not actor.is_on_wall():
			failures.append("Wall-kick fixture did not establish real vertical-wall contact.")
		else:
			actor.request_jump()
			await physics_frame
			if cat_hind and actor.velocity.y < 4.0:
				failures.append("Cat hind leg did not kick away and upward from wall contact.")
			if not cat_hind and actor.velocity.y > 0.1:
				failures.append("Wall kick remained available without a cat hind leg.")
		world.free()
		await process_frame

func _test_eagle_glide_landing() -> void:
	for eagle_hind in [false, true]:
		var world := await _make_world()
		var actor := world.get_node("Actor") as CharacterActor
		var loadout := actor.get_node("Loadout") as CharacterLoadout
		loadout.set_part("head", "eagle")
		loadout.equip_limb_pair("fore", "eagle")
		loadout.equip_limb_pair("hind", "eagle" if eagle_hind else "cat")
		actor.reset_from_out_of_bounds(Vector3(0.0, 4.0, 0.0))
		actor.set_jump_held(true)
		for frame in 240:
			await physics_frame
			if frame > 4 and actor.is_on_floor():
				break
		if not actor.is_on_floor():
			failures.append("Eagle glide did not reach the floor.")
		var expected := CharacterActor.ActionState.STANDING if eagle_hind else CharacterActor.ActionState.FALLEN
		if actor.action_state != expected:
			failures.append("Eagle glide landing with talons=%s resolved to state %s." % [eagle_hind, actor.action_state])
		world.free()
		await process_frame

func _capture_pose(name: String, world: Node3D, actor: CharacterActor) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var camera := world.get_node("CaptureCamera") as Camera3D
	camera.global_position = actor.global_position + Vector3(4.0, 2.0, -5.0)
	camera.look_at(actor.global_position + Vector3.UP * 0.6, Vector3.UP)
	await RenderingServer.frame_post_draw
	var output_dir := ProjectSettings.globalize_path("res://artifacts/animal-motion")
	DirAccess.make_dir_recursive_absolute(output_dir)
	var image := get_root().get_texture().get_image()
	image.save_png(output_dir.path_join("%s.png" % name))
