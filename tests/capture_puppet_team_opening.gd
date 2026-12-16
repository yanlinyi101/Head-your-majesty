extends SceneTree

const CharacterScene := preload("res://scenes/Character.tscn")
const OUTPUT_PATH := "res://artifacts/puppet-team-opening/puppet-team-opening.png"

func _initialize() -> void:
	call_deferred("_capture")

func _capture() -> void:
	var arena := Node3D.new()
	arena.name = "PuppetTeamOpeningCapture"
	root.add_child(arena)
	var environment_node := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#17232e")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#dbe7ef")
	environment.ambient_light_energy = 0.9
	environment_node.environment = environment
	arena.add_child(environment_node)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-38.0, -24.0, 0.0)
	light.light_energy = 1.5
	arena.add_child(light)
	var floor := MeshInstance3D.new()
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(8.0, 5.0)
	floor.mesh = floor_mesh
	var floor_material := StandardMaterial3D.new()
	floor_material.albedo_color = Color("#293b46")
	floor_material.roughness = 0.92
	floor.material_override = floor_material
	floor.position.y = -1.0
	arena.add_child(floor)
	var ground := StaticBody3D.new()
	var ground_shape := CollisionShape3D.new()
	var ground_box := BoxShape3D.new()
	ground_box.size = Vector3(8.0, 0.2, 5.0)
	ground_shape.shape = ground_box
	ground.position.y = -1.1
	ground.add_child(ground_shape)
	arena.add_child(ground)
	var actors: Array[CharacterActor] = []
	for data in [["coral", -1.15], ["teal", 1.15]]:
		var actor := CharacterScene.instantiate() as CharacterActor
		actor.team_id = data[0]
		actor.position = Vector3(data[1], 1.9, 0.0)
		actor.participant_id = "%s-puppet" % data[0]
		arena.add_child(actor)
		actors.append(actor)
	await process_frame
	for actor in actors:
		var loadout := actor.get_node("Loadout") as CharacterLoadout
		for slot in CharacterLoadout.SLOTS:
			loadout.set_part(slot, "")
	for _frame in  range(90):
		await physics_frame
	for actor in actors:
		actor.set_physics_process(false)
		actor.get_node("PhysicalRig").set_physics_process(false)
	var camera := Camera3D.new()
	camera.fov = 35.0
	camera.position = Vector3(0.0, 1.0, -6.8)
	camera.current = true
	arena.add_child(camera)
	camera.look_at(Vector3(0.0, 0.45, 0.0), Vector3.UP)
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var output_dir := ProjectSettings.globalize_path("res://artifacts/puppet-team-opening")
	DirAccess.make_dir_recursive_absolute(output_dir)
	var image := camera.get_viewport().get_texture().get_image()
	var error := image.save_png(ProjectSettings.globalize_path(OUTPUT_PATH))
	if error != OK:
		push_error("Could not save puppet team opening capture: %s" % error_string(error))
		quit(1)
		return
	print("PUPPET TEAM OPENING CAPTURED: %s" % ProjectSettings.globalize_path(OUTPUT_PATH))
	quit(0)
